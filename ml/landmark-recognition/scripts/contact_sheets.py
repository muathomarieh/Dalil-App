"""Draws numbered contact sheets of the downloaded images for a manual quality check.

Usage: python scripts/contact_sheets.py <label> [--out DIR]
Each sheet shows 48 thumbnails numbered in manifest order; sheet_index.tsv maps numbers to titles so
rejects can be copied into exclusions.txt.
"""

import argparse
import csv
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent

parser = argparse.ArgumentParser()
parser.add_argument("label")
parser.add_argument("--out", default=str(ROOT / "data" / "sheets"))
args = parser.parse_args()
out = Path(args.out)
out.mkdir(parents=True, exist_ok=True)
rows = [r for r in csv.DictReader((ROOT / "manifest.csv").open()) if r["label"] == args.label]
cell, cols, per = 160, 8, 48
with (out / f"{args.label}_index.tsv").open("w") as index:
  for start in range(0, len(rows), per):
    chunk = rows[start:start + per]
    sheet = Image.new("RGB", (cols * cell, ((len(chunk) + cols - 1) // cols) * cell), "white")
    draw = ImageDraw.Draw(sheet)
    for k, row in enumerate(chunk):
      n = start + k
      index.write(f"{n}\t{row['title']}\n")
      with Image.open(ROOT / "data" / row["file"]) as image:
        image.thumbnail((cell - 4, cell - 4))
        x, y = (k % cols) * cell, (k // cols) * cell
        sheet.paste(image, (x + 2, y + 2))
      draw.rectangle([x + 2, y + 2, x + 34, y + 16], fill="black")
      draw.text((x + 4, y + 3), str(n), fill="yellow")
    sheet.save(out / f"{args.label}_{start // per:02d}.jpg", quality=80)
print(f"{len(rows)} images -> {out}")
