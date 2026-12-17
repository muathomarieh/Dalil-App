// Offline unit tests for the ai-transcribe helpers (no network, no Supabase):
//   deno test supabase/functions/ai-transcribe/
import { assertAlmostEquals, assertEquals, assertRejects, assertThrows } from "jsr:@std/assert@1";
import { ApiError } from "../_shared/http.ts";
import { KEYWORDS, languageHint, parseWav, transcribe, transcriptionForm } from "./transcribe.ts";

/** A 16-bit mono PCM WAV of `seconds` silence, optionally with an extra chunk before `data`. */
function wav(seconds: number, sampleRate = 16000, extraChunk = false): Uint8Array {
  const dataSize = Math.round(seconds * sampleRate) * 2;
  const extra = extraChunk ? 8 + 4 : 0;
  const bytes = new Uint8Array(44 + extra + dataSize);
  const view = new DataView(bytes.buffer);
  const text = (offset: number, value: string) => [...value].forEach((c, i) => (bytes[offset + i] = c.charCodeAt(0)));
  text(0, "RIFF");
  view.setUint32(4, 36 + extra + dataSize, true);
  text(8, "WAVE");
  text(12, "fmt ");
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, 1, true);
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * 2, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  let offset = 36;
  if (extraChunk) {
    text(offset, "LIST");
    view.setUint32(offset + 4, 4, true);
    text(offset + 8, "INFO");
    offset += 12;
  }
  text(offset, "data");
  view.setUint32(offset + 4, dataSize, true);
  return bytes;
}

const config = { apiKey: "sk-test", model: "gpt-transcribe" };

Deno.test("parseWav reads the length of 16-bit PCM, with other chunks before the data", () => {
  const info = parseWav(wav(2.5));
  assertEquals([info.sampleRate, info.channels, info.bitsPerSample], [16000, 1, 16]);
  assertAlmostEquals(info.seconds, 2.5, 0.001);
  assertAlmostEquals(parseWav(wav(1, 48000, true)).seconds, 1, 0.001);
});

Deno.test("parseWav rejects anything that isn't an uncompressed WAV", () => {
  assertThrows(() => parseWav(new Uint8Array(10)), ApiError);
  const notRiff = wav(1);
  notRiff[0] = 0x58;
  assertThrows(() => parseWav(notRiff), ApiError);
  const compressed = wav(1);
  new DataView(compressed.buffer).setUint16(20, 85, true); // MP3 inside WAV
  assertThrows(() => parseWav(compressed), ApiError);
});

Deno.test("parseWav counts a recording cut short by what arrived", () => {
  const full = wav(2);
  assertAlmostEquals(parseWav(full.subarray(0, 44 + 16000)).seconds, 0.5, 0.001);
});

Deno.test("languageHint keeps only ar and en", () => {
  assertEquals(languageHint("ar"), "ar");
  assertEquals(languageHint("en"), "en");
  assertEquals(languageHint("fr"), null);
  assertEquals(languageHint(null), null);
});

Deno.test("gpt-transcribe gets keywords and both languages, the app's language first", () => {
  const form = transcriptionForm(config, wav(1), "ar");
  assertEquals(form.get("model"), "gpt-transcribe");
  assertEquals(form.getAll("languages[]"), ["ar", "en"]);
  assertEquals(form.getAll("keywords[]"), KEYWORDS);
  assertEquals((form.get("file") as File).name, "question.wav");
  assertEquals(form.get("language"), null);
  assertEquals(transcriptionForm(config, wav(1), null).getAll("languages[]"), ["en", "ar"]);
});

Deno.test("older models get the names in the prompt instead", () => {
  const form = transcriptionForm({ apiKey: "sk-test", model: "gpt-4o-mini-transcribe" }, wav(1), "en");
  assertEquals(form.getAll("keywords[]"), []);
  assertEquals(form.getAll("languages[]"), []);
  assertEquals(String(form.get("prompt")).includes("البترا"), true);
});

Deno.test("transcribe returns the trimmed text and hides upstream errors", async () => {
  const original = globalThis.fetch;
  try {
    let sentAuth = "";
    globalThis.fetch = ((_url: string, init: RequestInit) => {
      sentAuth = new Headers(init.headers).get("Authorization") ?? "";
      return Promise.resolve(new Response(JSON.stringify({ text: "  When was Petra built?  " })));
    }) as typeof fetch;
    assertEquals(await transcribe(config, wav(1), "en"), "When was Petra built?");
    assertEquals(sentAuth, "Bearer sk-test");

    globalThis.fetch = (() => Promise.resolve(new Response("{}"))) as typeof fetch;
    assertEquals(await transcribe(config, wav(1), null), "");

    globalThis.fetch = (() => Promise.resolve(new Response("quota", { status: 429 }))) as typeof fetch;
    const error = await assertRejects(() => transcribe(config, wav(1), null), ApiError);
    assertEquals(error.status, 503);
  } finally {
    globalThis.fetch = original;
  }
});
