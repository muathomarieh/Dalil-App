#!/usr/bin/env python3
"""Fill public.knowledge_chunks (the AI chat's RAG knowledge base). See docs/AI_PLAN.md.

Reads
  * content/places/<slug>/{en,ar}.md   place guides, split by `##` heading
  * public.places rows                 name, description, key facts, opening hours, price, location
chunks them (~300-500 tokens, small overlap), embeds the chunks with OpenAI and upserts them by
content hash: unchanged chunks are never re-embedded, chunks that disappeared from a source are deleted.

DRY RUN BY DEFAULT: prints the chunks, token total and estimated cost, and makes no paid call and
no write. Only `--yes` calls OpenAI and writes to the database.

Environment (never printed):
  OPENAI_API_KEY              needed with --yes
  SUPABASE_URL                https://<ref>.supabase.co  (needed with --yes; optional for a dry run,
  SUPABASE_SERVICE_ROLE_KEY   where it only reads place rows and existing hashes)

Examples (from the repo root):
  python3 tools/rag/ingest.py                               # dry run over content/places
  python3 tools/rag/ingest.py --content-dir tools/rag/sample/places
  python3 tools/rag/ingest.py --yes                         # embed + write (costs money)

Standard library only. If `tiktoken` is installed, token counts are exact (cl100k_base, the
tokenizer of text-embedding-3-*); otherwise they are estimated.
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import hashlib
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
EMBEDDING_MODEL = "text-embedding-3-small"   # 1536 dimensions = vector(1536) in the migration
EMBEDDING_PRICE_PER_1M = 0.02                # USD, OpenAI pricing page, checked 2026-12-02
DEFAULT_PLACES = ["petra", "qusayr-amra", "qasr-kharana", "jordan-museum", "wadi-rum", "king-abdullah-i-mosque",
                  "royal-automobile-museum", "hashem-restaurant", "souk-jara"]
USAGE_LOG = Path("/Applications/Developer/Unity/Wallbreak/Tools/ai-usage-log.csv")
EMBED_BATCH = 64
DAYS = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]


# ---------------------------------------------------------------------------------------------
# Tokens
# ---------------------------------------------------------------------------------------------
try:
    import tiktoken  # type: ignore

    _ENCODING = tiktoken.get_encoding("cl100k_base")

    def count_tokens(text: str) -> int:
        return len(_ENCODING.encode(text))

    TOKENS_EXACT = True
except Exception:  # noqa: BLE001 - optional dependency
    _ARABIC = re.compile(r"[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]")

    def count_tokens(text: str) -> int:
        # cl100k: ~4 characters per token for English; Arabic letters cost ~1 token per 1.5-2 chars.
        arabic = len(_ARABIC.findall(text))
        return max(1, round((len(text) - arabic) / 4 + arabic / 1.7))

    TOKENS_EXACT = False


# ---------------------------------------------------------------------------------------------
# Chunks
# ---------------------------------------------------------------------------------------------
@dataclass
class Chunk:
    slug: str | None
    lang: str
    source: str
    heading: str
    chunk_index: int
    content: str
    place_name: str
    embed_text: str = ""
    token_count: int = 0
    content_hash: str = ""

    def finalize(self) -> "Chunk":
        title = f"{self.place_name} - {self.heading}" if self.heading else self.place_name
        self.embed_text = f"{title}\n\n{self.content}".strip()
        self.token_count = count_tokens(self.embed_text)
        digest = hashlib.sha256()
        for part in (EMBEDDING_MODEL, self.lang, self.source, self.embed_text):
            digest.update(part.encode("utf-8"))
            digest.update(b"\x00")
        self.content_hash = digest.hexdigest()
        return self


@dataclass
class Place:
    id: str
    slug: str
    name: str
    row: dict = field(default_factory=dict)


SENTENCE_END = re.compile(r"(?<=[.!?؟。])\s+")


def split_long(paragraph: str, max_tokens: int) -> list[str]:
    """A paragraph over the limit is split at sentence ends (or hard-cut as a last resort)."""
    if count_tokens(paragraph) <= max_tokens:
        return [paragraph]
    pieces: list[str] = []
    current = ""
    for sentence in SENTENCE_END.split(paragraph):
        candidate = f"{current} {sentence}".strip()
        if current and count_tokens(candidate) > max_tokens:
            pieces.append(current)
            current = sentence
        else:
            current = candidate
    if current:
        pieces.append(current)
    out: list[str] = []
    for piece in pieces:
        while count_tokens(piece) > max_tokens:
            cut = max(1, len(piece) * max_tokens // count_tokens(piece))
            out.append(piece[:cut])
            piece = piece[cut:]
        out.append(piece)
    return out


def overlap_tail(parts: list[str], overlap_tokens: int) -> list[str]:
    """The last paragraph (or its last sentences) of a chunk, at most `overlap_tokens` long."""
    if not parts or overlap_tokens <= 0:
        return []
    last = parts[-1]
    if count_tokens(last) <= overlap_tokens:
        return [last]
    sentences = SENTENCE_END.split(last)
    tail: list[str] = []
    for sentence in reversed(sentences):
        if count_tokens(" ".join([sentence, *tail])) > overlap_tokens:
            break
        tail.insert(0, sentence)
    return [" ".join(tail)] if tail else []


def chunk_section(text: str, max_tokens: int, overlap_tokens: int) -> list[str]:
    paragraphs: list[str] = []
    for block in re.split(r"\n\s*\n", text.strip()):
        block = block.strip()
        if block:
            paragraphs.extend(split_long(block, max_tokens))
    chunks: list[str] = []
    current: list[str] = []
    fresh = 0  # paragraphs in `current` that are not overlap
    for paragraph in paragraphs:
        candidate = "\n\n".join([*current, paragraph])
        if fresh and count_tokens(candidate) > max_tokens:
            chunks.append("\n\n".join(current))
            current = overlap_tail(current, overlap_tokens)
            if count_tokens("\n\n".join([*current, paragraph])) > max_tokens:
                current = []
            fresh = 0
        current.append(paragraph)
        fresh += 1
    if fresh:
        chunks.append("\n\n".join(current))
    return chunks


def parse_markdown(text: str) -> tuple[str | None, list[tuple[str, str]]]:
    """(H1 title, [(## heading, body)]). Text before the first `##` gets the heading ''."""
    title = None
    sections: list[tuple[str, list[str]]] = [("", [])]
    for line in text.splitlines():
        if line.startswith("# ") and title is None and not any(body for _, body in sections):
            title = line[2:].strip()
        elif line.startswith("## "):
            sections.append((line[3:].strip(), []))
        else:
            sections[-1][1].append(line)
    return title, [(heading, "\n".join(body).strip()) for heading, body in sections if "\n".join(body).strip()]


def markdown_chunks(content_dir: Path, places: dict[str, Place], max_tokens: int, overlap: int) -> list[Chunk]:
    chunks: list[Chunk] = []
    if not content_dir.is_dir():
        print(f"! {display_path(content_dir)} does not exist yet: no guide files.")
        return chunks
    for path in sorted(content_dir.glob("*/*.md")):
        slug, lang = path.parent.name, path.stem
        if lang not in ("en", "ar"):
            print(f"! skipping {display_path(path)}: file name must be en.md or ar.md")
            continue
        title, sections = parse_markdown(path.read_text(encoding="utf-8"))
        place = places.get(slug)
        name = place.name if place else (title or slug.replace("-", " ").title())
        if lang == "ar" and title:
            name = f"{title} ({name})" if place and title != place.name else title
        index = 0
        for heading, body in sections:
            for piece in chunk_section(body, max_tokens, overlap):
                chunks.append(Chunk(slug, lang, display_path(path), heading, index, piece, name).finalize())
                index += 1
    return chunks


def describe_hours(hours: dict) -> str:
    parts = []
    for day in DAYS:
        entry = hours.get(day) or {}
        if not entry.get("isOpen"):
            parts.append(f"{day.title()}: closed")
        elif entry.get("openTime") and entry.get("closeTime"):
            parts.append(f"{day.title()}: {entry['openTime']}-{entry['closeTime']}")
        else:
            parts.append(f"{day.title()}: open")
    text = "; ".join(parts)
    if season := hours.get("season"):
        start, end = (dt.datetime.strptime(f"2000-{season[key]}", "%Y-%m-%d").strftime("%-d %B") for key in ("from", "to"))
        text += f". Only open from {start} to {end}, closed the rest of the year"
    return text


def place_row_chunk(place: Place) -> Chunk:
    row = place.row
    lines = [f"{row['name']}: {row.get('subtitle') or ''}".rstrip(": ")]
    lines.append(
        f"Category: {row.get('category')}. City: {row.get('city')}. Address: {row.get('address') or '-'}. "
        f"Coordinates: {row.get('latitude')}, {row.get('longitude')}."
    )
    if row.get("description"):
        lines.append(row["description"])
    if row.get("key_facts"):
        lines.append("Key facts: " + "; ".join(row["key_facts"]) + ".")
    if isinstance(row.get("opening_hours"), dict):
        lines.append("Opening hours (in the Dalil app): " + describe_hours(row["opening_hours"]) + ".")
    pricing = row.get("pricing")
    if pricing == 0 and row.get("category") == "food":
        lines.append("Entry price: none, you pay for what you order.")
    elif pricing is not None:
        lines.append("Entry price (in the Dalil app): " + ("free" if pricing == 0 else f"{pricing} JOD") + ".")
    lines.append("Wheelchair accessible: " + ("yes" if row.get("accessibility") else "not listed") + ".")
    return Chunk(place.slug, "en", f"places:{place.slug}", "Key facts and visiting info", 0,
                 "\n".join(lines), place.name).finalize()


def display_path(path: Path) -> str:
    try:
        return str(path.resolve().relative_to(REPO_ROOT))
    except ValueError:
        return str(path)


# ---------------------------------------------------------------------------------------------
# HTTP (Supabase PostgREST with the service role, OpenAI)
# ---------------------------------------------------------------------------------------------
class Http:
    def __init__(self, base: str, headers: dict[str, str]):
        self.base = base.rstrip("/")
        self.headers = headers

    def request(self, method: str, path: str, body=None, extra: dict[str, str] | None = None):
        data = json.dumps(body).encode("utf-8") if body is not None else None
        req = urllib.request.Request(f"{self.base}{path}", data=data, method=method,
                                     headers={**self.headers, "Content-Type": "application/json", **(extra or {})})
        try:
            with urllib.request.urlopen(req, timeout=120) as response:
                text = response.read().decode("utf-8")
                return json.loads(text) if text.strip() else None
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", "replace")[:400]
            sys.exit(f"x {method} {path.split('?')[0]} failed: HTTP {error.code} {detail}")
        except urllib.error.URLError as error:
            sys.exit(f"x {method} {path.split('?')[0]} failed: {error.reason}")


def supabase_client() -> Http | None:
    url, key = os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
    if not url or not key:
        return None
    return Http(f"{url.rstrip('/')}/rest/v1", {"apikey": key, "Authorization": f"Bearer {key}"})


def load_places(db: Http, slugs: list[str]) -> dict[str, Place]:
    rows = db.request("GET", "/places?select=id,slug,name,subtitle,description,latitude,longitude,address,city,"
                             "category,key_facts,opening_hours,pricing,accessibility")
    wanted = set(slugs)
    return {r["slug"]: Place(r["id"], r["slug"], r["name"], r) for r in rows or [] if not wanted or r["slug"] in wanted}


def existing_hashes(db: Http, sources: list[str]) -> dict[str, set[str]]:
    out: dict[str, set[str]] = {}
    for start in range(0, len(sources), 40):
        batch = sources[start:start + 40]
        values = ",".join(f'"{s}"' for s in batch)
        rows = db.request("GET", "/knowledge_chunks?select=source,content_hash&source=in." + urllib.parse.quote(f"({values})"))
        for row in rows or []:
            out.setdefault(row["source"], set()).add(row["content_hash"])
    return out


def embed_all(texts: list[str], api_key: str) -> tuple[list[list[float]], int]:
    client = Http("https://api.openai.com/v1", {"Authorization": f"Bearer {api_key}"})
    vectors: list[list[float]] = []
    tokens = 0
    for start in range(0, len(texts), EMBED_BATCH):
        batch = texts[start:start + EMBED_BATCH]
        result = client.request("POST", "/embeddings", {"model": EMBEDDING_MODEL, "input": batch})
        data = sorted(result["data"], key=lambda d: d["index"])
        vectors.extend(d["embedding"] for d in data)
        tokens += int(result.get("usage", {}).get("prompt_tokens", 0))
        print(f"  embedded {min(start + EMBED_BATCH, len(texts))}/{len(texts)}")
    return vectors, tokens


def log_usage(cost: float, output: str) -> None:
    new_file = not USAGE_LOG.exists()
    USAGE_LOG.parent.mkdir(parents=True, exist_ok=True)
    with USAGE_LOG.open("a", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        if new_file:
            writer.writerow(["date", "service", "model", "purpose", "cost_usd", "output"])
        writer.writerow([dt.date.today().isoformat(), "openai-embeddings", EMBEDDING_MODEL,
                         "Dalil RAG ingestion", f"{cost:.6f}", output])


# ---------------------------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------------------------
def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--content-dir", type=Path, default=REPO_ROOT / "content" / "places")
    parser.add_argument("--places", default=",".join(DEFAULT_PLACES),
                        help="place slugs whose rows are ingested (comma separated, 'all' for every place)")
    parser.add_argument("--max-tokens", type=int, default=450, help="target chunk size (default 450)")
    parser.add_argument("--overlap", type=int, default=60, help="overlap carried into the next chunk (default 60)")
    parser.add_argument("--show", action="store_true", help="print every chunk's text")
    parser.add_argument("--yes", action="store_true", help="really embed (paid) and write to the database")
    args = parser.parse_args()

    slugs = [] if args.places == "all" else [s.strip() for s in args.places.split(",") if s.strip()]
    db = supabase_client()
    if args.yes and (db is None or not os.environ.get("OPENAI_API_KEY")):
        sys.exit("x --yes needs OPENAI_API_KEY, SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in the environment.")

    places = load_places(db, slugs) if db else {}
    if db is None:
        print("! SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY not set: place rows are skipped and every chunk counts as new.")
    elif slugs and set(slugs) - set(places):
        print(f"! unknown place slugs: {', '.join(sorted(set(slugs) - set(places)))}")

    chunks = markdown_chunks(args.content_dir, places, args.max_tokens, args.overlap)
    chunks += [place_row_chunk(p) for p in places.values()]
    unknown = sorted({c.slug for c in chunks if c.slug and c.slug not in places and db})
    if unknown:
        print(f"! guide folders with no matching place row (stored with place_id = null): {', '.join(unknown)}")

    seen: set[str] = set()
    chunks = [c for c in chunks if not (c.content_hash in seen or seen.add(c.content_hash))]
    sources = sorted({c.source for c in chunks})
    existing = existing_hashes(db, sources) if db else {}
    new = [c for c in chunks if c.content_hash not in existing.get(c.source, set())]
    keep = {c.content_hash for c in chunks}
    stale = {s: sorted(h - keep) for s, h in existing.items() if h - keep}

    print(f"\nSources: {len(sources)}  chunks: {len(chunks)}  new or changed: {len(new)}  "
          f"stale to delete: {sum(len(h) for h in stale.values())}")
    for source in sources:
        in_source = [c for c in chunks if c.source == source]
        print(f"  {source}: {len(in_source)} chunk(s), {sum(c.token_count for c in in_source)} tokens")
        if args.show:
            for c in in_source:
                print(f"    [{c.chunk_index}] {c.heading or '(intro)'} - {c.token_count} tokens\n"
                      + "\n".join("      " + line for line in c.content.splitlines()))
    sizes = sorted(c.token_count for c in chunks)
    if sizes:
        print(f"Chunk size: min {sizes[0]}, median {sizes[len(sizes) // 2]}, max {sizes[-1]} tokens"
              f"{'' if TOKENS_EXACT else ' (estimated; pip install tiktoken for exact counts)'}")
    tokens = sum(c.token_count for c in new)
    cost = tokens / 1_000_000 * EMBEDDING_PRICE_PER_1M
    print(f"To embed: {tokens} tokens with {EMBEDDING_MODEL} = ~${cost:.6f} "
          f"(${EMBEDDING_PRICE_PER_1M}/1M tokens; all chunks: ${sum(sizes) / 1_000_000 * EMBEDDING_PRICE_PER_1M:.6f})")

    if not args.yes:
        print("\nDry run: nothing was embedded or written. Re-run with --yes to do it.")
        return 0

    assert db is not None
    if new:
        vectors, used = embed_all([c.embed_text for c in new], os.environ["OPENAI_API_KEY"])
        real_cost = used / 1_000_000 * EMBEDDING_PRICE_PER_1M
        log_usage(real_cost, f"{len(new)} chunks into knowledge_chunks")
        rows = [{
            "place_id": places[c.slug].id if c.slug in places else None,
            "lang": c.lang, "source": c.source, "heading": c.heading, "chunk_index": c.chunk_index,
            "content": c.content, "token_count": c.token_count, "content_hash": c.content_hash,
            "embedding_model": EMBEDDING_MODEL, "embedding": vector,
        } for c, vector in zip(new, vectors)]
        for start in range(0, len(rows), 50):
            db.request("POST", "/knowledge_chunks?on_conflict=content_hash", rows[start:start + 50],
                       {"Prefer": "resolution=merge-duplicates,return=minimal"})
        print(f"Upserted {len(rows)} chunk(s); {used} tokens, ${real_cost:.6f} (logged to {USAGE_LOG}).")
    for source, hashes in stale.items():
        for start in range(0, len(hashes), 40):
            values = ",".join(hashes[start:start + 40])
            db.request("DELETE", f"/knowledge_chunks?source=eq.{urllib.parse.quote(source)}&content_hash=in.({values})",
                       extra={"Prefer": "return=minimal"})
        print(f"Deleted {len(hashes)} stale chunk(s) of {source}.")
    print("Done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
