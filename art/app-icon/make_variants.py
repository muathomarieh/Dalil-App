"""Dark and tinted app icons from the light AI icon: lift the letter off the cream background."""
import sys
import numpy as np
from collections import deque
from PIL import Image, ImageFilter, ImageDraw
I = sys.argv[1]
src = Image.open(f"{I}/icon-source.png").convert("RGB")
a = np.asarray(src).astype(float)
bg = np.concatenate([a[:, :120], a[:, -120:]], axis=1).mean(axis=1, keepdims=True)
dist = np.sqrt(((a - bg) ** 2).sum(axis=2))
H, W = dist.shape; seen = np.zeros((H, W), bool); q = deque()
for x in range(W): q += [(0, x), (H - 1, x)]
for y in range(H): q += [(y, 0), (y, W - 1)]
for p in q: seen[p] = True
while q:
    y, x = q.popleft()
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        ny, nx = y + dy, x + dx
        if 0 <= ny < H and 0 <= nx < W and not seen[ny, nx] and dist[ny, nx] < 9:
            seen[ny, nx] = True; q.append((ny, nx))
m = (Image.fromarray(((~seen) * 255).astype("uint8"))
     .filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(1.4)))
letter = src.convert("RGBA"); letter.putalpha(m)
def grad(top, bottom):
    t = np.linspace(0, 1, 1024)[:, None, None]
    return Image.fromarray(((np.array(top) * (1 - t) + np.array(bottom) * t) * np.ones((1, 1024, 1))).astype("uint8"), "RGB").convert("RGBA")
dark = grad((0x25, 0x30, 0x4D), (0x12, 0x1A, 0x2C))
glow = Image.new("L", (1024, 1024), 0); ImageDraw.Draw(glow).ellipse([250, 200, 830, 820], fill=70)
dark = Image.composite(Image.new("RGBA", (1024, 1024), (0xE0, 0x7A, 0x3F, 255)), dark, glow.filter(ImageFilter.GaussianBlur(120)))
dark.alpha_composite(letter); dark.convert("RGB").save(f"{I}/final-dark.png")
g = src.convert("L").point(lambda v: min(255, int(v * 1.15)))
tint = Image.new("RGB", (1024, 1024), "black"); tint.paste(g.convert("RGB"), (0, 0), m); tint.save(f"{I}/final-tinted.png")
src.save(f"{I}/final-light.png")
sheet = Image.new("RGB", (3 * 420 + 20, 440), "#d8d8d8")
for i, n in enumerate(["light", "dark", "tinted"]):
    im = Image.open(f"{I}/final-{n}.png").resize((400, 400), Image.LANCZOS)
    mk = Image.new("L", (400, 400), 0); ImageDraw.Draw(mk).rounded_rectangle([0, 0, 399, 399], radius=89, fill=255)
    sheet.paste(im, (20 + i * 420, 20), mk)
sheet.save(f"{I}/final-sheet.png")
Image.open(f"{I}/final-dark.png").crop((180, 520, 520, 820)).resize((453, 400)).save(f"{I}/final-edge.png")
