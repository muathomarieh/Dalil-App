// Offline unit tests for the ai-chat helpers (no network, no Supabase):
//   deno test supabase/functions/ai-chat/
import { assertEquals } from "jsr:@std/assert@1";
import { EmotionTagFilter } from "./emotion.ts";
import { parseResponseStream } from "./openai.ts";
import { buildContext, detectLanguage, type KnowledgeChunk, mergeChunks } from "./prompt.ts";
import { encodeSSE, readSSE } from "./sse.ts";

function streamOf(...parts: string[]): ReadableStream<Uint8Array> {
  const encoder = new TextEncoder();
  return new ReadableStream({
    start(controller) {
      for (const part of parts) controller.enqueue(encoder.encode(part));
      controller.close();
    },
  });
}

function runFilter(deltas: string[]): { text: string; emotion: string } {
  const filter = new EmotionTagFilter();
  let text = "";
  for (const delta of deltas) text += filter.push(delta);
  text += filter.finish();
  return { text, emotion: filter.emotion() };
}

Deno.test("emotion tag is stripped even when split across deltas", () => {
  const result = runFilter(["Petra is ", "wonderful!\n<", "<emo", "tion:th", "inking>>"]);
  assertEquals(result.text, "Petra is wonderful!\n");
  assertEquals(result.emotion, "thinking");
});

Deno.test("text that only looks like a tag start is kept", () => {
  const result = runFilter(["1 < 2 and a << b", " done"]);
  assertEquals(result.text, "1 < 2 and a << b done");
  assertEquals(result.emotion, "happy");
});

Deno.test("unknown or missing emotion falls back to happy", () => {
  assertEquals(runFilter(["Hi <<emotion:furious>>"]).emotion, "happy");
  assertEquals(runFilter(["Hi"]).emotion, "happy");
  assertEquals(runFilter(["لا أعرف <<emotion:sad>>"]).text, "لا أعرف ");
});

Deno.test("SSE reader joins chunks, skips comments and handles CRLF", async () => {
  const events = [];
  for await (const e of readSSE(streamOf("event: a\r\nda", "ta: {\"x\":1}\r\n\r\n: comment\n\ndata: 2\ndata: 3\n\n"))) {
    events.push(e);
  }
  assertEquals(events, [{ event: "a", data: "{\"x\":1}" }, { event: "message", data: "2\n3" }]);
});

Deno.test("Responses stream gives deltas then usage", async () => {
  const body = streamOf(
    'event: response.created\ndata: {"type":"response.created","response":{"usage":null}}\n\n',
    'event: response.output_text.delta\ndata: {"type":"response.output_text.delta","delta":"Hi"}\n\n',
    'event: response.output_text.delta\ndata: {"type":"response.output_text.delta","delta":" there"}\n\n',
    'event: response.completed\ndata: {"type":"response.completed","response":{"usage":{"input_tokens":37,"output_tokens":11}}}\n\n',
  );
  const out = [];
  for await (const e of parseResponseStream(body)) out.push(e);
  assertEquals(out, [
    { type: "delta", text: "Hi" },
    { type: "delta", text: " there" },
    { type: "completed", incomplete: false, usage: { inputTokens: 37, outputTokens: 11 } },
  ]);
});

Deno.test("encodeSSE writes one event", () => {
  assertEquals(new TextDecoder().decode(encodeSSE("delta", { text: "a\nb" })), 'event: delta\ndata: {"text":"a\\nb"}\n\n');
});

Deno.test("language follows the question's script", () => {
  assertEquals(detectLanguage("متى بنيت البتراء؟"), "ar");
  assertEquals(detectLanguage("When was Petra built?", "ar"), "en");
  assertEquals(detectLanguage("؟؟ 123", "ar"), "ar");
  assertEquals(detectLanguage("👍"), "en");
});

const chunk = (id: string, similarity: number, place: string | null = "Petra"): KnowledgeChunk => ({
  id, place_id: place ? "p" : null, place_slug: place?.toLowerCase() ?? null, place_name: place,
  lang: "en", source: "s", heading: "History", content: `content ${id}`, similarity,
});

Deno.test("merge keeps place matches first, drops duplicates and weak matches", () => {
  const merged = mergeChunks([chunk("a", 0.6), chunk("b", 0.1)], [chunk("a", 0.6), chunk("c", 0.5, null)], 0.2, 7);
  assertEquals(merged.map((c) => c.id), ["a", "c"]);
});

Deno.test("context names the current place and numbers the chunks", () => {
  const context = buildContext([chunk("a", 0.9)], "Petra");
  assertEquals(context.includes("opened this chat from the page of: Petra"), true);
  assertEquals(context.includes("[1] Petra / History (en)\ncontent a"), true);
  assertEquals(buildContext([], null), "CONTEXT: (nothing in Dalil's own information matches; answer from general knowledge)");
});
