// The oryx's mood. The model ends every reply with a line `<<emotion:happy>>`; this filter strips
// that tag from the streamed text (it can arrive split over several deltas) and reports the mood.

export const EMOTIONS = ["happy", "thinking", "sad", "idle"] as const;
export type Emotion = typeof EMOTIONS[number];

const TAG_START = "<<emotion:";
const TAG_PATTERN = /<<emotion:\s*([a-z]+)\s*>>/i;

export class EmotionTagFilter {
  private pending = "";
  private tagFound = false;
  private tag = "";

  /** Feeds one delta; returns the text that is safe to show now. */
  push(delta: string): string {
    if (this.tagFound) {
      this.tag += delta;
      return "";
    }
    this.pending += delta;
    const start = this.pending.indexOf(TAG_START);
    if (start >= 0) {
      this.tagFound = true;
      this.tag = this.pending.slice(start);
      const visible = this.pending.slice(0, start);
      this.pending = "";
      return visible;
    }
    // Hold back a tail that could be the beginning of the tag ("<", "<<", "<<emo"…).
    let keep = 0;
    for (let n = Math.min(TAG_START.length - 1, this.pending.length); n > 0; n--) {
      if (TAG_START.startsWith(this.pending.slice(-n))) {
        keep = n;
        break;
      }
    }
    const visible = this.pending.slice(0, this.pending.length - keep);
    this.pending = this.pending.slice(this.pending.length - keep);
    return visible;
  }

  /** Call once the stream ended: returns held-back text (it was not a tag after all). */
  finish(): string {
    const rest = this.tagFound ? "" : this.pending;
    this.pending = "";
    return rest;
  }

  /** The mood from the tag, or `fallback` when the model left it out or used an unknown one. */
  emotion(fallback: Emotion = "happy"): Emotion {
    const match = TAG_PATTERN.exec(this.tag);
    const value = match?.[1]?.toLowerCase();
    return (EMOTIONS as readonly string[]).includes(value ?? "") ? value as Emotion : fallback;
  }
}
