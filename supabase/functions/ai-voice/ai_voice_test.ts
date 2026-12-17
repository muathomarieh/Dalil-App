// Offline unit tests for the ai-voice helpers (no network, no Supabase):
//   deno test supabase/functions/ai-voice/
import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { ApiError } from "../_shared/http.ts";
import {
  decodeBase64,
  parseServerEvent,
  responseCreate,
  sessionUpdate,
  speak,
  type SpeechEvent,
  speechLanguage,
  type VoiceConfig,
} from "./realtime.ts";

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
