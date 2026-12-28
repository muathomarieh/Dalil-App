"""King Abdullah I Mosque in Amman, built here from photographs and its OpenStreetMap ground plan: the
35-metre blue mosaic dome on its folded stone skirt, the eight-sided prayer hall and two minarets. The
courtyard is simplified and the minarets stand closer than in reality, so the model stays compact.

The Quran verses on the walls are too fine to read at this size, so plain bands of tile stand in their
place rather than broken letters.

  blender -b -P tools/ar-models/king_abdullah_mosque.py -- out-dir
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit

out = sys.argv[sys.argv.index("--") + 1]
kit.start(out)

LIGHT, DARK, CREAM = (0.085, 0.35, 0.47), (0.016, 0.135, 0.3), (0.78, 0.76, 0.68)
FLOOR = -16.0
rng = np.random.default_rng(3)


# MARK: - Drawn pictures

def coordinates(width, height, across, up):
  return np.meshgrid((np.arange(width) + 0.5) / width * across, (np.arange(height) + 0.5) / height * up)


def line(x, y, points, period=None):
  """Distance of every pixel to a polyline; `period` repeats it sideways."""
  best = np.full(x.shape, 1e9, np.float32)
  for shift in ((-period, 0, period) if period else (0,)):
    for (ax, ay), (bx, by) in zip(points, points[1:]):
      ax2, bx2 = ax + shift, bx + shift
      dx, dy = bx2 - ax2, by - ay
      t = np.clip(((x - ax2) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
      best = np.minimum(best, np.hypot(x - ax2 - t * dx, y - ay - t * dy))
  return best


def lay(image, mask, color):
  image[mask] = color


def finish(name, image, grain):
  """Adds the shimmer of small mosaic tiles, then stores the (linear) picture."""
  height, width = image.shape[:2]
  tiles = rng.uniform(1 - grain, 1 + grain, (height // 4, width // 4)).repeat(4, 0).repeat(4, 1)
  values = np.ones((height, width, 4), np.float32)
  values[..., :3] = np.clip(image * tiles[..., None], 0, 1)
  values[..., :3] = np.where(values[..., :3] < 0.0031308, values[..., :3] * 12.92, 1.055 * values[..., :3] ** (1 / 2.4) - 0.055)
  item = kit.picture(name, width, height)
  kit.put(item, values)
  kit.save(item, 92)
  return item


def dome_picture(name, up, panel=6.95):
  """One sixteenth of the dome: panels, windows, the chain of hexagons and the lattice above it."""
  x, y = coordinates(1024, 2048, panel, up)
  image = np.empty((*x.shape, 3), np.float32)
  image[:] = LIGHT
  middle = np.abs(x - panel / 2)
  # The dark panels between the ribs, with a V-shaped foot.
  foot = 1.45 - 0.9 * (1 - middle / (panel / 2))
  inside = np.minimum(np.minimum(y - foot, 2.25 - y), panel / 2 - 0.32 - middle)
  lay(image, inside > -0.17, CREAM)
  lay(image, inside > 0, DARK)
  # Windows: four to a panel, each with a small one above.
  bay = panel / 4
  across = np.abs((x % bay) - bay / 2)
  frame = np.maximum(across - 0.62, np.abs(y - 3.75) - 1.18)
  small = np.maximum(across - 0.2, np.abs(y - 5.28) - 0.3)
  for shape in (frame, small):
    lay(image, shape < 0.12, CREAM)
    lay(image, shape < 0.0, (0.035, 0.024, 0.018))
  lattice = (np.abs(((x * 3 + y * 3) % 1) - 0.5) < 0.1) | (np.abs(((x * 3 - y * 3) % 1) - 0.5) < 0.1)
  lay(image, (frame < -0.08) & lattice, (0.09, 0.06, 0.04))
  # A chain of long hexagons.
  half, low, high = panel / 2, 7.15, 8.75
  mid = (low + high) / 2
  chain = np.minimum(
    line(x, y, [(0, mid - 0.25), (0.55, high), (half - 0.55, high), (half, mid - 0.25), (half + 0.55, high), (panel - 0.55, high), (panel, mid - 0.25)], panel),
    line(x, y, [(0, mid + 0.25), (0.55, low), (half - 0.55, low), (half, mid + 0.25), (half + 0.55, low), (panel - 0.55, low), (panel, mid + 0.25)], panel))
  side = np.abs((x % half) - half / 2)
  body = np.maximum(np.abs(y - mid) - 0.8, side - (half / 2 - 0.1) + np.clip(np.abs(y - mid) - 0.05, 0, None) * 0.7)
  lay(image, (chain < 0.32) | (body < 0), DARK)
  lay(image, chain < 0.12, CREAM)
  # The lattice: two crossing zigzags with a small diamond on every second peak.
  step = panel / 8
  zig = [(i * step, 11.0 if i % 2 else 12.6) for i in range(9)]
  zag = [(i * step, 12.6 if i % 2 else 11.0) for i in range(9)]
  tall = []
  for i in range(2):
    c = half * (i + 0.5)
    tall += [line(x, y, [(c - 2 * step, 11.9), (c, 14.3), (c + 2 * step, 11.9)], panel),
             line(x, y, [(c - 0.1, 14.1), (c - 0.62, 14.75), (c, 15.45), (c + 0.62, 14.75), (c + 0.1, 14.1)], panel)]
  net = np.minimum.reduce([line(x, y, zig, panel), line(x, y, zag, panel), *tall])
  centre = np.abs((x % half) - half / 2)
  filled = (y > 11.15 + np.abs((x % (2 * step)) - step) * 0) & (y < 14.3 - centre * 2.4 / (2 * step) * 1.0) & (y > 11.6)
  lay(image, (net < 0.38) | filled, DARK)
  lay(image, net < 0.13, CREAM)
  return finish(name, image, 0.1)


def portal_picture():
  x, y = coordinates(256, 1024, 2.0, 8.0)
  image = np.empty((*x.shape, 3), np.float32)
  image[:] = LIGHT
  for shape, width in (([(1, 0.4), (1.55, 1.2), (1.55, 4.3), (1, 5.2), (0.45, 4.3), (0.45, 1.2), (1, 0.4)], 0.09),
                       ([(1, 4.7), (1.5, 5.7), (1, 6.9), (0.5, 5.7), (1, 4.7)], 0.09), ([(1, 1.4), (1.2, 1.8), (1.2, 3.8), (1, 4.2), (0.8, 3.8), (0.8, 1.8), (1, 1.4)], 0.05)):
    far = line(x, y, shape)
    lay(image, far < width * 2.6, DARK)
    lay(image, far < width, CREAM)
  return finish("portal_color", image, 0.12)


def stone_picture():
  """Pale limestone blocks: 8 m wide and high, courses of 0.5 m, joints that only just show."""
  size = 1024
  x, y = coordinates(size, size, 8, 8)
  row = np.floor(y / 0.5).astype(int)
  shift = rng.uniform(0, 1.3, 16)[row]
  column = np.floor(((x + shift) % 8) / 1.6).astype(int)
  tone = rng.uniform(0.9, 1.05, (16, 5))[row, column]
  joint = np.minimum(np.abs((y % 0.5) - 0.25) * -1 + 0.25, np.abs((((x + shift) % 8) % 1.6) - 0.8) * -1 + 0.8)
  image = np.array([0.66, 0.6, 0.5], np.float32) * tone[..., None]
  image[joint < 0.022] *= 0.68
  return finish("stone_color", image, 0.045)


stone = kit.paint("stone", (1, 1, 1), image=stone_picture())
roofing = kit.paint("roofing", (0.68, 0.63, 0.54))
dark, bronze = kit.paint("dark", (0.02, 0.018, 0.016)), kit.paint("bronze", (0.06, 0.045, 0.03))
blue, trim, light = kit.paint("blue", DARK), kit.paint("trim", CREAM), kit.paint("light", LIGHT)
portal = kit.paint("portal", (1, 1, 1), image=portal_picture())
parts = []


# MARK: - Shapes

def around(radius, degrees, z=0.0):
  return Vector((radius * math.cos(math.radians(degrees)), radius * math.sin(math.radians(degrees)), z))


def local(degrees, out_, side, z):
  """A point `out_` metres from the centre towards `degrees`, `side` metres to its left."""
  a = math.radians(degrees)
  return Vector((out_ * math.cos(a) - side * math.sin(a), out_ * math.sin(a) + side * math.cos(a), z))


def slab(degrees, out_, side, z, depth, width, height, material=stone):
  """A box whose front faces `degrees`; `out_` is its front face and `z` its underside."""
  parts.append(kit.block("slab", local(degrees, out_ - depth / 2, side, z + height / 2), (depth, width, height), material, 8, degrees))


def panel(degrees, out_, side, z, width, height, material, center=(0, 0)):
  """A flat picture facing `degrees`."""
  corners = [local(degrees, out_, side + s * width / 2, z + h) + Vector((*center, 0)) for s, h in ((-1, 0), (1, 0), (1, height), (-1, height))]
  mesh = bpy.data.meshes.new("panel")
  mesh.from_pydata([tuple(c) for c in corners], [], [(0, 1, 2, 3)])
  layer = mesh.uv_layers.new(name="Tile")
  for index, uv in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
    layer.data[index].uv = uv
  mesh.materials.append(material)
  item = bpy.data.objects.new("panel", mesh)
  bpy.context.scene.collection.objects.link(item)
  parts.append(item)


def finial(x, y, z, size):
  profile = [(0.1, 0), (0.12, 0.3), (0.42, 0.55), (0.12, 0.8), (0.1, 1.1), (0.34, 1.35), (0.1, 1.6), (0.07, 2.2)]
  parts.append(kit.lathe("finial", [(r * size, h * size) for r, h in profile], bronze, 16, (x, y, z)))
  bpy.ops.mesh.primitive_torus_add(major_radius=0.5 * size, minor_radius=0.1 * size, major_segments=24, minor_segments=8,
                                   location=(x, y, z + 2.7 * size), rotation=(math.radians(90), 0, 0))
  ring = bpy.context.object
  ring.data.materials.append(bronze)
  parts.append(ring)


# MARK: - Dome

def dome(name, profile, x, y, scale, material):
  item = kit.lathe(name, [(r * scale, h * scale) for r, h in profile], material, 128, (x, y, 0), cap=False)
  for loop in item.data.uv_layers["Tile"].data:
    loop.uv.x *= 16
  return item


profile = [(17.75, -1.2), (17.75, 5.0), (17.62, 6.2), (17.15, 7.4), (16.35, 8.6), (15.2, 9.8), (13.75, 10.9), (12.0, 11.9), (10.0, 12.8), (7.7, 13.6), (5.2, 14.3), (2.6, 14.85), (0.01, 15.2)]
# Rounds the hand-measured outline into a smooth curve.
for _ in range(2):
  smooth = [profile[0], profile[1]]
  for before, after in zip(profile[1:], profile[2:]):
    smooth += [tuple(a * 0.75 + b * 0.25 for a, b in zip(before, after)), tuple(a * 0.25 + b * 0.75 for a, b in zip(before, after))]
  profile = smooth + [profile[-1]]
length = sum(math.dist(a, b) for a, b in zip(profile, profile[1:]))
mosaic = kit.paint("dome", (1, 1, 1), 0.32, image=dome_picture("dome_color", length))
main = dome("dome", profile, 0, 0, 1, mosaic)
finial(0, 0, 15.1, 1.5)


# MARK: - Skirt and prayer hall

CORNER, HALL = 25.0, 22.6
for k in range(8):
  c, m, n = 45 * k + 22.5, 45 * k + 45, 45 * k + 67.5
  high, low, peak = around(17.9, c, 0), around(CORNER, c, -7.0), around(21.6, m, -2.7)
  crown, last, end = around(17.9, m, 0), around(CORNER, n, -7.0), around(17.9, n, 0)
  dip, dip2 = around(17.75, c + 11.25, -0.95), around(17.75, n - 11.25, -0.95)
  parts.append(kit.solid("skirt", [high, dip, low, peak, crown, dip2, last, end],
                         [(0, 2, 1), (1, 2, 3), (1, 3, 4), (4, 3, 5), (5, 3, 6), (5, 6, 7)], stone, 8))
  gable = kit.solid("gable", [low, last, peak], [(0, 1, 2)], stone, 8)
  if gable.data.polygons[0].normal.z < 0:
    gable.data.flip_normals()
  parts.append(gable)
  # The blue band under the folded edge, framed in cream.
  for start, stop in ((low, peak), (last, peak)):
    for drop, height, material, lift in ((0.0, 0.3, trim, 0.1), (0.3, 1.0, blue, 0.1), (0.8, 0.5, light, 0.14), (1.3, 0.25, trim, 0.1)):
      push = around(lift, m)
      band = [start - Vector((0, 0, drop)) + push, stop - Vector((0, 0, drop)) + push, stop - Vector((0, 0, drop + height)) + push, start - Vector((0, 0, drop + height)) + push]
      item = kit.solid("band", band, [(0, 1, 2, 3)], material)
      if item.data.polygons[0].normal.dot(push) < 0:
        item.data.flip_normals()
      parts.append(item)
  # The wall of this side: a projecting panel with the inscription over a recessed wall.
  slab(m, HALL - 0.7, 0, FLOOR, 1.5, 18.6, 9.2)
  slab(m, HALL + 0.5, 0, -12.4, 1.8, 13.4, 5.4)
  for row in range(3):
    panel(m, HALL + 0.55, 0, -11.6 + row * 1.5, 12.2, 0.6, light)
    panel(m, HALL + 0.6, 0, -11.45 + row * 1.5, 11.9, 0.3, blue)
  # The entrance at the corner: two crenellated towers around a blue niche.
  slab(c, CORNER - 2.6, 0, FLOOR, 2, 7.6, 9.4)
  for sign in (-1, 1):
    slab(c, CORNER + 0.6, sign * 2.75, -11.6, 4.4, 3.3, 4.9)
    for piece in (-1, 1):
      slab(c, CORNER + 0.6, sign * 2.75 + piece * 1.12, -6.7, 4.4, 1.06, 1.5)
    slab(c, CORNER - 0.6, sign * 2.75, -6.7, 2.4, 1.3, 0.5)
    slab(c, CORNER + 0.2, sign * 3.65, FLOOR, 4, 1.5, 4.5)
    a, b = sign * 1.1, sign * 2.9
    front, back = CORNER + 0.55, CORNER - 3
    parts.append(kit.solid("brace", [local(c, o, s, z) for o in (front, back) for s, z in ((a, -11.6), (b, -11.6), (b, -13.6))],
                           [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], stone, 8))
    panel(c, CORNER - 2.5, sign * 1.95, FLOOR, 1.5, 6.6, dark)
  panel(c, CORNER - 2.45, 0, FLOOR, 2.2, 8.6, portal)
parts.append(kit.lathe("hall_roof", [(23.4, -8.4), (23.4, -7.0), (16, -5.5)], roofing, 8, turn=22.5, smooth=False))


# MARK: - Minarets

def minaret(x, y, base):
  spot = (x, y, base)
  eight = dict(steps=8, turn=22.5, smooth=False, tile=8)
  parts.append(kit.lathe("foot", [(3.5, 0), (3.5, 7.5), (2.75, 8.6)], stone, center=spot, **eight))
  parts.append(kit.lathe("shaft", [(2.7, 8), (2.42, 38), (2.2, 38), (2.2, 47)], stone, center=spot, **eight))
  parts.append(kit.lathe("corbel", [(2.42, 36.4), (3.9, 39.6), (3.9, 40.9), (3.3, 40.9)], stone, center=spot, **eight))
  parts.append(kit.lathe("lintel", [(3.2, 44.2), (4.35, 44.2), (4.35, 46.0), (3.0, 46.6)], stone, center=spot, **eight))
  parts.append(kit.lathe("gallery", [(2.5, 40.8), (2.5, 44.4)], dark, center=spot, **eight))
  parts.append(kit.lathe("lantern", [(2.55, 46), (2.45, 50.2), (1.6, 51.4), (1.5, 55.2), (0.7, 56.6)], stone, center=spot, **eight))
  for k in range(8):
    turn = 45 * k
    corner = turn + 22.5
    for degrees, out_, z, depth, width, height, material in (
        (corner, 4.25, 40.2, 1.5, 0.95, 5.0, stone), (corner, 4.6, 43.4, 1.6, 1.25, 3.0, stone), (corner, 3.95, 37.8, 1.6, 0.8, 2.6, stone),
        (turn, 2.52, 16, 0.3, 0.42, 7.5, dark), (turn, 2.46, 25.5, 0.3, 0.42, 8.5, dark), (turn, 2.52, 47.4, 0.3, 0.45, 1.2, dark)):
      if degrees == turn and k % 2 and material is dark and z < 40:
        continue
      center = Vector((x, y, base)) + local(degrees, out_ - depth / 2, 0, z + height / 2)
      parts.append(kit.block("detail", center, (depth, width, height), material, 8, degrees))
    # Two blue lines of tile around the foot.
    panel(turn, 3.5 * math.cos(math.pi / 8) + 0.03, 0, base + 5.6, 2.5, 0.35, light, (x, y))
    panel(turn, 3.5 * math.cos(math.pi / 8) + 0.03, 0, base + 4.6, 2.5, 0.35, light, (x, y))
  finial(x, y, base + 56.4, 1.1)


minaret(-33.5, -16.5, FLOOR)
minaret(34.0, 9.0, FLOOR)


# MARK: - Small dome, arcade and terrace

small = dome("small", [(r, h + 1.2) for r, h in profile], 0, 0, 0.36, mosaic)
small.location = (33.5, -11.5, -8.6)
parts.append(kit.lathe("drum", [(6.9, 0), (6.9, 7.0), (7.3, 7.0), (7.3, 7.6), (6, 7.6)], stone, 8, (33.5, -11.5, FLOOR), 22.5, 8, False))
finial(33.5, -11.5, -8.6 + 16.3 * 0.36, 0.7)
for k in range(8):
  turn = 45 * k
  panel(turn, 6.9 * math.cos(math.pi / 8) + 0.04, 0, FLOOR, 2.2, 4.4, dark, (33.5, -11.5))
for i in range(9):
  x = -31 + i * 6.6
  for y in (31.2, 35.4):
    parts.append(kit.block("pillar", (x, y, FLOOR + 2.6), (1.3, 1.3, 5.2), stone, 8))
  if i < 8:
    parts.append(kit.block("shade", (x + 3.3, 33.3, FLOOR + 2.6), (6.6, 0.4, 5.2), dark))
parts.append(kit.block("arcade", (-4.6, 33.3, FLOOR + 6.2), (55.5, 5.4, 2.0), stone, 8))
parts.append(kit.block("terrace", (0, 2.5, FLOOR - 1.0), (86, 70, 2), stone, 8))
for i in range(3):
  parts.append(kit.block("step", (0, -33.2 - i * 0.9, FLOOR - 0.9 - i * 0.5), (26, 1.2, 1.2), roofing))
parts.append(kit.block("ground", (0, 2, FLOOR - 2.3), (90, 76, 0.8), roofing))

body = kit.flatten(parts, "mosque", texture=4096, ao=0.65, reach=6, rough=0.85)
kit.export([body, kit.join([main, small], "domes")], "king-abdullah-i-mosque")
