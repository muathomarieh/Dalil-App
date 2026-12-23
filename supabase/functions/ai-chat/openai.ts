// Minimal OpenAI client over fetch (no SDK): embeddings and a streamed Responses API call.
//   POST https://api.openai.com/v1/embeddings   { model, input }            -> data[0].embedding
//   POST https://api.openai.com/v1/responses    { model, instructions, input, stream: true, store: false }
//     optional: tools, parallel_tool_calls: false (at most one function call per response)
//     SSE events used: response.output_text.delta { delta }, response.output_item.done { item } (a
//     finished function call), response.completed { response.usage }, response.incomplete, response.failed { response.error }, error { message }.
import { ApiError } from "../_shared/http.ts";
import { readSSE } from "./sse.ts";

const API_BASE = "https://api.openai.com/v1";

export interface OpenAIConfig {
  apiKey: string;
  chatModel: string;
  embeddingModel: string;
  /** `none` | `low` | `medium` | …; empty = do not send `reasoning` (non-reasoning models). */
  reasoningEffort: string;
  maxOutputTokens: number;
}

export interface InputMessage {
  role: "user" | "assistant" | "developer";
  content: string;
}

/** The two items that tell the model what its function call did (`store: false`, so both are resent). */
export type FunctionItem =
  | { type: "function_call"; call_id: string; name: string; arguments: string }
  | { type: "function_call_output"; call_id: string; output: string };

export type InputItem = InputMessage | FunctionItem;

export interface FunctionTool {
  type: "function";
  name: string;
  description: string;
  strict: true;
  parameters: Record<string, unknown>;
}

export interface FunctionCall {
  callId: string;
  name: string;
  /** JSON, as the model wrote it. */
  arguments: string;
}

export interface Usage {
  inputTokens: number;
  outputTokens: number;
}

export type StreamEvent =
  | { type: "delta"; text: string }
  | { type: "call"; call: FunctionCall }
  | { type: "completed"; usage: Usage; incomplete: boolean };

/** Upstream trouble (quota, outage, bad key) never leaks details to the app. */
function upstreamError(status: number, body: string): ApiError {
  console.error(`OpenAI request failed (${status})`, body.slice(0, 500));
  return ApiError.unavailable("The guide can't answer right now. Please try again in a moment.");
}

export async function embed(config: OpenAIConfig, text: string, signal?: AbortSignal): Promise<number[]> {
  const response = await fetch(`${API_BASE}/embeddings`, {
    method: "POST",
    headers: { Authorization: `Bearer ${config.apiKey}`, "Content-Type": "application/json" },
    body: JSON.stringify({ model: config.embeddingModel, input: text }),
    signal,
  });
  if (!response.ok) throw upstreamError(response.status, await response.text());
  const json = await response.json() as { data?: { embedding?: number[] }[] };
  const vector = json.data?.[0]?.embedding;
  if (!Array.isArray(vector)) throw upstreamError(response.status, "embedding missing");
  return vector;
}

/** Starts a streamed response. Throws before the first event if OpenAI refuses the request. */
export async function streamResponse(
  config: OpenAIConfig,
  instructions: string,
  input: InputItem[],
  signal?: AbortSignal,
  tools?: FunctionTool[],
): Promise<AsyncGenerator<StreamEvent>> {
  const body: Record<string, unknown> = {
    model: config.chatModel,
    instructions,
    input,
    stream: true,
    store: false,
    max_output_tokens: config.maxOutputTokens,
  };
  if (tools) {
    body.tools = tools;
    body.parallel_tool_calls = false;
  }
  if (config.reasoningEffort) body.reasoning = { effort: config.reasoningEffort };

  const response = await fetch(`${API_BASE}/responses`, {
    method: "POST",
    headers: { Authorization: `Bearer ${config.apiKey}`, "Content-Type": "application/json" },
    body: JSON.stringify(body),
    signal,
  });
  if (!response.ok || !response.body) throw upstreamError(response.status, await response.text());
  return parseResponseStream(response.body);
}

interface RawEvent {
  type?: string;
  delta?: string;
  message?: string;
  item?: { type?: string; call_id?: string; name?: string; arguments?: string };
  response?: {
    usage?: { input_tokens?: number; output_tokens?: number } | null;
    error?: { message?: string } | null;
    incomplete_details?: { reason?: string } | null;
  };
}

/** Turns the Responses API SSE stream into text deltas, function calls and one final `completed`. */
export async function* parseResponseStream(body: ReadableStream<Uint8Array>): AsyncGenerator<StreamEvent> {
  for await (const sse of readSSE(body)) {
    if (sse.data === "[DONE]") break;
    let event: RawEvent;
    try {
      event = JSON.parse(sse.data) as RawEvent;
    } catch {
      continue;
    }
    switch (event.type ?? sse.event) {
      case "response.output_text.delta":
        if (event.delta) yield { type: "delta", text: event.delta };
        break;
      case "response.output_item.done": {
        const item = event.item;
        if (item?.type === "function_call" && item.call_id && item.name) {
          yield { type: "call", call: { callId: item.call_id, name: item.name, arguments: item.arguments ?? "" } };
        }
        break;
      }
      case "response.completed":
      case "response.incomplete": {
        const usage = event.response?.usage;
        if (event.type === "response.incomplete") {
          console.warn("OpenAI response incomplete", event.response?.incomplete_details?.reason);
        }
        yield {
          type: "completed",
          incomplete: event.type === "response.incomplete",
          usage: { inputTokens: usage?.input_tokens ?? 0, outputTokens: usage?.output_tokens ?? 0 },
        };
        return;
      }
      case "response.failed":
        throw upstreamError(500, event.response?.error?.message ?? "response.failed");
      case "error":
        throw upstreamError(500, event.message ?? "error event");
    }
  }
}
