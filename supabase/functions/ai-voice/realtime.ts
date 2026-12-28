// OpenAI Realtime over a WebSocket, used as text-to-speech (the Speech API's TTS models shut down on
// 2027-01-06; OpenAI's replacement is a Realtime model). One short session per text:
//   -> session.update   { type: realtime, output_modalities: [audio], instructions, audio.output: pcm 24 kHz + voice }
//   -> response.create  { conversation: none, input: [user message with the text] }
//   <- response.output_audio.delta { delta: base64 PCM16 }   (many)
//   <- response.done { response: { status, usage.output_token_details.audio_tokens } }
//   <- error { error: { message } }
// The API key travels as a WebSocket subprotocol (Deno's WebSocket can't set headers); it stays on
// the server.
import { ApiError } from "../_shared/http.ts";

const REALTIME_URL = "wss://api.openai.com/v1/realtime";
const SAMPLE_RATE = 24000;

export interface VoiceConfig {
  apiKey: string;
  model: string;
  voice: string;
  /** Gives up when the voice service is silent this long (connect, first audio, or between chunks). */
  idleTimeoutMs: number;
}

export type Lang = "en" | "ar";

export type SpeechEvent =
  | { type: "audio"; bytes: Uint8Array }
  | { type: "done"; audioTokens: number };

/** Arabic letters decide; otherwise the app's language, otherwise English. */
export function speechLanguage(text: string, appLanguage: unknown): Lang {
  if (/[؀-ۿ]/.test(text)) return "ar";
  return appLanguage === "ar" && !/[A-Za-z]/.test(text) ? "ar" : "en";
}

/** Arabic is written without short vowels, so names are given with them. */
const ARABIC_PRONUNCIATIONS = [
  "البترا: البَتْرا", "البتراء: البَتْراء", "قصير عمرة: قُصَيْر عَمْرة", "قصر الخرانة: قَصْر الخَرّانة", "وادي رم: وادي رَمّ",
  "عمّان: عَمّان", "جرش: جَرَش", "العقبة: العَقَبة", "مادبا: مادَبا", "الكرك: الكَرَك", "عجلون: عَجْلون",
  "السلط: السَّلْط", "المغطس: المَغْطَس", "البحر الميت: البَحْر المَيِّت", "أم قيس: أُمّ قَيْس", "السيق: السِّيق",
  "الخزنة: الخَزْنة", "الأنباط: الأَنْباط", "الأمويون: الأُمَوِيّون", "الحارث: الحارِث", "منسف: مَنْسَف", "دليل: دَليل",
  "متحف الأردن: مُتْحَف الأُرْدُنّ", "عين غزال: عَيْن غَزال", "مطعم هاشم: مَطْعَم هاشِم", "سوق جارا: سوق جارا",
];

/** Said the way an English-speaking guide who knows Jordan says them. */
const ENGLISH_PRONUNCIATIONS = [
  "Petra: PET-ruh", "Qusayr Amra: koo-SAYR AHM-ruh", "Qasr Kharana: KAH-ser khah-RAH-nuh", "Wadi Rum: WAH-dee RUM",
  "Amman: ah-MAHN", "Jerash: JEH-rahsh", "Aqaba: AH-kah-buh", "Madaba: MAH-duh-buh", "Karak: KEH-rahk", "Ajloun: ahj-LOON",
  "Umm Qais: oom KICE", "Siq: SEEK", "Al-Khazneh: al-KHAZ-neh", "Nabataeans: nab-uh-TEE-unz", "Umayyad: oo-MY-ad",
  "Aretas: AIR-uh-tus", "Mansaf: MAHN-saf", "Bedouin: BED-oo-in", "Dalil: dah-LEEL",
  "Ain Ghazal: ayn gah-ZAHL", "Hashem: HAH-shim", "Souk Jara: SOOK JAH-rah", "Um Frouth: oom FROOTH",
];

/** The model only reads aloud; it must never answer the text it is given. */
export function voiceInstructions(lang: Lang): string {
  const language = lang === "ar"
    ? [
      "# Language",
      "The text is Arabic. Read it in clear Modern Standard Arabic with the warm accent of an educated guide from Amman, never with a foreign accent.",
      "Pronounce ق, ع, ح, خ, ض, ط and ص fully, double the letters with a shadda, and choose the short vowels from the meaning of the sentence. Stop on a sukoon at the end of a sentence.",
      "Read numbers and years as Arabic words in the correct grammatical form. Read \"ق.م\" as \"قبل الميلاد\" and \"م\" after a year as \"ميلادي\".",
      "Say a word in Latin letters the way it is said in its own language, then go on in Arabic.",
      "# Reference pronunciations",
      ...ARABIC_PRONUNCIATIONS,
    ]
    : [
      "# Language",
      "The text is English. Read it in clear, natural English, and say Arabic names gently and correctly, without spelling them out.",
      "Read years as years (1812 is \"eighteen twelve\") and BC, BCE, AD and CE as letters.",
      "# Reference pronunciations",
      ...ENGLISH_PRONUNCIATIONS,
    ];
  return [
    "# Role",
    "You are the voice of Dalil's friendly oryx tour guide. You never write or answer anything:",
    "you only read the user's text aloud, exactly as written, word for word, from start to end.",
    "Do not add greetings, comments, questions or translations, and do not skip or change words.",
    "Speak warmly and a little upbeat, like a tour guide, at a relaxed and even pace, with every word easy to understand.",
    ...language,
    "The list only shows how names sound. Never read the list itself.",
  ].join("\n");
}

export function sessionUpdate(config: VoiceConfig, lang: Lang): Record<string, unknown> {
  return {
    type: "session.update",
    session: {
      type: "realtime",
      output_modalities: ["audio"],
      instructions: voiceInstructions(lang),
      audio: {
        output: { format: { type: "audio/pcm", rate: SAMPLE_RATE }, voice: config.voice },
      },
    },
  };
}

export function responseCreate(text: string): Record<string, unknown> {
  return {
    type: "response.create",
    response: {
      conversation: "none",
      output_modalities: ["audio"],
      input: [{ type: "message", role: "user", content: [{ type: "input_text", text }] }],
    },
  };
}

export function decodeBase64(value: string): Uint8Array {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

/** One server event -> what the caller needs. Unknown events are ignored (`null`). */
export function parseServerEvent(raw: string): SpeechEvent | { type: "error"; message: string } | null {
  let event: Record<string, any>;
  try {
    event = JSON.parse(raw);
  } catch {
    return null;
  }
  switch (event.type) {
    case "response.output_audio.delta":
      return typeof event.delta === "string" && event.delta.length > 0
        ? { type: "audio", bytes: decodeBase64(event.delta) }
        : null;
    case "response.done": {
      const response = event.response ?? {};
      if (response.status && response.status !== "completed") {
        return { type: "error", message: `response ${response.status}: ${JSON.stringify(response.status_details ?? {})}` };
      }
      const tokens = Number(response.usage?.output_token_details?.audio_tokens ?? response.usage?.output_tokens ?? 0);
      return { type: "done", audioTokens: Number.isFinite(tokens) ? tokens : 0 };
    }
    case "error":
      return { type: "error", message: String(event.error?.message ?? "unknown error") };
    default:
      return null;
  }
}

function unavailable(detail: string): ApiError {
  console.error("OpenAI Realtime speech failed:", detail.slice(0, 500));
  return ApiError.unavailable("The guide's voice isn't available right now.");
}

/**
 * Speaks `text`: yields PCM16 mono 24 kHz chunks as they arrive, then one `done`.
 * Throws `ApiError.unavailable` when OpenAI fails; aborting `signal` closes the socket quietly.
 */
export async function* speak(config: VoiceConfig, text: string, lang: Lang, signal: AbortSignal): AsyncGenerator<SpeechEvent> {
  const socket = new WebSocket(`${REALTIME_URL}?model=${encodeURIComponent(config.model)}`, [
    "realtime",
    `openai-insecure-api-key.${config.apiKey}`,
  ]);

  // Events are queued by the socket callbacks and drained by the generator.
  const queue: (SpeechEvent | Error)[] = [];
  let wake: (() => void) | null = null;
  let closed = false;
  const push = (item: SpeechEvent | Error) => {
    queue.push(item);
    wake?.();
  };

  socket.onopen = () => {
    socket.send(JSON.stringify(sessionUpdate(config, lang)));
    socket.send(JSON.stringify(responseCreate(text)));
  };
  socket.onmessage = (message) => {
    if (typeof message.data !== "string") return;
    const event = parseServerEvent(message.data);
    if (!event) return;
    push(event.type === "error" ? unavailable(event.message) : event);
  };
  // After we finish (or the caller aborts) the socket's own close is expected, not a failure.
  let finished = false;
  socket.onerror = () => {
    if (!finished && !signal.aborted) push(unavailable("socket error"));
  };
  socket.onclose = (event) => {
    closed = true;
    if (!finished && !signal.aborted) push(unavailable(`socket closed (${event.code}) ${event.reason}`));
    else wake?.();
  };
  const onAbort = () => socket.close();
  signal.addEventListener("abort", onAbort);

  try {
    while (true) {
      if (queue.length === 0) {
        if (signal.aborted) return;
        const timedOut = await new Promise<boolean>((resolve) => {
          const timer = setTimeout(() => resolve(true), config.idleTimeoutMs);
          wake = () => {
            clearTimeout(timer);
            resolve(false);
          };
        });
        wake = null;
        if (timedOut && queue.length === 0) throw unavailable("timed out");
        continue;
      }
      const item = queue.shift()!;
      if (item instanceof Error) {
        if (signal.aborted) return;
        throw item;
      }
      yield item;
      if (item.type === "done") return;
    }
  } finally {
    finished = true;
    signal.removeEventListener("abort", onAbort);
    if (!closed) socket.close();
  }
}
