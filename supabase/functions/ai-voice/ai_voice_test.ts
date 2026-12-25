// Offline unit tests for the ai-voice helpers (no network, no Supabase):
//   deno test supabase/functions/ai-voice/
import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { ApiError } from "../_shared/http.ts";
import { speakArabic, spokenArabic } from "./elevenlabs.ts";
import {
  decodeBase64,
  parseServerEvent,
  responseCreate,
  sessionUpdate,
  speak,
  type SpeechEvent,
  speechLanguage,
  type VoiceConfig,
  voiceInstructions,
} from "./realtime.ts";
import { startSpeech } from "./speech.ts";

const config: VoiceConfig = { apiKey: "sk-test", model: "gpt-realtime-2.1-mini", voice: "marin", idleTimeoutMs: 200 };

Deno.test("speechLanguage: Arabic letters win, then the app language, then English", () => {
  assertEquals(speechLanguage("البترا مدينة وردية.", "en"), "ar");
  assertEquals(speechLanguage("Petra is pink.", "ar"), "en");
  assertEquals(speechLanguage("2026!", "ar"), "ar");
  assertEquals(speechLanguage("2026!", null), "en");
});

Deno.test("sessionUpdate asks for 24 kHz PCM audio only, in the configured voice", () => {
  const event = sessionUpdate(config, "ar") as any;
  assertEquals(event.type, "session.update");
  assertEquals(event.session.type, "realtime");
  assertEquals(event.session.output_modalities, ["audio"]);
  assertEquals(event.session.audio.output, { format: { type: "audio/pcm", rate: 24000 }, voice: "marin" });
  assertEquals(event.session.instructions.includes("Arabic"), true);
});

Deno.test("responseCreate sends the text out of band as a user message", () => {
  const event = responseCreate("Hello") as any;
  assertEquals(event.response.conversation, "none");
  assertEquals(event.response.input, [{ type: "message", role: "user", content: [{ type: "input_text", text: "Hello" }] }]);
});

Deno.test("parseServerEvent: audio deltas, done with audio tokens, errors, failed responses", () => {
  const audio = parseServerEvent(JSON.stringify({ type: "response.output_audio.delta", delta: btoa("\x01\x02\x03\x04") }));
  assertEquals(audio, { type: "audio", bytes: new Uint8Array([1, 2, 3, 4]) });
  assertEquals(
    parseServerEvent(JSON.stringify({
      type: "response.done",
      response: { status: "completed", usage: { output_tokens: 90, output_token_details: { audio_tokens: 80 } } },
    })),
    { type: "done", audioTokens: 80 },
  );
  assertEquals(parseServerEvent(JSON.stringify({ type: "error", error: { message: "bad key" } })), { type: "error", message: "bad key" });
  assertEquals(parseServerEvent(JSON.stringify({ type: "response.done", response: { status: "failed" } }))?.type, "error");
  assertEquals(parseServerEvent(JSON.stringify({ type: "session.created" })), null);
  assertEquals(parseServerEvent("not json"), null);
});

Deno.test("decodeBase64 round-trips bytes", () => {
  assertEquals(decodeBase64(btoa("\x00\xff\x10")), new Uint8Array([0, 255, 16]));
});

/** A scripted stand-in for the global WebSocket: replies to response.create with `script`. */
function withFakeSocket(script: (socket: FakeSocket) => void, run: (sockets: FakeSocket[]) => Promise<void>) {
  const sockets: FakeSocket[] = [];
  const original = globalThis.WebSocket;
  class Fake extends FakeSocket {
    constructor(url: string, protocols: string[]) {
      super(url, protocols, script);
      sockets.push(this);
    }
  }
  (globalThis as any).WebSocket = Fake;
  return run(sockets).finally(() => {
    globalThis.WebSocket = original;
  });
}

class FakeSocket {
  onopen: (() => void) | null = null;
  onmessage: ((message: { data: unknown }) => void) | null = null;
  onerror: (() => void) | null = null;
  onclose: ((event: { code: number; reason: string }) => void) | null = null;
  sent: any[] = [];
  closed = false;

  constructor(readonly url: string, readonly protocols: string[], private script: (socket: FakeSocket) => void) {
    setTimeout(() => this.onopen?.(), 0);
  }

  send(data: string) {
    const event = JSON.parse(data);
    this.sent.push(event);
    if (event.type === "response.create") setTimeout(() => this.script(this), 0);
  }

  emit(event: unknown) {
    this.onmessage?.({ data: JSON.stringify(event) });
  }

  close() {
    if (this.closed) return;
    this.closed = true;
    setTimeout(() => this.onclose?.({ code: 1000, reason: "" }), 0);
  }
}

async function collect(events: AsyncGenerator<SpeechEvent>): Promise<SpeechEvent[]> {
  const all: SpeechEvent[] = [];
  for await (const event of events) all.push(event);
  return all;
}

Deno.test("speak streams the audio chunks, then done, and closes the socket", async () => {
  await withFakeSocket((socket) => {
    socket.emit({ type: "response.output_audio.delta", delta: btoa("\x01\x00") });
    socket.emit({ type: "response.output_audio.delta", delta: btoa("\x02\x00") });
    socket.emit({ type: "response.done", response: { status: "completed", usage: { output_token_details: { audio_tokens: 12 } } } });
  }, async (sockets) => {
    const events = await collect(speak(config, "Hi", "en", new AbortController().signal));
    assertEquals(events, [
      { type: "audio", bytes: new Uint8Array([1, 0]) },
      { type: "audio", bytes: new Uint8Array([2, 0]) },
      { type: "done", audioTokens: 12 },
    ]);
    assertEquals(sockets[0].url, "wss://api.openai.com/v1/realtime?model=gpt-realtime-2.1-mini");
    assertEquals(sockets[0].protocols, ["realtime", "openai-insecure-api-key.sk-test"]);
    assertEquals(sockets[0].sent.map((e) => e.type), ["session.update", "response.create"]);
    assertEquals(sockets[0].closed, true);
  });
});

Deno.test("speak turns an OpenAI error into ApiError.unavailable", async () => {
  await withFakeSocket((socket) => socket.emit({ type: "error", error: { message: "quota" } }), async () => {
    const error = await assertRejects(() => collect(speak(config, "Hi", "en", new AbortController().signal)));
    assertEquals((error as ApiError).code, "unavailable");
  });
});

Deno.test("speak gives up when OpenAI goes silent", async () => {
  await withFakeSocket(() => {}, async () => {
    const error = await assertRejects(() => collect(speak(config, "Hi", "en", new AbortController().signal)));
    assertEquals((error as ApiError).code, "unavailable");
  });
});

Deno.test("speak stops quietly when aborted", async () => {
  await withFakeSocket((socket) => socket.emit({ type: "response.output_audio.delta", delta: btoa("\x01\x00") }), async () => {
    const abort = new AbortController();
    const events: SpeechEvent[] = [];
    for await (const event of speak(config, "Hi", "en", abort.signal)) {
      events.push(event);
      abort.abort();
    }
    assertEquals(events.length, 1);
  });
});

Deno.test("instructions: each language gets its own pronunciations", () => {
  const arabic = voiceInstructions("ar");
  const english = voiceInstructions("en");
  assertEquals(arabic.includes("قُصَيْر عَمْرة"), true);
  assertEquals(arabic.includes("PET-ruh"), false);
  assertEquals(english.includes("Qusayr Amra: koo-SAYR AHM-ruh"), true);
  assertEquals(/[\u0600-\u06FF]/.test(english), false);
});

const arabicConfig: VoiceConfig = { apiKey: "el-test", model: "eleven_flash_v2_5", voice: "voice/1", idleTimeoutMs: 200 };

/** Replaces the global fetch with `reply` and records what was asked. */
async function withFakeFetch(
  reply: (signal: AbortSignal) => Response | Promise<Response>,
  run: (requests: { url: string; init: any }[]) => Promise<void>,
) {
  const requests: { url: string; init: any }[] = [];
  const original = globalThis.fetch;
  globalThis.fetch = ((url: string, init: any) => {
    requests.push({ url, init });
    return Promise.resolve(reply(init.signal));
  }) as typeof fetch;
  try {
    await run(requests);
  } finally {
    globalThis.fetch = original;
  }
}

function audioBody(...chunks: number[][]): ReadableStream<Uint8Array> {
  return new ReadableStream({
    start(controller) {
      for (const chunk of chunks) controller.enqueue(new Uint8Array(chunk));
      controller.close();
    },
  });
}

Deno.test("spokenArabic adds the vowels to names, also after a joined letter, and leaves other words alone", () => {
  assertEquals(spokenArabic("زر البترا وجرش."), "زر البَتْرا وجَرَش.");
  assertEquals(spokenArabic("البتراء وقصير عمرة"), "البَتْراء وقُصَيْر عَمْرة");
  assertEquals(spokenArabic("من عمان إلى العقبة"), "من عَمّان إلى العَقَبة");
  assertEquals(spokenArabic("سلطنة عمان"), "سَلْطَنة عُمان");
  assertEquals(spokenArabic("الجرشي"), "الجرشي");
  assertEquals(spokenArabic("القرن الرابع ق.م."), "القرن الرابع قبل الميلاد.");
});

Deno.test("speakArabic asks ElevenLabs for 24 kHz PCM and streams it", async () => {
  await withFakeFetch(() => new Response(audioBody([1, 0], [2, 0])), async (requests) => {
    const events = await collect(speakArabic(arabicConfig, "أهلا في جرش", new AbortController().signal));
    assertEquals(events, [
      { type: "audio", bytes: new Uint8Array([1, 0]) },
      { type: "audio", bytes: new Uint8Array([2, 0]) },
      { type: "done", audioTokens: 0 },
    ]);
    assertEquals(requests[0].url, "https://api.elevenlabs.io/v1/text-to-speech/voice%2F1/stream?output_format=pcm_24000");
    assertEquals(requests[0].init.headers["xi-api-key"], "el-test");
    assertEquals(JSON.parse(requests[0].init.body), {
      text: "أهلا في جَرَش",
      model_id: "eleven_flash_v2_5",
      language_code: "ar",
    });
  });
});

Deno.test("speakArabic is unavailable when refused, empty or silent", async () => {
  const silent = (signal: AbortSignal) =>
    new Promise<Response>((_, reject) => signal.addEventListener("abort", () => reject(signal.reason)));
  const replies = [() => new Response("quota_exceeded", { status: 401 }), () => new Response(audioBody()), silent];
  for (const reply of replies) {
    await withFakeFetch(reply, async () => {
      const error = await assertRejects(() => collect(speakArabic(arabicConfig, "أهلا", new AbortController().signal)));
      assertEquals((error as ApiError).code, "unavailable");
    });
  }
});

Deno.test("startSpeech uses the spare voice only when the first one can't speak", async () => {
  const used: string[] = [];
  async function* voice(name: string, works: boolean): AsyncGenerator<SpeechEvent> {
    used.push(name);
    if (!works) throw ApiError.unavailable(name);
    yield { type: "audio", bytes: new Uint8Array([1, 0]) };
    yield { type: "done", audioTokens: 5 };
  }
  const spare = await startSpeech([() => voice("arabic", false), () => voice("openai", true)]);
  assertEquals(spare.first.type, "audio");
  assertEquals(await collect(spare.rest), [{ type: "done", audioTokens: 5 }]);
  assertEquals(used, ["arabic", "openai"]);

  await startSpeech([() => voice("arabic", true), () => voice("openai", true)]);
  assertEquals(used, ["arabic", "openai", "arabic"]);

  const error = await assertRejects(() => startSpeech([() => voice("arabic", false), () => voice("openai", false)]));
  assertEquals((error as ApiError).message, "openai");
});
