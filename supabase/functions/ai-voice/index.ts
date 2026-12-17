// AI voice (docs/AI_PLAN.md §11): POST /ai-voice { text, language? }
// Requires the user's JWT. Speaks one piece of the guide's reply (the app sends it sentence by
// sentence) with OpenAI Realtime and streams the audio back as it is made:
//
//   200  Content-Type: audio/pcm;rate=24000;channels=1   body: raw signed 16-bit little-endian PCM
//
// Before the stream starts, failures are the usual JSON errors { error: true, code, reason }:
// 401 no session, 422 bad body, 429 rate_limited (daily voice allowance, counted in ai_voice_start),
// 503 unavailable (OpenAI down / key missing). A stream that breaks later just ends early; the app
// falls back to the on-device voice for whatever is left.
//
// Secrets: OPENAI_API_KEY (required, shared with ai-chat). Optional: OPENAI_VOICE_MODEL
// (gpt-realtime-2.1-mini), OPENAI_VOICE (marin), AI_VOICE_DAILY_CHARS (8000).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, readJson, serve } from "../_shared/http.ts";
import { adminClient, requireUser, rpc } from "../_shared/supabase.ts";
import { speak, speechLanguage, type VoiceConfig } from "./realtime.ts";

const MAX_TEXT_LENGTH = 1000;

interface VoiceRequest {
  text?: unknown;
  language?: unknown;
}

function intEnv(name: string, fallback: number): number {
  const value = Number(Deno.env.get(name));
  return Number.isInteger(value) && value > 0 ? value : fallback;
}

function voiceConfig(): VoiceConfig {
  const apiKey = Deno.env.get("OPENAI_API_KEY");
  if (!apiKey) {
    console.error("OPENAI_API_KEY is not set (Edge Functions -> Secrets)");
    throw ApiError.unavailable("The guide's voice isn't available yet.");
  }
  return {
    apiKey,
    model: Deno.env.get("OPENAI_VOICE_MODEL") || "gpt-realtime-2.1-mini",
    voice: Deno.env.get("OPENAI_VOICE") || "marin",
    idleTimeoutMs: 15000,
  };
}

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  const { id: userId } = await requireUser(req);
  const config = voiceConfig();

  const body = await readJson<VoiceRequest>(req);
  const text = typeof body.text === "string" ? body.text.trim() : "";
  if (text.length === 0 || text.length > MAX_TEXT_LENGTH) {
    throw ApiError.validation(`Send up to ${MAX_TEXT_LENGTH} characters to speak.`);
  }

  // Counts the characters against today's allowance (429 when used up) before any OpenAI cost.
  await rpc(adminClient(), "ai_voice_start", {
    p_user_id: userId,
    p_chars: text.length,
    p_daily_chars: intEnv("AI_VOICE_DAILY_CHARS", 8000),
  });

  const abort = new AbortController();
  const events = speak(config, text, speechLanguage(text, body.language), abort.signal);
  // Wait for the first audio so a refused request is still a plain JSON error.
  const first = await events.next();
  if (first.done) throw ApiError.unavailable("The guide's voice isn't available right now.");

  const stream = new ReadableStream<Uint8Array>({
    async start(controller) {
      let audioTokens = 0;
      const handle = (event: typeof first.value) => {
        if (event.type === "audio") {
          try {
            controller.enqueue(event.bytes);
          } catch {
            abort.abort(); // The app went away.
          }
        } else {
          audioTokens = event.audioTokens;
        }
      };
      try {
        handle(first.value);
        for await (const event of events) handle(event);
      } catch (error) {
        if (!abort.signal.aborted) console.error("Streaming the speech failed", error);
      }
      try {
        await rpc(adminClient(), "ai_voice_finish", { p_user_id: userId, p_output_tokens: audioTokens });
      } catch (error) {
        console.error("Saving the voice usage failed", error);
      }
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
      "Content-Type": "audio/pcm;rate=24000;channels=1",
      "Cache-Control": "no-cache",
      "X-Accel-Buffering": "no",
    },
  });
});
