// Offline unit tests for the ai-chat helpers (no network, no Supabase):
//   deno test supabase/functions/ai-chat/
import { assertEquals } from "jsr:@std/assert@1";
import {
  type ActionPlace,
  actionOutput,
  actionTools,
  fallbackConfirmation,
  historyNote,
  MAX_POST_TEXT,
  MAX_REVIEW_TEXT,
  repeatsDraft,
  resolveAction,
  UNLISTED_PLACE,
} from "./actions.ts";
import { EmotionTagFilter } from "./emotion.ts";
import { parseResponseStream } from "./openai.ts";
import { buildContext, detectLanguage, INSTRUCTIONS, type KnowledgeChunk, mergeChunks, VOICE_RULES } from "./prompt.ts";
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

// Actions

const PLACES: ActionPlace[] = [
  { id: "p1", slug: "petra", name: "Petra", name_ar: "البتراء" },
  { id: "p2", slug: "qusayr-amra", name: "Qusayr Amra", name_ar: null },
];

function call(name: string, args: unknown) {
  return { callId: "c1", name, arguments: typeof args === "string" ? args : JSON.stringify(args) };
}

Deno.test("a finished function call is read from the stream", async () => {
  const body = streamOf(
    'event: response.output_item.done\ndata: {"type":"response.output_item.done","item":{"type":"message"}}\n\n',
    'event: response.output_item.done\ndata: {"type":"response.output_item.done","item":{"type":"function_call","call_id":"c1","name":"open_place","arguments":"{\\"place\\":\\"petra\\"}"}}\n\n',
    'event: response.completed\ndata: {"type":"response.completed","response":{"usage":{"input_tokens":5,"output_tokens":2}}}\n\n',
  );
  const out = [];
  for await (const event of parseResponseStream(body)) out.push(event);
  assertEquals(out, [
    { type: "call", call: { callId: "c1", name: "open_place", arguments: '{"place":"petra"}' } },
    { type: "completed", incomplete: false, usage: { inputTokens: 5, outputTokens: 2 } },
  ]);
});

Deno.test("every tool follows strict mode: all properties required, nothing extra", () => {
  for (const tool of [...actionTools(PLACES, true, true), ...actionTools([], true, true)]) {
    const parameters = tool.parameters as { properties: object; required: string[]; additionalProperties: boolean };
    assertEquals(tool.strict, true);
    assertEquals(parameters.required, Object.keys(parameters.properties));
    assertEquals(parameters.additionalProperties, false);
  }
  assertEquals(actionTools(PLACES).map((t) => t.name), ["open_place", "open_screen", "draft_post", "ask_post_topic"]);
  // An empty enum is not valid, so open_place is left out when there are no places.
  assertEquals(actionTools([]).map((t) => t.name), ["open_screen", "draft_post", "ask_post_topic"]);
});

Deno.test("open_place and open_screen are resolved, unknown ones refused", () => {
  assertEquals(resolveAction(call("open_place", { place: "petra" }), PLACES), {
    type: "open_place",
    placeId: "p1",
    placeName: "Petra",
  });
  assertEquals(resolveAction(call("open_place", { place: "jerash" }), PLACES), null);
  assertEquals(resolveAction(call("open_screen", { screen: "settings" }), PLACES), {
    type: "open_screen",
    screen: "settings",
  });
  assertEquals(resolveAction(call("open_screen", { screen: "admin" }), PLACES), null);
  assertEquals(resolveAction(call("delete_account", {}), PLACES), null);
  assertEquals(resolveAction(call("open_place", '{"place":"pet'), PLACES), null);
  assertEquals(resolveAction(call("open_place", "null"), PLACES), null);
});

Deno.test("a place without a page opens nothing and says why", () => {
  const unlisted = call("open_place", { place: UNLISTED_PLACE });
  assertEquals(resolveAction(unlisted, PLACES), null);
  const output = JSON.parse(actionOutput(unlisted, null, "ar"));
  assertEquals(output.success, false);
  assertEquals(output.result.includes("no page"), true);
  assertEquals(output.reply_language, "Arabic");
});

Deno.test("draft_post is trimmed to what the database accepts", () => {
  const action = resolveAction(
    call("draft_post", { title: "  ", text: "كلمة ".repeat(200), category: "news", place: "qusayr-amra" }),
    PLACES,
  );
  if (action?.type !== "draft_post") throw new Error("expected a draft");
  assertEquals(action.title, null);
  assertEquals(action.category, "personal");
  assertEquals(action.placeId, "p2");
  assertEquals([...action.text].length <= MAX_POST_TEXT, true);
  assertEquals(action.text.endsWith("كلمة"), true);
  assertEquals(resolveAction(call("draft_post", { title: null, text: " ", category: "food", place: null }), PLACES), null);
});

Deno.test("the saved note carries the draft, so it can be changed later", () => {
  const draft = resolveAction(call("draft_post", { title: "Dawn", text: "The Siq at dawn.", category: "culture", place: "petra" }), PLACES)!;
  assertEquals(
    historyNote(draft, PLACES),
    "[App note: opened the post editor with this draft. Title: Dawn. Category: culture. Place: petra. Text: The Siq at dawn.]",
  );
  // The same draft again ("publish it") is not a new one.
  const history = [{ role: "assistant", content: `Done!\n\n${historyNote(draft, PLACES)}` }];
  assertEquals(repeatsDraft(draft, history), true);
  assertEquals(repeatsDraft({ ...draft, text: "Shorter." } as typeof draft, history), false);
  assertEquals(repeatsDraft(draft, []), false);
});

Deno.test("the model hears whether the action worked, and a reply is never empty", () => {
  const home = call("open_screen", { screen: "home" });
  const action = resolveAction(home, PLACES);
  assertEquals(JSON.parse(actionOutput(home, action, "en")).success, true);
  assertEquals(JSON.parse(actionOutput(home, null, "en")).success, false);
  for (const lang of ["en", "ar"] as const) {
    assertEquals(fallbackConfirmation(home, action, lang).length > 0, true);
    assertEquals(fallbackConfirmation(home, null, lang).length > 0, true);
  }
});

Deno.test("voice rules: keep the emotion tag's rule in charge and don't shorten posts", () => {
  assertEquals(INSTRUCTIONS.includes("<<emotion:X>>"), true);
  assertEquals(VOICE_RULES.includes("emotion"), false);
  assertEquals(VOICE_RULES.includes("a post or review you write with a function keeps its own rules"), true);
});

Deno.test("a post without a topic: the oryx asks instead of doing something", () => {
  const call = { callId: "c", name: "ask_post_topic", arguments: "{}" };
  assertEquals(resolveAction(call, PLACES), null);
  assertEquals(JSON.parse(actionOutput(call, null, "en")).result.includes("ask the user"), true);
  assertEquals(fallbackConfirmation(call, null, "ar"), "عن ماذا تريد أن يكون المنشور؟");
});

Deno.test("review drafts are only offered to apps that can open them", () => {
  const names = (withReviews: boolean) => actionTools(PLACES, withReviews).map((t) => t.name);
  assertEquals(names(false).some((name) => name.includes("review")), false);
  assertEquals(names(true).slice(-2), ["draft_review", "ask_review_details"]);
  assertEquals(actionTools([], true).some((t) => t.name.includes("review")), false);
});

Deno.test("the AR view is only offered to apps that can open it", () => {
  const names = (withAR: boolean) => actionTools(PLACES, true, withAR).map((t) => t.name);
  assertEquals(names(false).includes("open_ar"), false);
  assertEquals(names(true).at(-1), "open_ar");
  assertEquals(actionTools([], true, true).some((t) => t.name === "open_ar"), false);
});

Deno.test("open_ar opens the AR view of a place we have", () => {
  const ar = call("open_ar", { place: "qusayr-amra" });
  const action = resolveAction(ar, PLACES)!;
  assertEquals(action, { type: "open_ar", placeId: "p2", placeName: "Qusayr Amra" });
  assertEquals(JSON.parse(actionOutput(ar, action, "en")).result.includes("AR view of Qusayr Amra"), true);
  assertEquals(historyNote(action, PLACES), "[App note: opened the AR view of Qusayr Amra.]");
  assertEquals(fallbackConfirmation(ar, action, "en").includes("in AR"), true);

  const unlisted = call("open_ar", { place: UNLISTED_PLACE });
  assertEquals(resolveAction(unlisted, PLACES), null);
  assertEquals(JSON.parse(actionOutput(unlisted, null, "en")).result.includes("no AR view"), true);
});

Deno.test("draft_review keeps what the user said and never invents stars", () => {
  const review = (args: unknown) => resolveAction(call("draft_review", args), PLACES);
  assertEquals(review({ place: "petra", rating: 4, text: " The Siq was quiet. " }), {
    type: "draft_review",
    placeId: "p1",
    placeName: "Petra",
    rating: 4,
    text: "The Siq was quiet.",
  });
  const noStars = review({ place: "petra", rating: 9, text: "كلمة ".repeat(200) });
  if (noStars?.type !== "draft_review") throw new Error("expected a review");
  assertEquals(noStars.rating, null);
  assertEquals([...noStars.text].length <= MAX_REVIEW_TEXT, true);
  // Stars alone are a review; nothing at all is not.
  assertEquals(review({ place: "petra", rating: 5, text: "" })?.type, "draft_review");
  assertEquals(review({ place: "petra", rating: null, text: " " }), null);
  assertEquals(review({ place: UNLISTED_PLACE, rating: 5, text: "Great" }), null);
});

Deno.test("the model hears what is left to do for a review", () => {
  const output = (args: unknown) => {
    const c = call("draft_review", args);
    return JSON.parse(actionOutput(c, resolveAction(c, PLACES), "en"));
  };
  assertEquals(output({ place: "petra", rating: null, text: "Quiet." }).result.includes("pick the stars"), true);
  assertEquals(output({ place: "petra", rating: 5, text: "Quiet." }).result.includes("pick the stars"), false);
  assertEquals(output({ place: "petra", rating: null, text: "" }).success, false);
  assertEquals(output({ place: UNLISTED_PLACE, rating: 5, text: "Quiet." }).result.includes("can't be reviewed"), true);
  const ask = call("ask_review_details", {});
  assertEquals(resolveAction(ask, PLACES), null);
  assertEquals(JSON.parse(actionOutput(ask, null, "ar")).success, true);
  assertEquals(fallbackConfirmation(ask, null, "en").endsWith("?"), true);
});

Deno.test("the same review again is refused, new stars are not", () => {
  const draft = resolveAction(call("draft_review", { place: "petra", rating: null, text: "Quiet." }), PLACES)!;
  assertEquals(historyNote(draft, PLACES), "[App note: opened the review editor with this draft. Place: Petra. Stars: none. Text: Quiet.]");
  const history = [
    { role: "assistant", content: `Done!\n\n${historyNote(draft, PLACES)}` },
    { role: "assistant", content: "You're welcome!" },
  ];
  assertEquals(repeatsDraft(draft, history), true);
  assertEquals(repeatsDraft({ ...draft, rating: 4 } as typeof draft, history), false);
  assertEquals(repeatsDraft(draft, []), false);
});
