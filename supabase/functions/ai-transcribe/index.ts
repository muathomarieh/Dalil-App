// AI listening (docs/AI_PLAN.md §12): POST /ai-transcribe?language=en|ar   body: the WAV recording
// Requires the user's JWT. The iPhone's oryx and the Apple Watch record the question (16-bit PCM WAV,
// at most 30 s) and this turns it into text with OpenAI, which hears names and Arabic better than the
// phone does (the watch has no Speech framework at all):
//
//   200 { text }   ("" when nothing was understood)
//
// Failures are the usual JSON errors { error: true, code, reason }: 401 no session, 422 not a WAV /
// too long, 429 rate_limited (daily listening allowance, counted in ai_transcribe_start before any
// OpenAI cost), 503 unavailable (OpenAI down / key missing).
//
// Secrets: OPENAI_API_KEY (required, shared with ai-chat). Optional: OPENAI_TRANSCRIBE_MODEL
// (gpt-transcribe), AI_TRANSCRIBE_DAILY_SECONDS (600).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, json, serve } from "../_shared/http.ts";
import { adminClient, requireUser, rpc } from "../_shared/supabase.ts";
import { languageHint, parseWav, transcribe, type TranscribeConfig } from "./transcribe.ts";

const MAX_SECONDS = 30.5;
/** 30 s of 48 kHz 16-bit mono plus headers; the apps send 16 kHz (about 1 MB a minute less). */
const MAX_BYTES = 3_000_000;

function intEnv(name: string, fallback: number): number {
  const value = Number(Deno.env.get(name));
  return Number.isInteger(value) && value > 0 ? value : fallback;
}

function transcribeConfig(): TranscribeConfig {
  const apiKey = Deno.env.get("OPENAI_API_KEY");
  if (!apiKey) {
    console.error("OPENAI_API_KEY is not set (Edge Functions -> Secrets)");
    throw ApiError.unavailable("The guide can't listen yet.");
  }
  return { apiKey, model: Deno.env.get("OPENAI_TRANSCRIBE_MODEL") || "gpt-transcribe" };
}

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  const { id: userId } = await requireUser(req);
  const config = transcribeConfig();

  const declared = Number(req.headers.get("Content-Length") ?? 0);
  if (declared > MAX_BYTES) throw ApiError.validation("That was a long one! Ask in under 30 seconds.");
  const audio = new Uint8Array(await req.arrayBuffer());
  if (audio.length > MAX_BYTES) throw ApiError.validation("That was a long one! Ask in under 30 seconds.");

  const wav = parseWav(audio);
  if (wav.seconds < 0.1) throw ApiError.validation("I didn't catch that. Tap me and try again.");
  if (wav.seconds > MAX_SECONDS) throw ApiError.validation("That was a long one! Ask in under 30 seconds.");

  // Counts the seconds against today's allowance (429 when used up) before any OpenAI cost.
  await rpc(adminClient(), "ai_transcribe_start", {
    p_user_id: userId,
    p_seconds: Math.max(1, Math.ceil(wav.seconds)),
    p_daily_seconds: intEnv("AI_TRANSCRIBE_DAILY_SECONDS", 600),
  });

  const hint = languageHint(new URL(req.url).searchParams.get("language"));
  const text = await transcribe(config, audio, hint, req.signal);
  return json({ text });
});
