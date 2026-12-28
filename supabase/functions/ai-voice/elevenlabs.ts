// ElevenLabs text-to-speech, used for Arabic only: OpenAI's voices read Arabic with a foreign accent.
//   -> POST /v1/text-to-speech/{voice}/stream?output_format=pcm_24000  { text, model_id, language_code }
//   <- 200, raw PCM16 mono 24 kHz in chunks (what the app already plays)
import { ApiError } from "../_shared/http.ts";
import type { SpeechEvent, VoiceConfig } from "./realtime.ts";

const SPEECH_URL = "https://api.elevenlabs.io/v1/text-to-speech";

/** Arabic is written without short vowels, so the names in Dalil are sent with them. Longer names come first. */
const VOWELLED_NAMES: [string, string][] = [
  ["قصير عمرة", "قُصَيْر عَمْرة"],
  ["قصر الخرانة", "قَصْر الخَرّانة"],
  ["البحر الميت", "البَحْر المَيِّت"],
  ["وادي رم", "وادي رَمّ"],
  ["أم قيس", "أُمّ قَيْس"],
  ["البتراء", "البَتْراء"],
  ["البترا", "البَتْرا"],
  ["سلطنة عمان", "سَلْطَنة عُمان"], // Oman, not Amman
  ["عمّان", "عَمّان"],
  ["عمان", "عَمّان"],
  ["جرش", "جَرَش"],
  ["العقبة", "العَقَبة"],
  ["مادبا", "مادَبا"],
  ["الكرك", "الكَرَك"],
  ["عجلون", "عَجْلون"],
  ["السلط", "السَّلْط"],
  ["المغطس", "المَغْطَس"],
  ["السيق", "السِّيق"],
  ["الخزنة", "الخَزْنة"],
  ["الأنباط", "الأَنْباط"],
  ["منسف", "مَنْسَف"],
  ["متحف", "مُتْحَف"],
  ["عين غزال", "عَيْن غَزال"],
  ["مطعم هاشم", "مَطْعَم هاشِم"],
];

// A name may carry a joined و, ف, ب, ل or ك, but must not be part of a longer word.
const NAME_PATTERN = new RegExp(
  `(?<![\\p{L}\\p{M}])([وفبلك]?)(${VOWELLED_NAMES.map(([name]) => name).join("|")})(?![\\p{L}\\p{M}])`,
  "gu",
);
const VOWELLED = new Map(VOWELLED_NAMES);

/** What is sent to be spoken: names with their vowels, and "ق.م" in full. */
export function spokenArabic(text: string): string {
  return text
    .replace(/(?<![\p{L}\p{M}])ق\s?\.\s?م(?![\p{L}\p{M}])/gu, "قبل الميلاد")
    .replace(NAME_PATTERN, (_, joined: string, name: string) => joined + VOWELLED.get(name));
}

function unavailable(detail: string): ApiError {
  console.error("ElevenLabs speech failed:", detail.slice(0, 500));
  return ApiError.unavailable("The guide's voice isn't available right now.");
}

/**
 * Speaks Arabic `text`: yields PCM16 mono 24 kHz chunks as they arrive, then one `done`
 * (ElevenLabs bills characters, so there are no audio tokens to count).
 * Throws `ApiError.unavailable` when ElevenLabs fails; aborting `signal` stops quietly.
 */
export async function* speakArabic(config: VoiceConfig, text: string, signal: AbortSignal): AsyncGenerator<SpeechEvent> {
  const idle = new AbortController();
  let timer: ReturnType<typeof setTimeout> | undefined;
  const restartTimer = () => {
    clearTimeout(timer);
    timer = setTimeout(() => idle.abort(), config.idleTimeoutMs);
  };

  try {
    restartTimer();
    const response = await fetch(`${SPEECH_URL}/${encodeURIComponent(config.voice)}/stream?output_format=pcm_24000`, {
      method: "POST",
      headers: { "xi-api-key": config.apiKey, "Content-Type": "application/json" },
      body: JSON.stringify({ text: spokenArabic(text), model_id: config.model, language_code: "ar" }),
      signal: AbortSignal.any([signal, idle.signal]),
    });
    if (!response.ok || !response.body) throw unavailable(`${response.status} ${await response.text()}`);

    let spoke = false;
    for await (const bytes of response.body) {
      restartTimer();
      if (bytes.length === 0) continue;
      spoke = true;
      yield { type: "audio", bytes };
    }
    if (!spoke) throw unavailable("no audio");
    yield { type: "done", audioTokens: 0 };
  } catch (error) {
    if (signal.aborted) return;
    if (error instanceof ApiError) throw error;
    throw unavailable(idle.signal.aborted ? "timed out" : String(error));
  } finally {
    clearTimeout(timer);
  }
}
