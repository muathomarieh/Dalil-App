"""Replace the inlaid star on the icon with an exact seven-pointed gold star (as on Jordan's flag)."""
import math, sys
import cv2, numpy as np
from PIL import Image, ImageDraw, ImageFilter
src_path, out_path = sys.argv[1], sys.argv[2]
im = np.asarray(Image.open(src_path).convert("RGB")).copy()
a = im.astype(float); r, g, b = a[..., 0], a[..., 1], a[..., 2]
CX, CY, R_OUT, R_IN = 511.5, 283.0, 37.0, 16.5

# 1. Paint stone over the old star: every pixel near it whose colour is off the local stone colour.
yy, xx = np.mgrid[0:1024, 0:1024]
ring = ((xx - CX) ** 2 + (yy - CY) ** 2 <= 50 ** 2) & ((xx - CX) ** 2 + (yy - CY) ** 2 >= 44 ** 2)
stone = np.median(a[ring], axis=0)
disk = (xx - CX) ** 2 + (yy - CY) ** 2 <= 44 ** 2
off = np.sqrt(((a - stone) ** 2).sum(axis=2)) > 50
gold = (g / np.maximum(r, 1) > 0.72) & (b / np.maximum(r, 1) < 0.45) & (r > 150)
mask = cv2.dilate((((off | gold) & disk) * 255).astype("uint8"), np.ones((5, 5), np.uint8))
smooth = cv2.inpaint(im, mask, 9, cv2.INPAINT_TELEA).astype(float)
# The fill is smooth; add back stone grain (high-pass detail) from a spot lower down the same stroke.
DX, DY = 70, 95
donor = np.roll(a, (-DY, -DX), axis=(0, 1))
detail = donor - cv2.GaussianBlur(donor, (0, 0), 5)
feather = cv2.GaussianBlur(mask.astype(float) / 255, (0, 0), 3)[..., None]
clean = np.clip(smooth + detail * feather, 0, 255).astype("uint8")

# 2. Draw the star at 4x and scale down for smooth edges.
S = 4
def pt(i, rad):
    ang = -math.pi / 2 + i * math.pi / 7
    return (CX * S + rad * S * math.cos(ang), CY * S + rad * S * math.sin(ang))
outer = [pt(i, R_OUT if i % 2 == 0 else R_IN) for i in range(14)]
layer = Image.new("RGBA", (1024 * S, 1024 * S), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)
c = (CX * S, CY * S)
light = math.radians(-135)  # light from the upper left
for i in range(0, 14, 2):
    tip, left, right = outer[i], outer[i - 1], outer[(i + 1) % 14]
    for side in (left, right):
        mid = ((tip[0] + side[0]) / 2 - c[0], (tip[1] + side[1]) / 2 - c[1])
        lit = math.cos(math.atan2(mid[1], mid[0]) - light)  # -1..1
        t = (lit + 1) / 2
        col = tuple(int(lo + (hi - lo) * t) for lo, hi in zip((196, 128, 18), (255, 236, 140)))
        d.polygon([c, tip, side], fill=col + (255,))
# Groove around the inlay and a thin dark-gold outline.
groove = Image.new("L", layer.size, 0)
ImageDraw.Draw(groove).polygon(outer, fill=255)
groove = groove.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.GaussianBlur(6))
shadow = Image.new("RGBA", layer.size, (90, 45, 20, 0)); shadow.putalpha(groove.point(lambda v: int(v * 0.55)))
ImageDraw.Draw(layer).line(outer + [outer[0]], fill=(122, 78, 16, 255), width=5, joint="curve")
# Glint on the upper-left point.
gl = Image.new("RGBA", layer.size, (0, 0, 0, 0))
gx, gy = pt(12, 20)
ImageDraw.Draw(gl).ellipse([gx - 6, gy - 6, gx + 6, gy + 6], fill=(255, 255, 240, 150))
gl = gl.filter(ImageFilter.GaussianBlur(8))

base = Image.fromarray(clean).convert("RGBA").resize(layer.size, Image.LANCZOS)
base.alpha_composite(shadow); base.alpha_composite(layer); base.alpha_composite(gl)
out = base.resize((1024, 1024), Image.LANCZOS).convert("RGB")
out.save(out_path)
out.crop((440, 210, 590, 360)).resize((450, 450), Image.LANCZOS).save(out_path.replace(".png", "-zoom.png"))
