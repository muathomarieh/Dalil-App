// OpenAI speech-to-text for the questions recorded by the iPhone's oryx and the Apple Watch.
//   POST https://api.openai.com/v1/audio/transcriptions  multipart: file, model, prompt,
//        keywords[] + languages[] (gpt-transcribe) or language (older models)   -> { text }
import { ApiError } from "../_shared/http.ts";

const API_BASE = "https://api.openai.com/v1";

export interface TranscribeConfig {
  apiKey: string;
  model: string;
}

export interface WavInfo {
  sampleRate: number;
  channels: number;
  bitsPerSample: number;
  /** Length of the audio in seconds. */
  seconds: number;
}

/** Names and app words a visitor may say; hints only, never forced into the text. */
export const KEYWORDS = [
  "Dalil", "دليل", "Petra", "البترا", "Qusayr Amra", "قصير عمرة", "Qasr Kharana", "قصر الخرانة",
  "Wadi Rum", "وادي رم", "Jerash", "جرش", "Amman", "عمّان", "Aqaba", "العقبة", "Dead Sea", "البحر الميت",
  "Madaba", "مادبا", "Mansaf", "منسف", "Siq", "السيق", "Khazneh", "الخزنة",
  "Jordan Museum", "متحف الأردن", "King Abdullah Mosque", "مسجد الملك عبدالله", "Automobile Museum", "متحف السيارات",
  "Hashem", "مطعم هاشم", "Souk Jara", "سوق جارا",
  "Nabataeans", "الأنباط", "Jordan", "الأردن",
  "post", "منشور", "community", "المجتمع", "settings", "الإعدادات", "profile", "emergency", "الطوارئ",
];

export const PROMPT =
  "A visitor speaks to Dalil, a friendly tour guide app for Jordan, in Arabic (often the Jordanian dialect), in " +
  "English, or in a mix of both. They ask a short question about places, history, food or travel, or ask the app " +
  "to do something: open a place or a screen, or make a post about a topic.";

/** Reads a RIFF/WAVE header (chunks in any order). Only uncompressed PCM is accepted. */
export function parseWav(bytes: Uint8Array): WavInfo {
  const invalid = () => ApiError.validation("Send the question as a WAV recording.");
  if (bytes.length < 44) throw invalid();
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const tag = (offset: number) => String.fromCharCode(...bytes.subarray(offset, offset + 4));
  if (tag(0) !== "RIFF" || tag(8) !== "WAVE") throw invalid();

  let format: { audioFormat: number; channels: number; sampleRate: number; bitsPerSample: number } | null = null;
  let dataSize: number | null = null;
  let offset = 12;
  while (offset + 8 <= bytes.length) {
    const id = tag(offset);
    const size = view.getUint32(offset + 4, true);
    const body = offset + 8;
    if (id === "fmt " && size >= 16 && body + 16 <= bytes.length) {
      format = {
        audioFormat: view.getUint16(body, true),
        channels: view.getUint16(body + 2, true),
        sampleRate: view.getUint32(body + 4, true),
        bitsPerSample: view.getUint16(body + 14, true),
      };
    } else if (id === "data") {
      // A recording cut short still counts for what arrived.
      dataSize = Math.min(size, bytes.length - body);
      break;
    }
    offset = body + size + (size % 2);
  }
  // 1 = PCM, 0xFFFE = extensible (PCM inside).
  if (!format || dataSize === null || ![1, 0xfffe].includes(format.audioFormat)) throw invalid();
  if (format.channels < 1 || format.sampleRate < 8000 || format.bitsPerSample < 8) throw invalid();
  const bytesPerSecond = format.sampleRate * format.channels * (format.bitsPerSample / 8);
  return {
    sampleRate: format.sampleRate,
    channels: format.channels,
    bitsPerSample: format.bitsPerSample,
    seconds: dataSize / bytesPerSecond,
  };
}

/** `ar` / `en` from the app; anything else means "either". */
export function languageHint(value: unknown): "ar" | "en" | null {
  return value === "ar" || value === "en" ? value : null;
}

/** The multipart body. gpt-transcribe takes keyword and language lists; older models a prompt only. */
export function transcriptionForm(config: TranscribeConfig, audio: Uint8Array, hint: "ar" | "en" | null): FormData {
  const form = new FormData();
  form.append("file", new Blob([audio as Uint8Array<ArrayBuffer>], { type: "audio/wav" }), "question.wav");
  form.append("model", config.model);
  form.append("response_format", "json");
  if (config.model.startsWith("gpt-transcribe")) {
    form.append("prompt", PROMPT);
    for (const keyword of KEYWORDS) form.append("keywords[]", keyword);
    // The app's language first; visitors switch between the two.
    for (const lang of hint === "ar" ? ["ar", "en"] : ["en", "ar"]) form.append("languages[]", lang);
  } else {
    form.append("prompt", `${PROMPT} Names: ${KEYWORDS.join(", ")}.`);
  }
  return form;
}

/** The words in `audio`, trimmed. Upstream trouble becomes a 503 without details. */
export async function transcribe(
  config: TranscribeConfig,
  audio: Uint8Array,
  hint: "ar" | "en" | null,
  signal?: AbortSignal,
): Promise<string> {
  const response = await fetch(`${API_BASE}/audio/transcriptions`, {
    method: "POST",
    headers: { Authorization: `Bearer ${config.apiKey}` },
    body: transcriptionForm(config, audio, hint),
    signal,
  });
  if (!response.ok) {
    console.error(`OpenAI transcription failed (${response.status})`, (await response.text()).slice(0, 500));
    throw ApiError.unavailable("The guide can't listen right now. Please try again in a moment.");
  }
  const json = await response.json() as { text?: unknown };
  return typeof json.text === "string" ? json.text.trim() : "";
}
