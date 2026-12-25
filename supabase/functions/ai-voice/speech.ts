// Picks the voice that speaks: the first source that gives audio wins, the others are only spares.
import { ApiError } from "../_shared/http.ts";
import type { SpeechEvent } from "./realtime.ts";

export interface StartedSpeech {
  first: SpeechEvent;
  rest: AsyncGenerator<SpeechEvent>;
}

/** Waits for the first audio, so a source that refuses is replaced before anything is heard. */
export async function startSpeech(sources: (() => AsyncGenerator<SpeechEvent>)[]): Promise<StartedSpeech> {
  let failure: unknown = ApiError.unavailable("The guide's voice isn't available right now.");
  for (const source of sources) {
    const rest = source();
    try {
      const first = await rest.next();
      if (!first.done) return { first: first.value, rest };
    } catch (error) {
      failure = error;
    }
  }
  throw failure;
}
