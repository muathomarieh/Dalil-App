#!/usr/bin/env python3
"""Turn content/places/<slug>/narration.<lang>.txt into MP3s with the ElevenLabs API.

Fallback path: audio is normally made with the ElevenLabs MCP connector. Either way the files
end up at  place-audio/<slug>/narration.<en|ar>.mp3  in Supabase Storage, and
supabase/content/20261202_focus_three_places.sql then sets places.narration_url_<lang>.

Dry run by default: lists every script, its character count and the estimated cost, and calls
nothing. Paid calls need --run AND a typed "yes" (or --yes). No retries; existing MP3s are
skipped unless --force. Each call is appended to usage-log.csv; the run stops before going
over the monthly cap (default $10).

  python3 tools/narration/generate_narration.py                       # dry run, all places
  ELEVENLABS_API_KEY=... python3 tools/narration/generate_narration.py --run \
      --voice-en <voice_id> --voice-ar <voice_id> --place petra --lang en

The key is read only from $ELEVENLABS_API_KEY and is never printed or written anywhere.
Standard library only (no pip install).
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONTENT = ROOT / "content" / "places"
OUT = Path(__file__).resolve().parent / "out"
LOG = Path(__file__).resolve().parent / "usage-log.csv"

API = "https://api.elevenlabs.io/v1/text-to-speech/{voice_id}?output_format={output_format}"
DEFAULT_MODEL = "eleven_multilingual_v2"   # reads Arabic and English
DEFAULT_FORMAT = "mp3_44100_128"           # matches the bucket's audio/mpeg limit (10 MB)
# API list prices, USD per 1,000 characters (checked 2026-12-02).
PRICE_PER_1K = {
    "eleven_multilingual_v2": 0.08,
    "eleven_v3": 0.08,
    "eleven_flash_v2_5": 0.04,
    "eleven_turbo_v2_5": 0.04,
}
PLACES = ("petra", "qusayr-amra", "qasr-kharana", "jordan-museum", "wadi-rum", "king-abdullah-i-mosque",
          "royal-automobile-museum", "hashem-restaurant", "souk-jara")
LANGS = ("en", "ar")


def scripts(places: list[str], langs: list[str]) -> list[tuple[str, str, Path]]:
    found = []
    for slug in places:
        for lang in langs:
            path = CONTENT / slug / f"narration.{lang}.txt"
            if not path.is_file():
                sys.exit(f"missing script: {path.relative_to(ROOT)}")
            found.append((slug, lang, path))
    return found


def month_spend() -> float:
    if not LOG.is_file():
        return 0.0
    month = dt.date.today().strftime("%Y-%m")
    with LOG.open(newline="") as f:
        return sum(float(r["est_usd"]) for r in csv.DictReader(f) if r["date"].startswith(month))


def log_call(slug: str, lang: str, model: str, voice: str, chars: int, usd: float, status: str) -> None:
    new = not LOG.is_file()
    with LOG.open("a", newline="") as f:
        w = csv.writer(f)
        if new:
            w.writerow(["date", "place", "lang", "model", "voice_id", "chars", "est_usd", "status"])
        w.writerow([dt.datetime.now().isoformat(timespec="seconds"), slug, lang, model, voice,
                    chars, f"{usd:.4f}", status])


def synthesize(text: str, voice: str, model: str, output_format: str, key: str) -> bytes:
    body = json.dumps({"text": text, "model_id": model}).encode()
    req = urllib.request.Request(
        API.format(voice_id=voice, output_format=output_format), data=body, method="POST",
        headers={"xi-api-key": key, "Content-Type": "application/json", "Accept": "audio/mpeg"})
    with urllib.request.urlopen(req, timeout=180) as resp:
        return resp.read()


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--place", action="append", choices=PLACES, help="repeatable; default: all places")
    p.add_argument("--lang", action="append", choices=LANGS, help="repeatable; default: en and ar")
    p.add_argument("--model", default=DEFAULT_MODEL, choices=sorted(PRICE_PER_1K))
    p.add_argument("--format", default=DEFAULT_FORMAT, dest="output_format")
    p.add_argument("--voice-en", default=os.environ.get("ELEVENLABS_VOICE_EN"))
    p.add_argument("--voice-ar", default=os.environ.get("ELEVENLABS_VOICE_AR"))
    p.add_argument("--cap", type=float, default=10.0, help="monthly USD cap across usage-log.csv")
    p.add_argument("--run", action="store_true", help="make paid API calls (default: dry run)")
    p.add_argument("--yes", action="store_true", help="skip the typed confirmation")
    p.add_argument("--force", action="store_true", help="regenerate MP3s that already exist")
    a = p.parse_args()

    price = PRICE_PER_1K[a.model]
    voices = {"en": a.voice_en, "ar": a.voice_ar}
    jobs = []
    for slug, lang, path in scripts(a.place or list(PLACES), a.lang or list(LANGS)):
        text = path.read_text(encoding="utf-8").strip()
        out = OUT / slug / f"narration.{lang}.mp3"
        skip = out.exists() and not a.force
        jobs.append((slug, lang, text, out, skip))

    print(f"model {a.model}, format {a.output_format}, ${price:.2f} per 1,000 characters")
    print(f"{'place':<14}{'lang':<6}{'chars':>7}{'est USD':>10}  output -> upload to")
    total_chars = 0
    for slug, lang, text, out, skip in jobs:
        cost = len(text) / 1000 * price
        if not skip:
            total_chars += len(text)
        note = "  (exists, skipped)" if skip else ""
        print(f"{slug:<14}{lang:<6}{len(text):>7}{cost:>10.3f}  {out.relative_to(ROOT)} -> "
              f"place-audio/{slug}/narration.{lang}.mp3{note}")
    total = total_chars / 1000 * price
    spent = month_spend()
    print(f"total to generate: {total_chars} chars, about ${total:.2f} "
          f"(this month so far ${spent:.2f} of ${a.cap:.2f} cap)")

    if not a.run:
        print("dry run: nothing was called. Add --run (and voice ids) to generate.")
        return
    key = os.environ.get("ELEVENLABS_API_KEY")
    if not key:
        sys.exit("set ELEVENLABS_API_KEY")
    todo = [j for j in jobs if not j[4]]
    missing = sorted({lang for _, lang, *_ in todo if not voices[lang]})
    if missing:
        sys.exit(f"no voice id for {', '.join(missing)}: pass --voice-<lang> or ELEVENLABS_VOICE_<LANG>")
    if spent + total > a.cap:
        sys.exit(f"stopping: ${spent:.2f} + ${total:.2f} would pass the ${a.cap:.2f} monthly cap")
    if not a.yes and input(f"Spend about ${total:.2f} on {len(todo)} files? Type yes: ").strip() != "yes":
        sys.exit("cancelled")

    for slug, lang, text, out, _ in todo:
        cost = len(text) / 1000 * price
        try:
            audio = synthesize(text, voices[lang], a.model, a.output_format, key)
        except urllib.error.HTTPError as e:
            log_call(slug, lang, a.model, voices[lang], len(text), 0, f"http {e.code}")
            sys.exit(f"{slug}/{lang}: HTTP {e.code} {e.read()[:300]!r} (no retry)")
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(audio)
        log_call(slug, lang, a.model, voices[lang], len(text), cost, "ok")
        print(f"wrote {out.relative_to(ROOT)} ({len(audio) / 1024:.0f} KB)")
    print("Upload each file to place-audio/<slug>/narration.<lang>.mp3, then re-run "
          "supabase/content/20261202_focus_three_places.sql.")


if __name__ == "__main__":
    main()
