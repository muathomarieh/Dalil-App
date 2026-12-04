"""Builds the landmark dataset from Wikimedia Commons.

Steps (each is cached, so re-running only does the missing work):
  1. collect  - walk the categories in sources.json and cache file metadata (data/cache/*.json)
  2. select   - license + quality filters on metadata, manual exclusions, seeded per-source caps
  3. download - fetch the 960 px Commons thumbnail of every selected file (data/images/<class>/)
  4. clean    - drop grayscale/historical images, exact and near duplicates (perceptual hash)
  5. split    - seeded stratified 70/15/15 split by leakage groups (near-duplicate clusters and
                same author + same capture day never straddle two splits)

Writes manifest.csv (one row per image) and report/DATASET.md.

Usage: python scripts/build_dataset.py [--offline]
"""

from __future__ import annotations

import argparse
import collections
import csv
import hashlib
import html
import io
import json
import random
import re
import sys
import time
from pathlib import Path

import imagehash
import numpy as np
import requests
from PIL import Image
from sklearn.model_selection import StratifiedGroupKFold

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
CACHE = DATA / "cache"
IMAGES = DATA / "images"
MANIFEST = ROOT / "manifest.csv"
REPORT = ROOT / "report" / "DATASET.md"
SEED = 42

API = "https://commons.wikimedia.org/w/api.php"
USER_AGENT = (
  "DalilLandmarkDataset/1.0 (landmark photo classifier dataset builder for the Dalil travel app; "
  "serial low-rate requests, thumbnails only) python-requests/" + requests.__version__
)
API_DELAY = 6.5       # seconds between API calls (stays under the 10 req/min anonymous tier)
DOWNLOAD_DELAY = 1.5  # seconds between thumbnail downloads
THUMB_WIDTH = 960     # a standard Commons thumbnail step (~1024 px)
STORE_MAX_SIDE = 768  # images are stored downscaled to save disk; training uses 224-288 px

EXT_FIELDS = "LicenseShortName|License|LicenseUrl|Artist|Categories|ImageDescription|DateTimeOriginal|UsageTerms"

# Real photos only: these words in a title, category or description mark maps, plans, drawings,
# scans, artwork reproductions, text and logos.
REJECT = re.compile(
  r"\bmaps?\b|\bplans?\b|floor ?plan|\bdrawings?\b|\bsketch|\bdiagram|\bscan(ned)?\b|engraving|lithograph"
  r"|illustration|watercolou?r|\bpainting by\b|\bpaintings by\b|postcards?|\bstamps? of\b|\bcoins?\b|banknote|\blogos?\b"
  r"|\bposters?\b|\bbook\b|\bpage\b|\btext\b|\bdocuments?\b|\btickets?\b|\bchart\b|satellite|\baerial\b|\bsvg\b"
  r"|historical images|library of congress|matson|american colony|bonfils|\bfrith\b|david roberts|laborde"
  r"|\bmusil\b|burckhardt|\b1[5-8][0-9]{2}\b|\b19[0-5][0-9]s?\b|(petra|khazneh|deir) in art\b|reconstruction|\bmodel of\b|\b3d\b|render"
  r"|panorama|\bscreenshot|\bsigns?\b|\bplaque|information board|\bpdf\b|\bcollage",
  re.IGNORECASE,
)
FREE_LICENSE = re.compile(r"^(cc0|cc-zero|public domain|pd\b|pd-|cc[- ]by(-sa)?[- ]\d)", re.IGNORECASE)
NON_FREE = re.compile(r"\bnc\b|\bnd\b|-nc|-nd|non-?commercial", re.IGNORECASE)


# MARK: - Commons API

class Commons:
  def __init__(self) -> None:
    self.session = requests.Session()
    self.session.headers.update({"User-Agent": USER_AGENT, "Accept-Encoding": "gzip"})
    self.last_call = 0.0

  def _wait(self, delay: float) -> None:
    pause = self.last_call + delay - time.monotonic()
    if pause > 0:
      time.sleep(pause)
    self.last_call = time.monotonic()

  def query(self, params: dict) -> dict:
    for attempt in range(8):
      self._wait(API_DELAY)
      response = self.session.get(API, params={**params, "format": "json", "maxlag": 5}, timeout=60)
      if response.status_code in (429, 503) or "maxlag" in response.text[:200]:
        retry = int(response.headers.get("Retry-After", 30 * (attempt + 1)))
        print(f"  rate limited, waiting {retry}s", flush=True)
        time.sleep(retry)
        continue
      response.raise_for_status()
      return response.json()
    raise RuntimeError("Commons API kept rate limiting")

  def download(self, url: str) -> bytes:
    for attempt in range(6):
      self._wait(DOWNLOAD_DELAY)
      response = self.session.get(url.split("?")[0], timeout=60)  # drop utm_* tracking parameters
      if response.status_code in (429, 503):
        retry = int(response.headers.get("Retry-After", 30 * (attempt + 1)))
        if retry > 60:
          # Commons throttles rendering of individual (usually huge) originals; skip the file
          # instead of stalling the whole run. A later run retries it.
          raise RuntimeError(f"thumbnail rendering throttled for {retry}s")
        print(f"  download throttled ({response.status_code}), waiting {retry}s", flush=True)
        time.sleep(retry)
        continue
      response.raise_for_status()
      return response.content
    raise RuntimeError(f"download kept failing: {url}")

  def subcategories(self, category: str) -> list[str]:
    titles, cont = [], {}
    while True:
      data = self.query({"action": "query", "list": "categorymembers", "cmtitle": category,
                         "cmtype": "subcat", "cmlimit": 500, **cont})
      titles += [m["title"] for m in data.get("query", {}).get("categorymembers", [])]
      if "continue" not in data:
        return titles
      cont = data["continue"]

  def files(self, category: str) -> list[dict]:
    records, cont = [], {}
    while True:
      data = self.query({
        "action": "query", "generator": "categorymembers", "gcmtitle": category, "gcmtype": "file",
        "gcmlimit": 50, "prop": "imageinfo", "iiprop": "url|size|mime|extmetadata|commonmetadata",
        "iiurlwidth": THUMB_WIDTH, "iiextmetadatafilter": EXT_FIELDS, **cont,
      })
      for page in data.get("query", {}).get("pages", {}).values():
        if page.get("imageinfo"):
          records.append(to_record(page, category))
      if "continue" not in data:
        return records
      cont = data["continue"]


def strip_html(value: str) -> str:
  return html.unescape(re.sub(r"<[^>]+>", "", value or "")).strip()


def to_record(page: dict, category: str) -> dict:
  info = page["imageinfo"][0]
  ext = {k: v.get("value", "") for k, v in (info.get("extmetadata") or {}).items()}
  common = {m["name"]: m["value"] for m in (info.get("commonmetadata") or []) if isinstance(m.get("value"), (str, int, float))}
  return {
    "title": page["title"],
    "page_url": info.get("descriptionurl", ""),
    "thumb_url": info.get("thumburl", ""),
    "width": info.get("width", 0),
    "height": info.get("height", 0),
    "mime": info.get("mime", ""),
    "license": strip_html(ext.get("LicenseShortName", "")),
    "license_url": ext.get("LicenseUrl", ""),
    "author": strip_html(ext.get("Artist", ""))[:200],
    "categories": ext.get("Categories", ""),
    "description": strip_html(ext.get("ImageDescription", ""))[:300],
    "date": strip_html(ext.get("DateTimeOriginal", "")) or str(common.get("DateTimeOriginal", "")),
    "camera": f"{common.get('Make', '')} {common.get('Model', '')}".strip(),
    "category": category,
  }


# MARK: - 1. Collect

def cache_path(category: str, depth: int) -> Path:
  slug = re.sub(r"[^A-Za-z0-9]+", "_", category.removeprefix("Category:")).strip("_")
  return CACHE / f"{slug}__d{depth}.json"


def collect(commons: Commons | None, config: dict) -> dict[tuple[str, str], list[dict]]:
  skip = re.compile(config["skip_subcats"], re.IGNORECASE)
  CACHE.mkdir(parents=True, exist_ok=True)
  out = {}
  for label, sources in config["classes"].items():
    for source in sources:
      path = cache_path(source["category"], source["depth"])
      if path.exists():
        out[(label, source["category"])] = json.loads(path.read_text())
        continue
      if commons is None:
        sys.exit(f"missing cache for {source['category']} (run without --offline)")
      print(f"collect {label}: {source['category']} (depth {source['depth']})", flush=True)
      records, seen, frontier = [], set(), [(source["category"], 0)]
      while frontier:
        category, level = frontier.pop(0)
        if category in seen:
          continue
        seen.add(category)
        batch = commons.files(category)
        print(f"  {category}: {len(batch)} files", flush=True)
        records += batch
        if level < source["depth"]:
          frontier += [(c, level + 1) for c in commons.subcategories(category) if not skip.search(c)]
      path.write_text(json.dumps(records, ensure_ascii=False))
      out[(label, source["category"])] = records
  return out


# MARK: - 2. Select

def reject_reason(record: dict) -> str | None:
  if record["mime"] != "image/jpeg":
    return "not a JPEG photo"
  if not record["thumb_url"]:
    return "no thumbnail"
  license_name = record["license"]
  if not FREE_LICENSE.search(license_name) or NON_FREE.search(license_name):
    return "license"
  short, long = sorted((record["width"], record["height"]))
  if short < 480:
    return "too small"
  if long / short > 2.6:
    return "panorama/strip"
  text = " ".join([record["title"], record["categories"], record["description"]])
  if REJECT.search(text):
    return "not a plain photo (keyword)"
  return None


def load_exclusions() -> dict[str, str]:
  path = ROOT / "exclusions.txt"
  out = {}
  if path.exists():
    for line in path.read_text().splitlines():
      line = line.strip()
      if line and not line.startswith("#"):
        title, _, reason = line.partition("\t")
        out[title.strip()] = reason.strip() or "manual"
  return out


def select(collected: dict, config: dict) -> tuple[list[dict], collections.Counter]:
  exclusions = load_exclusions()
  rejected = collections.Counter()
  by_title_labels = collections.defaultdict(set)
  for (label, _), records in collected.items():
    for record in records:
      by_title_labels[record["title"]].add(label)

  chosen, taken = [], set()
  rng = random.Random(SEED)
  for label, sources in config["classes"].items():
    for source in sources:
      candidates = []
      for record in collected[(label, source["category"])]:
        if record["title"] in taken:
          continue
        reason = reject_reason(record)
        if reason is None and len(by_title_labels[record["title"]]) > 1:
          reason = "in two classes"
        if reason:
          rejected[reason] += 1
          continue
        candidates.append(record)
      # de-duplicate titles that appear in several subcategories of one source
      unique = list({r["title"]: r for r in candidates}.values())
      unique.sort(key=lambda r: r["title"])
      rng.shuffle(unique)
      for record in unique[: source["cap"]]:
        taken.add(record["title"])
        # Manual exclusions are applied after sampling, so they never pull a replacement into the sample.
        if record["title"] in exclusions:
          rejected["manual exclusion (visual check)"] += 1
          continue
        chosen.append({**record, "label": label, "group_name": source.get("group", label)})
  return chosen, rejected


# MARK: - 3. Download

def file_name(record: dict) -> str:
  stem = re.sub(r"[^A-Za-z0-9]+", "_", Path(record["title"].removeprefix("File:")).stem)[:60].strip("_")
  digest = hashlib.sha1(record["title"].encode()).hexdigest()[:8]
  return f"{stem}_{digest}.jpg"


def download(commons: Commons | None, chosen: list[dict]) -> list[dict]:
  ready = []
  for i, record in enumerate(chosen):
    path = IMAGES / record["label"] / file_name(record)
    if not path.exists():
      if commons is None:
        continue
      try:
        raw = commons.download(record["thumb_url"])
        image = Image.open(io.BytesIO(raw)).convert("RGB")
        image.thumbnail((STORE_MAX_SIDE, STORE_MAX_SIDE), Image.LANCZOS)
        path.parent.mkdir(parents=True, exist_ok=True)
        image.save(path, "JPEG", quality=90)
      except Exception as error:  # noqa: BLE001 - a bad file is skipped, not fatal
        print(f"  skip {record['title']}: {error}", flush=True)
        continue
      if i % 50 == 0:
        print(f"  downloaded {i}/{len(chosen)}", flush=True)
    ready.append({**record, "file": str(path.relative_to(DATA))})
  return ready


# MARK: - 4. Clean

def colorfulness(image: Image.Image) -> float:
  hsv = np.asarray(image.convert("HSV").resize((128, 128)), dtype=np.float32)
  return float(hsv[..., 1].mean() / 255.0)


def clean(records: list[dict]) -> tuple[list[dict], collections.Counter, np.ndarray, dict]:
  dropped = collections.Counter()
  kept = []
  for record in records:
    with Image.open(DATA / record["file"]) as image:
      image = image.convert("RGB")
      if colorfulness(image) < 0.06:
        dropped["grayscale/historical"] += 1
        continue
      record["phash"] = str(imagehash.phash(image, hash_size=8))
      record["sha1"] = hashlib.sha1((DATA / record["file"]).read_bytes()).hexdigest()
    kept.append(record)

  hashes = np.array([[int(b) for b in bin(int(r["phash"], 16))[2:].zfill(64)] for r in kept], dtype=np.uint8)
  distances = (hashes[:, None, :] != hashes[None, :, :]).sum(-1) if len(kept) else np.zeros((0, 0))

  # Near duplicates (<= 6 bits): keep the first (largest original) of each cluster; if the cluster
  # spans two classes the image is ambiguous and every copy goes.
  order = sorted(range(len(kept)), key=lambda i: -(kept[i]["width"] * kept[i]["height"]))
  removed = set()
  for i in order:
    if i in removed:
      continue
    twins = [j for j in np.nonzero(distances[i] <= 6)[0] if j != i and j not in removed]
    twins += [j for j in range(len(kept)) if j != i and j not in removed and kept[j]["sha1"] == kept[i]["sha1"] and j not in twins]
    if not twins:
      continue
    if any(kept[j]["label"] != kept[i]["label"] for j in twins):
      removed.update([i, *twins])
      dropped["near duplicate across classes"] += 1 + len(twins)
    else:
      removed.update(twins)
      dropped["exact/near duplicate"] += len(twins)
  survivors = [r for k, r in enumerate(kept) if k not in removed]
  index = {id(r): k for k, r in enumerate(kept)}
  return survivors, dropped, distances, index


# MARK: - 5. Split

def leakage_groups(records: list[dict], distances: np.ndarray, index: dict) -> list[int]:
  parent = list(range(len(records)))

  def find(x: int) -> int:
    while parent[x] != x:
      parent[x] = parent[parent[x]]
      x = parent[x]
    return x

  def union(a: int, b: int) -> None:
    parent[find(a)] = find(b)

  ids = [index[id(r)] for r in records]
  for a in range(len(records)):
    for b in range(a + 1, len(records)):
      if distances[ids[a], ids[b]] <= 12:
        union(a, b)
  by_shoot = collections.defaultdict(list)
  for k, record in enumerate(records):
    # Same photographer, same place, same hour of the same day = one shoot (burst / walk-around).
    # Only real capture times count; Commons falls back to upload dates, which say nothing.
    stamp = re.match(r"\d{4}[-:]\d{2}[-:]\d{2}[ T]\d{2}", record["date"])
    if record["author"] and stamp:
      by_shoot[(record["label"], record["author"], stamp.group(0))].append(k)
  for members in by_shoot.values():
    for k in members[1:]:
      union(members[0], k)
  return [find(k) for k in range(len(records))]


def split(records: list[dict], groups: list[int]) -> None:
  """Seeded StratifiedGroupKFold: test = one of 7 folds, val = one of 6 folds of the rest. Among the
  folds it picks the one whose per-class share is closest to the target, since a few leakage groups
  are large (one photographer's whole visit) and a fixed fold can leave a class short."""
  labels = np.array([r["label"] for r in records])
  groups_arr = np.array(groups)
  idx = np.arange(len(records))

  def best_fold(candidates: np.ndarray, n_splits: int) -> tuple[np.ndarray, np.ndarray]:
    folds = StratifiedGroupKFold(n_splits=n_splits, shuffle=True, random_state=SEED)
    options = list(folds.split(candidates, labels[candidates], groups_arr[candidates]))

    def deviation(option) -> float:
      held = candidates[option[1]]
      return sum(abs((labels[held] == c).sum() / (labels[candidates] == c).sum() - 1 / n_splits) for c in set(labels))

    keep, held = min(options, key=deviation)
    return candidates[keep], candidates[held]

  rest, test = best_fold(idx, 7)
  train, val = best_fold(rest, 6)
  for i in test:
    records[i]["split"] = "test"
  for i in val:
    records[i]["split"] = "val"
  for i in train:
    records[i]["split"] = "train"
  for record, group in zip(records, groups):
    record["leak_group"] = group


# MARK: - Output

COLUMNS = ["file", "label", "split", "title", "source_url", "author", "license", "license_url",
           "source_category", "group", "leak_group", "width", "height", "phash"]


def write_manifest(records: list[dict]) -> None:
  records.sort(key=lambda r: (r["label"], r["file"]))
  with MANIFEST.open("w", newline="") as handle:
    writer = csv.DictWriter(handle, fieldnames=COLUMNS)
    writer.writeheader()
    for r in records:
      writer.writerow({
        "file": r["file"], "label": r["label"], "split": r["split"], "title": r["title"],
        "source_url": r["page_url"], "author": r["author"], "license": r["license"],
        "license_url": r["license_url"], "source_category": r["category"], "group": r["group_name"],
        "leak_group": r["leak_group"], "width": r["width"], "height": r["height"], "phash": r["phash"],
      })


def license_family(name: str) -> str:
  lower = name.lower()
  if "cc0" in lower or "zero" in lower:
    return "CC0"
  if lower.startswith("pd") or "public domain" in lower:
    return "Public domain"
  if "by-sa" in lower or "by sa" in lower:
    return "CC BY-SA"
  return "CC BY"


def write_report(records, rejected, dropped, chosen_count, downloaded_count) -> None:
  labels = sorted({r["label"] for r in records})
  counts = collections.Counter((r["label"], r["split"]) for r in records)
  lines = ["# Dataset", "", f"Built by `scripts/build_dataset.py` (seed {SEED}) from Wikimedia Commons. "
           f"{len(records)} images after filtering.", "",
           "| class | train | val | test | total | share |", "|---|---:|---:|---:|---:|---:|"]
  for label in labels:
    row = [counts[(label, s)] for s in ("train", "val", "test")]
    lines.append(f"| {label} | {row[0]} | {row[1]} | {row[2]} | {sum(row)} | {sum(row) / len(records):.1%} |")
  totals = [sum(counts[(l, s)] for l in labels) for s in ("train", "val", "test")]
  lines.append(f"| **all** | {totals[0]} | {totals[1]} | {totals[2]} | {len(records)} | 100% |")
  lines += ["", "## `other` by source group", "", "| group | images |", "|---|---:|"]
  for group, n in collections.Counter(r["group_name"] for r in records if r["label"] == "other").most_common():
    lines.append(f"| {group} | {n} |")
  lines += ["", "## Licenses", "", "| license | images |", "|---|---:|"]
  for family, n in collections.Counter(license_family(r["license"]) for r in records).most_common():
    lines.append(f"| {family} | {n} |")
  lines += ["", "Exact licenses:", ""]
  for name, n in collections.Counter(r["license"] for r in records).most_common():
    lines.append(f"- {name}: {n}")
  lines += ["", "## Filtering", "", "Metadata filters (files skipped before download):", ""]
  for reason, n in rejected.most_common():
    lines.append(f"- {reason}: {n}")
  lines += ["", f"Selected for download (after per-source caps): {chosen_count}; downloaded: {downloaded_count} "
            "(the rest were throttled thumbnail renders of very large originals, skipped).", "", "Image filters:", ""]
  for reason, n in dropped.most_common():
    lines.append(f"- {reason}: {n}")
  lines += ["", "Leakage control: images whose perceptual hashes are within 12 bits, and images of the same "
            "class by the same author within the same hour (EXIF capture time), share a `leak_group`; a group is "
            "never split across train/val/test.", ""]
  REPORT.parent.mkdir(parents=True, exist_ok=True)
  REPORT.write_text("\n".join(lines))


def main() -> None:
  parser = argparse.ArgumentParser()
  parser.add_argument("--offline", action="store_true", help="use cached metadata and images only")
  args = parser.parse_args()
  config = json.loads((ROOT / "sources.json").read_text())
  commons = None if args.offline else Commons()

  collected = collect(commons, config)
  chosen, rejected = select(collected, config)
  print(f"selected {len(chosen)}: {collections.Counter(r['label'] for r in chosen)}", flush=True)
  ready = download(commons, chosen)
  records, dropped, distances, index = clean(ready)
  groups = leakage_groups(records, distances, index)
  split(records, groups)
  write_manifest(records)
  write_report(records, rejected, dropped, len(chosen), len(ready))
  print(REPORT.read_text())


if __name__ == "__main__":
  main()
