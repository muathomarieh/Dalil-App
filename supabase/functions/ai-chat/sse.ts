// Server-Sent Events: reading OpenAI's stream and writing the app's stream.
//
// Wire format (both directions): `event: <name>\ndata: <json>\n\n`. Lines starting with `:` are
// comments; several `data:` lines of one event are joined with "\n".

export interface SSEEvent {
  event: string;
  data: string;
}

/** Splits a byte stream into SSE events. Tolerates `\r\n` and events split across chunks. */
export async function* readSSE(body: ReadableStream<Uint8Array>): AsyncGenerator<SSEEvent> {
  const reader = body.pipeThrough(new TextDecoderStream()).getReader();
  let buffer = "";
  let event = "";
  let data: string[] = [];

  const flush = (): SSEEvent | null => {
    if (data.length === 0 && event === "") return null;
    const out = { event: event || "message", data: data.join("\n") };
    event = "";
    data = [];
    return out;
  };

  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      buffer += value;
      let newline: number;
      while ((newline = buffer.indexOf("\n")) >= 0) {
        const line = buffer.slice(0, newline).replace(/\r$/, "");
        buffer = buffer.slice(newline + 1);
        if (line === "") {
          const out = flush();
          if (out) yield out;
        } else if (line.startsWith(":")) {
          continue;
        } else {
          const colon = line.indexOf(":");
          const field = colon >= 0 ? line.slice(0, colon) : line;
          const value = colon >= 0 ? line.slice(colon + 1).replace(/^ /, "") : "";
          if (field === "event") event = value;
          else if (field === "data") data.push(value);
        }
      }
    }
    const tail = buffer.replace(/\r$/, "");
    if (tail.startsWith("data:")) data.push(tail.slice(5).replace(/^ /, ""));
    const out = flush();
    if (out) yield out;
  } finally {
    reader.releaseLock();
  }
}

const encoder = new TextEncoder();

/** One event for the app: `event: name` + a single-line JSON `data:`. */
export function encodeSSE(event: string, payload: unknown): Uint8Array {
  return encoder.encode(`event: ${event}\ndata: ${JSON.stringify(payload)}\n\n`);
}
