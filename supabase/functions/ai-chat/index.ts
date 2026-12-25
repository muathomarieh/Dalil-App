// AI chat (docs/AI_PLAN.md): POST /ai-chat { message, conversationId?, placeId?, language?, actions?, actionsVersion?, voice? }
// Requires the user's JWT. Answers questions about Dalil's places from the RAG knowledge base
// (public.knowledge_chunks) with OpenAI, streamed back as Server-Sent Events:
//
//   event: meta   data: { conversationId, placeId, sources: [{ place, heading }] }
//   event: delta  data: { text }                 (many; the reply as it is written)
//   event: action data: { type: open_place | open_ar | open_screen | draft_post | draft_review, … }  (only with
//                       `actions: true`, draft_review also needs `actionsVersion: 2`, open_ar 3; at most
//                       one, see actions.ts; the app performs it once the reply is done)
//   event: done   data: { conversationId, emotion }   emotion: happy | thinking | sad | idle
//   event: error  data: { error: true, code, reason } (instead of `done` if the stream breaks)
//
// Before the stream starts, failures are ordinary JSON errors { error: true, code, reason }:
// 401 no session, 422 bad body, 404 unknown conversation, 429 rate_limited (daily cap, counted in
// ai_chat_start), 503 unavailable (OpenAI down / key missing).
//
// Steps: verify the user -> ai_chat_start (cap, conversation, user message, history) -> embed the
// question -> match_knowledge_chunks (current place + general, user's language first) -> OpenAI
// Responses API (stream; a function call is checked, sent as `action` and confirmed by a second
// response) -> strip the <<emotion:x>> tag -> ai_chat_finish (reply + tokens).
//
// Secrets: OPENAI_API_KEY (required). Optional: OPENAI_CHAT_MODEL (gpt-6-luna),
// OPENAI_EMBEDDING_MODEL (text-embedding-3-small; must match tools/rag/ingest.py and vector(1536)),
// OPENAI_REASONING_EFFORT (none; empty for models without reasoning), AI_DAILY_LIMIT (30),
// AI_MAX_OUTPUT_TOKENS (600).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, isUuid, readJson, serve } from "../_shared/http.ts";
import { adminClient, requireUser, rpc } from "../_shared/supabase.ts";
import {
  ACTION_RULES,
  type ActionPlace,
  actionOutput,
  actionTools,
  AR_RULES,
  AR_VERSION,
  type AgentAction,
  CONFIRM_RULES,
  fallbackConfirmation,
  historyNote,
  repeatsDraft,
  resolveAction,
  REVIEW_RULES,
  REVIEWS_VERSION,
} from "./actions.ts";
import { EmotionTagFilter } from "./emotion.ts";
import {
  embed,
  type FunctionCall,
  type InputItem,
  type OpenAIConfig,
  type StreamEvent,
  streamResponse,
} from "./openai.ts";
import {
  buildContext,
  detectLanguage,
  INSTRUCTIONS,
  type KnowledgeChunk,
  type Lang,
  mergeChunks,
  VOICE_RULES,
} from "./prompt.ts";
import { encodeSSE } from "./sse.ts";

const MAX_MESSAGE_LENGTH = 1000;
const PLACE_MATCHES = 5;
const GENERAL_MATCHES = 4;
const MAX_CHUNKS = 7;
const MIN_SIMILARITY = 0.2;
const SLUG_PATTERN = /^[a-z0-9]+(-[a-z0-9]+)*$/;

interface ChatRequest {
  message?: unknown;
  conversationId?: unknown;
  placeId?: unknown;
  language?: unknown;
  /** `true` from app versions that can perform `event: action`. */
  actions?: unknown;
  /** Which actions that app knows; missing in the first builds with actions. */
  actionsVersion?: unknown;
  /** `true` when the question was spoken and the reply will be read aloud. */
  voice?: unknown;
}

interface ChatStart {
  conversationId: string;
  history: { role: "user" | "assistant"; content: string }[];
}

interface PlaceRef {
  id: string;
  slug: string;
  name: string;
}

function intEnv(name: string, fallback: number): number {
  const value = Number(Deno.env.get(name));
  return Number.isInteger(value) && value > 0 ? value : fallback;
}

function openAIConfig(): OpenAIConfig {
  const apiKey = Deno.env.get("OPENAI_API_KEY");
  if (!apiKey) {
    console.error("OPENAI_API_KEY is not set (Edge Functions -> Secrets)");
    throw ApiError.unavailable("The guide isn't available yet.");
  }
  return {
    apiKey,
    chatModel: Deno.env.get("OPENAI_CHAT_MODEL") || "gpt-6-luna",
    embeddingModel: Deno.env.get("OPENAI_EMBEDDING_MODEL") || "text-embedding-3-small",
    reasoningEffort: Deno.env.get("OPENAI_REASONING_EFFORT") ?? "none",
    maxOutputTokens: intEnv("AI_MAX_OUTPUT_TOKENS", 600),
  };
}

/** The place the chat was opened from: its uuid or slug. Unknown places are ignored. */
async function findPlace(value: unknown): Promise<PlaceRef | null> {
  if (typeof value !== "string" || value === "") return null;
  const column = isUuid(value) ? "id" : SLUG_PATTERN.test(value) ? "slug" : null;
  if (!column) throw ApiError.validation("placeId must be a place id or slug.");
  const { data, error } = await adminClient().from("places").select("id, slug, name").eq(column, value).maybeSingle();
  if (error) console.error("Place lookup failed", error);
  return (data as PlaceRef | null) ?? null;
}

/** Every place the oryx can open, review or tag in a post. */
async function listPlaces(): Promise<ActionPlace[]> {
  const { data, error } = await adminClient().from("places").select("id, slug, name, name_ar").order("slug");
  if (error) console.error("Listing places failed", error);
  return (data as ActionPlace[] | null) ?? [];
}

async function matchChunks(embedding: number[], count: number, placeId: string | null, lang: Lang): Promise<KnowledgeChunk[]> {
  return await rpc<KnowledgeChunk[]>(adminClient(), "match_knowledge_chunks", {
    query_embedding: embedding,
    match_count: count,
    filter_place_id: placeId,
    filter_lang: lang,
  }) ?? [];
}

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  const { id: userId } = await requireUser(req);
  const config = openAIConfig();

  const body = await readJson<ChatRequest>(req);
  const message = typeof body.message === "string" ? body.message.trim() : "";
  if (message.length === 0 || message.length > MAX_MESSAGE_LENGTH) {
    throw ApiError.validation(`Write a question of up to ${MAX_MESSAGE_LENGTH} characters.`);
  }
  if (body.conversationId != null && !isUuid(body.conversationId)) {
    throw ApiError.validation("conversationId must be a uuid.");
  }
  const lang = detectLanguage(message, typeof body.language === "string" ? body.language : null);
  const place = await findPlace(body.placeId);

  // Counts the request against the daily cap (429 when used up) before any OpenAI cost.
  const start = await rpc<ChatStart>(adminClient(), "ai_chat_start", {
    p_user_id: userId,
    p_message: message,
    p_conversation_id: body.conversationId ?? null,
    p_place_id: place?.id ?? null,
    p_daily_limit: intEnv("AI_DAILY_LIMIT", 30),
  });

  const abort = new AbortController();
  const embedding = await embed(config, message, abort.signal);
  const withActions = body.actions === true;
  const actionsVersion = withActions && typeof body.actionsVersion === "number" ? body.actionsVersion : 0;
  const withReviews = actionsVersion >= REVIEWS_VERSION;
  const withAR = actionsVersion >= AR_VERSION;
  const [placeChunks, generalChunks, places] = await Promise.all([
    place ? matchChunks(embedding, PLACE_MATCHES, place.id, lang) : Promise.resolve([]),
    matchChunks(embedding, place ? GENERAL_MATCHES : MAX_CHUNKS, null, lang),
    withActions ? listPlaces() : Promise.resolve([]),
  ]);
  const chunks = mergeChunks(placeChunks, generalChunks, MIN_SIMILARITY, MAX_CHUNKS);

  const input: InputItem[] = [
    ...start.history.map((m) => ({ role: m.role, content: m.content })),
    { role: "developer", content: buildContext(chunks, place?.name ?? null) },
    { role: "user", content: message },
  ];
  // Opened before the stream so a refused request is still a plain JSON error.
  const instructions = [
    INSTRUCTIONS,
    withActions && ACTION_RULES,
    withReviews && REVIEW_RULES,
    withAR && AR_RULES,
    body.voice === true && VOICE_RULES,
  ].filter(Boolean).join("\n\n");
  const tools = withActions ? actionTools(places, withReviews, withAR) : undefined;
  const events = await streamResponse(config, instructions, input, abort.signal, tools);

  const stream = new ReadableStream<Uint8Array>({
    async start(controller) {
      let filter = new EmotionTagFilter();
      let reply = "";
      let call: FunctionCall | null = null;
      let performed: AgentAction | null = null;
      const usage = { inputTokens: 0, outputTokens: 0 };
      let failed = false;
      const send = (event: string, payload: unknown) => {
        try {
          controller.enqueue(encodeSSE(event, payload));
        } catch {
          // The app went away; keep going so the reply is still saved.
        }
      };

      const write = (text: string) => {
        if (!text) return;
        reply += text;
        send("delta", { text });
      };
      /** Streams one response to the app; keeps its function call and adds up the tokens. */
      const relay = async (events: AsyncGenerator<StreamEvent>) => {
        for await (const event of events) {
          switch (event.type) {
            case "delta":
              write(filter.push(event.text));
              break;
            case "call":
              call ??= event.call;
              break;
            case "completed":
              usage.inputTokens += event.usage.inputTokens;
              usage.outputTokens += event.usage.outputTokens;
          }
        }
        write(filter.finish());
      };
      /** Sends the action the model asked for, then has it confirmed in words if it wrote none. */
      const perform = async (call: FunctionCall) => {
        let action = resolveAction(call, places);
        if (action && repeatsDraft(action, start.history)) action = null;
        if (action) {
          performed = action;
          send("action", action);
        }
        if (action && reply.trim()) return;

        filter = new EmotionTagFilter();
        if (reply.trim()) write("\n\n");
        const written = reply.length;
        try {
          await relay(await streamResponse(config, `${INSTRUCTIONS}\n\n${CONFIRM_RULES}`, [
            ...input,
            { type: "function_call", call_id: call.callId, name: call.name, arguments: call.arguments },
            { type: "function_call_output", call_id: call.callId, output: actionOutput(call, action, lang) },
          ], abort.signal));
        } catch (error) {
          if (abort.signal.aborted) throw error;
          console.error("Confirming the action failed", error);
        }
        if (!reply.slice(written).trim()) write(fallbackConfirmation(call, action, lang));
      };

      send("meta", {
        conversationId: start.conversationId,
        placeId: place?.id ?? null,
        sources: chunks.map((c) => ({ place: c.place_slug, heading: c.heading })),
      });
      try {
        await relay(events);
        if (call) await perform(call);
      } catch (error) {
        failed = true;
        if (!abort.signal.aborted) console.error("Streaming the reply failed", error);
        const apiError = error instanceof ApiError ? error : ApiError.unavailable("The guide lost its train of thought. Please try again.");
        send("error", { error: true, code: apiError.code, reason: apiError.message });
      }

      const emotion = failed ? "sad" : filter.emotion();
      try {
        await rpc(adminClient(), "ai_chat_finish", {
          p_user_id: userId,
          p_conversation_id: start.conversationId,
          p_content: performed ? `${reply.trimEnd()}\n\n${historyNote(performed, places)}` : reply,
          p_emotion: emotion,
          p_model: config.chatModel,
          p_input_tokens: usage.inputTokens,
          p_output_tokens: usage.outputTokens,
        });
      } catch (error) {
        console.error("Saving the reply failed", error);
      }
      if (!failed) send("done", { conversationId: start.conversationId, emotion });
      try {
        controller.close();
      } catch {
        // Already closed by the client.
      }
    },
    cancel() {
      abort.abort();
    },
  });

  return new Response(stream, {
    headers: {
      "Content-Type": "text/event-stream; charset=utf-8",
      "Cache-Control": "no-cache",
      "X-Accel-Buffering": "no",
    },
  });
});
