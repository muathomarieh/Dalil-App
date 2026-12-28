"""A craft stall at Souk Jara: two draped tables with twig musicians, carved mirrors, toy cars and
painted pots, embroidered bags on the rail and the market's sign. The pot is a raw Meshy GLB; the rest is
built here from photographs of the market.

  blender -b -P tools/ar-models/souk_jara_stall.py -- pot.glb sign.png out-dir
"""
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit

pot_file, sign_file, out = sys.argv[sys.argv.index("--") + 1:][:3]
kit.start(out)
random.seed(11)
rng = np.random.default_rng(5)


# MARK: - Pictures and colours

def pattern(name, rows, palette, pixel=8):
  """A picture from a small grid of palette numbers, like a cross-stitch chart."""
  grid = np.array(palette, np.float32)[np.array(rows)]
  image = grid.repeat(pixel, 0).repeat(pixel, 1)
  image = image * rng.uniform(0.88, 1.08, image.shape[:2])[..., None]
  values = np.ones((*image.shape[:2], 4), np.float32)
  values[..., :3] = np.clip(image, 0, 1)
  item = kit.picture(name, image.shape[1], image.shape[0])
  kit.put(item, values)
  kit.save(item)
  return item


def stitched():
  """Red cross-stitch on black: eight-pointed stars between zigzag borders."""
  rows = np.zeros((48, 32), int)
  for y in range(48):
    for x in range(32):
      u, v = abs(x - 15.5), abs((y % 24) - 11.5)
      star = (u + v < 11 and (u < 4.6 or v < 4.6 or abs(u - v) < 1.6)) and not (u < 1.2 and v < 1.2) and abs(u + v - 7) > 0.8
      border = x in (1, 30) or (x in (2, 3, 28, 29) and (y + x) % 3 == 0)
      rows[y, x] = 1 if star or border or ((x + y) % 8 == 0 and u + v > 13) else 0
  return pattern("stitch", rows, [(0.02, 0.015, 0.02), (0.68, 0.035, 0.05)])


def checked():
  """The black fishnet of a keffiyeh on white, with a red, black and green edge."""
  rows = np.zeros((48, 32), int)
  for y in range(48):
    for x in range(32):
      a, b = (x + y) % 8, (x - y) % 8
      rows[y, x] = 1 if a in (0, 1) or b in (0, 1) else 0
      if y < 5:
        rows[y, x] = 2 + (x // 4) % 3 if 0 < y < 4 else 0
  return pattern("check", rows, [(0.86, 0.85, 0.82), (0.03, 0.03, 0.035), (0.65, 0.03, 0.04), (0.03, 0.03, 0.03), (0.02, 0.28, 0.1)])


def woven():
  """A Bedouin rug: bands of red, black, cream and orange."""
  rows = np.zeros((96, 32), int)
  for y in range(96):
    for x in range(32):
      band, t = y // 12, y % 12
      zig = abs((x % 8) - 4)
      rows[y, x] = [0, 0, 1, 0, 3, 0, 1, 0][band] if t in (0, 11) else ((2 if abs(t - 5.5) < zig else 0) if band % 2 else (1 if (abs(t - 5.5) + zig) % 6 < 2 else 3 if t in (2, 9) else 0))
  return pattern("rug", rows, [(0.48, 0.03, 0.03), (0.03, 0.025, 0.025), (0.8, 0.72, 0.56), (0.7, 0.25, 0.04)])


def grain(low, high, scale=14):
  def build(nodes, links):
    where, stretch, spots, ramp = (nodes.new(f"ShaderNode{kind}") for kind in ("TexCoord", "Mapping", "TexNoise", "ValToRGB"))
    stretch.inputs["Scale"].default_value = (scale, scale, scale * 0.25)
    spots.inputs["Scale"].default_value, spots.inputs["Detail"].default_value = 3, 5
    links.new(where.outputs["Object"], stretch.inputs[0])
    links.new(stretch.outputs[0], spots.inputs["Vector"])
    links.new(spots.outputs[0], ramp.inputs[0])
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = 0.35, 0.65
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (*low, 1), (*high, 1)
    return ramp.outputs[0]
  return build


def stripes(nodes, links):
  """The awning's cream and yellow canvas."""
  where, split, wave, ramp = (nodes.new(f"ShaderNode{kind}") for kind in ("TexCoord", "SeparateXYZ", "Math", "ValToRGB"))
  wave.operation, wave.inputs[1].default_value = "PINGPONG", 0.16
  links.new(where.outputs["Object"], split.inputs[0])
  links.new(split.outputs["X"], wave.inputs[0])
  links.new(wave.outputs[0], ramp.inputs[0])
  ramp.color_ramp.interpolation = "CONSTANT"
  ramp.color_ramp.elements[1].position = 0.08
  ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (0.84, 0.77, 0.6, 1), (0.8, 0.5, 0.1, 1)
  return ramp.outputs[0]


metal, cord = kit.paint("post", (0.025, 0.025, 0.028)), kit.paint("cord", (0.03, 0.025, 0.02))
cloth, canvas = kit.paint("cloth", (0.8, 0.79, 0.76)), kit.paint("canvas", (1, 1, 1), node=stripes)
twig, bark = kit.paint("twig", (1, 1, 1), node=grain((0.035, 0.016, 0.008), (0.13, 0.06, 0.028), 40)), kit.paint("bark", (0.1, 0.055, 0.03))
honey = kit.paint("honey", (1, 1, 1), node=grain((0.42, 0.17, 0.035), (0.62, 0.3, 0.075), 22))
wood = kit.paint("wood", (1, 1, 1), node=grain((0.2, 0.09, 0.03), (0.33, 0.16, 0.06)))
clay, carved = kit.paint("clay", (0.4, 0.09, 0.02)), kit.paint("carved", (0.62, 0.24, 0.05))
stitch, check, rug = (kit.paint(n, (1, 1, 1), image=i) for n, i in (("stitch", stitched()), ("check", checked()), ("rug", woven())))
board = kit.paint("board", (1, 1, 1), image=bpy.data.images.load(sign_file))
paving = kit.paint("paving", (0.36, 0.33, 0.3))
parts = []


# MARK: - Shapes

def rod(a, b, radius, material=twig, end=None, sides=10):
  """A straight stick from `a` to `b`."""
  a, b = Vector(a), Vector(b)
  item = kit.lathe("rod", [(radius, 0), (end or radius, (b - a).length)], material, sides)
  item.rotation_mode = "QUATERNION"
  item.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(b - a)
  item.location = a
  parts.append(item)


def ball(center, radius, material=twig, squash=1.0):
  profile = [(max(0.0002, radius * math.sin(math.pi * i / 10)), -radius * squash * math.cos(math.pi * i / 10)) for i in range(11)]
  parts.append(kit.lathe("ball", profile, material, 16, center))


def picture_on(material, corners):
  """A flat picture; `corners` run from its lower left anticlockwise."""
  mesh = bpy.data.meshes.new("picture")
  mesh.from_pydata([tuple(c) for c in corners], [], [(0, 1, 2, 3)])
  layer = mesh.uv_layers.new(name="Tile")
  for index, uv in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
    layer.data[index].uv = uv
  mesh.materials.append(material)
  item = bpy.data.objects.new("picture", mesh)
  bpy.context.scene.collection.objects.link(item)
  parts.append(item)


def draped(x, y, z, width, depth, drop):
  """A tablecloth: flat on top, falling in folds that widen towards the ground."""
  loop = []
  for (ax, ay), (bx, by) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
    for i in range(44):
      t = i / 44
      loop.append((ax + (bx - ax) * t, ay + (by - ay) * t))
  count, points = len(loop), []
  levels = [(0.0, 0.0, 0.0), (0.985, 0.0, 0.0), (1.0, 0.008, 0.0)] + [(1.0, drop * k / 7, k / 7) for k in range(1, 8)]
  for size, down, fold in levels:
    for i, (px, py) in enumerate(loop):
      wave = 0.028 * fold * (math.sin(i * 0.71) + 0.6 * math.sin(i * 1.37 + 1)) + 0.03 * fold
      points.append((x + px * (width / 2 * size + wave * abs(px) ** 6), y + py * (depth / 2 * size + wave * abs(py) ** 6), z - down))
  faces = [(r * count + i, r * count + (i + 1) % count, (r + 1) * count + (i + 1) % count, (r + 1) * count + i) for r in range(len(levels) - 1) for i in range(count)]
  item = kit.solid("cloth", points, faces, cloth)
  kit.select([item])
  bpy.ops.object.shade_smooth()
  parts.append(item)


# MARK: - Stall

WIDTH, FRONT, BACK = 2.1, -0.62, 0.62
for x in (-WIDTH / 2, WIDTH / 2):
  for y, top in ((FRONT, 1.98), (BACK, 2.3)):
    rod((x, y, 0), (x, y, top), 0.02, metal)
  rod((x, FRONT, 1.98), (x, BACK, 2.3), 0.014, metal)
for y, z in ((FRONT, 1.98), (BACK, 2.3), (FRONT, 1.72)):
  rod((-WIDTH / 2, y, z), (WIDTH / 2, y, z), 0.014, metal)

columns, rows = 48, 14
points = []
for r in range(rows + 1):
  for c in range(columns + 1):
    u, v = c / columns, r / rows
    sag = 0.05 * math.sin(math.pi * u) * math.sin(math.pi * v) + 0.012 * math.sin(u * 19) * v * (1 - v) * 4
    points.append(((u - 0.5) * (WIDTH + 0.16), FRONT - 0.12 + v * (BACK - FRONT + 0.2), 1.985 + v * 0.35 - sag))
for r in (1, 2):
  for c in range(columns + 1):
    u = c / columns
    points.append(((u - 0.5) * (WIDTH + 0.16), FRONT - 0.125 - 0.01 * r, 1.985 - (0.09 * r + (0.045 * abs(math.sin(u * math.pi * 12)) if r == 2 else 0))))
row = columns + 1
faces = [(r * row + c, r * row + c + 1, (r + 1) * row + c + 1, (r + 1) * row + c) for r in range(rows) for c in range(columns)]
base = (rows + 1) * row
faces += [(c, base + c, base + c + 1, c + 1) for c in range(columns)] + [(base + c, base + row + c, base + row + c + 1, base + c + 1) for c in range(columns)]
awning = kit.solid("awning", points, faces, canvas)
awning.modifiers.new("Thick", "SOLIDIFY").thickness = 0.008
kit.select([awning])
bpy.ops.object.shade_smooth()
parts.append(awning)

LOW, HIGH = 0.72, 1.02
draped(0, -0.28, LOW, 1.96, 0.62, 0.66)
draped(0, 0.3, HIGH, 1.96, 0.46, 0.95)
parts.append(kit.block("ground", (0, 0, -0.03), (2.7, 1.9, 0.06), paving, bevel=0.01))
bricks = [kit.paint("brick", tuple(c * tone for c in (0.4, 0.36, 0.32))) for tone in (0.85, 0.95, 1.05, 1.15)]
for i in range(9):
  for j in range(7):
    parts.append(kit.block("brick", ((i - 4) * 0.297, (j - 3) * 0.265, 0.004), (0.288, 0.256, 0.012), random.choice(bricks), bevel=0.003))

# The sign hangs over the awning on two wooden posts.
for x in (-0.62, 0.62):
  rod((x, FRONT - 0.02, 1.95), (x, FRONT - 0.02, 2.88), 0.024, wood)
parts.append(kit.block("sign", (0, FRONT - 0.06, 2.55), (1.36, 0.035, 0.6), wood, bevel=0.004))
picture_on(board, [(-0.67, FRONT - 0.079, 2.26), (0.67, FRONT - 0.079, 2.26), (0.67, FRONT - 0.079, 2.84), (-0.67, FRONT - 0.079, 2.84)])


# MARK: - Crafts

def figure(x, y, z, turn, pose=0, size=1.0):
  """A musician made of twigs, standing on a slice of a branch."""
  a = math.radians(turn)
  def at(px, py, pz):
    return (x + size * (px * math.cos(a) - py * math.sin(a)), y + size * (px * math.sin(a) + py * math.cos(a)), z + size * pz)
  parts.append(kit.lathe("slice", [(0.05 * size, 0), (0.052 * size, 0.018 * size)], bark, 20, (x, y, z)))
  parts.append(kit.lathe("slice_top", [(0.045 * size, 0), (0.045 * size, 0.0015)], honey, 20, (x, y, z + 0.018 * size)))
  s = size
  rod(at(-0.022, 0.0, 0.02), at(-0.03, -0.012, 0.075), 0.006 * s); rod(at(-0.03, -0.012, 0.075), at(-0.006, 0, 0.135), 0.007 * s)
  rod(at(0.03, -0.01, 0.02), at(0.022, -0.02, 0.078), 0.006 * s); rod(at(0.022, -0.02, 0.078), at(0.006, 0, 0.135), 0.007 * s)
  rod(at(0, 0, 0.13), at(0.004, 0.004, 0.215), 0.0115 * s, end=0.009 * s)
  rod(at(0.004, 0.004, 0.21), at(0.002, 0, 0.235), 0.005 * s)
  ball(at(0.002, -0.002, 0.25), 0.02 * s, honey if pose == 2 else twig)
  ball(at(0.002, 0.0, 0.268), 0.0185 * s, bark, 0.45)
  if pose == 2:  # a drummer
    parts.append(kit.lathe("drum", [(0.03 * s, 0), (0.024 * s, 0.03 * s), (0.034 * s, 0.075 * s)], honey, 20, at(0, -0.05, 0.02)))
    for side in (-1, 1):
      rod(at(side * 0.01, 0, 0.205), at(side * 0.045, -0.02, 0.16), 0.0048 * s); rod(at(side * 0.045, -0.02, 0.16), at(side * 0.014, -0.05, 0.105), 0.0042 * s)
    return
  # A guitar across the body, held by both arms.
  tilt = 0.035 if pose == 0 else -0.02
  for px, r in ((0.022, 0.026), (-0.012, 0.02)):
    item = kit.lathe("guitar", [(r * s, 0), (r * s, 0.012 * s)], honey, 24)
    item.rotation_euler, item.location = (math.radians(90), 0, a), at(px, -0.018, 0.15 - tilt * px * 8)
    parts.append(item)
  rod(at(-0.02, -0.025, 0.152 + tilt * 0.2), at(-0.105, -0.028, 0.17 + tilt), 0.0042 * s, honey)
  rod(at(0.01, 0, 0.205), at(0.055, -0.012, 0.175), 0.005 * s); rod(at(0.055, -0.012, 0.175), at(0.022, -0.034, 0.15), 0.0045 * s)
  rod(at(-0.006, 0, 0.205), at(-0.05, -0.012, 0.165), 0.005 * s); rod(at(-0.05, -0.012, 0.165), at(-0.08, -0.034, 0.166 + tilt * 0.6), 0.0045 * s)


mirrors = []
glass = kit.paint("mirror", (0.82, 0.86, 0.88), 0.04, 1.0)


def mirror(x, y, z, turn, size=1.0):
  """A standing mirror in a frame of carved studs."""
  a = math.radians(turn)
  def at(px, py, pz):
    return (x + size * (px * math.cos(a) - py * math.sin(a)), y + size * (px * math.sin(a) + py * math.cos(a)), z + size * pz)
  parts.append(kit.lathe("stump", [(0.068 * size, 0), (0.06 * size, 0.045 * size)], bark, 20, (x, y, z)))
  rod(at(0, 0, 0.04), at(0, 0, 0.13), 0.011 * size)
  for px, pz, w, h in ((-0.082, 0.26, 0.026, 0.3), (0.082, 0.26, 0.026, 0.3), (0, 0.12, 0.19, 0.026), (0, 0.4, 0.19, 0.026)):
    parts.append(kit.block("frame", at(px, 0, pz), (w * size, 0.018 * size, h * size), carved, None, turn, 0.003))
  studs = [(sx * 0.082, 0.125 + i * 0.03) for sx in (-1, 1) for i in range(10)] + [(-0.055 + i * 0.0275, z0) for z0 in (0.12, 0.4) for i in range(5)]
  for px, pz in studs:
    ball(at(px, -0.009, pz), 0.0105 * size, clay)
  parts.append(kit.block("back", at(0, 0.006, 0.26), (0.15 * size, 0.004, 0.27 * size), wood, None, turn))
  mirrors.append(kit.block("glass", at(0, -0.001, 0.26), (0.142 * size, 0.003, 0.258 * size), glass, None, turn))


def toy_car(x, y, z, turn, size=1.0):
  a = math.radians(turn)
  def at(px, py, pz):
    return (x + size * (px * math.cos(a) - py * math.sin(a)), y + size * (px * math.sin(a) + py * math.cos(a)), z + size * pz)
  for center, box, material in (((0, 0, 0.04), (0.2, 0.085, 0.03), honey), ((0.06, 0, 0.065), (0.07, 0.07, 0.03), honey), ((-0.03, 0, 0.075), (0.075, 0.075, 0.045), carved),
                                ((-0.03, 0, 0.101), (0.09, 0.084, 0.007), honey), ((-0.03, 0, 0.077), (0.05, 0.078, 0.026), bark)):
    parts.append(kit.block("toy", at(*center), tuple(b * size for b in box), material, None, turn, 0.004))
  for px in (-0.062, 0.062):
    for side in (-1, 1):
      rod(at(px, side * 0.043, 0.026), at(px, side * 0.057, 0.026), 0.026 * size, bark, sides=24)
      rod(at(px, side * 0.057, 0.026), at(px, side * 0.0585, 0.026), 0.012 * size, honey, sides=16)


def bag(x, z, width, height, material, strap=0.1, lean=0.0):
  """An embroidered bag hanging from the front rail."""
  y = FRONT + 0.005
  top = z - strap
  shape = kit.block("bag", (x, y, top - height / 2), (width, 0.034, height), cord, bevel=0.012)
  parts.append(shape)
  for face in (-1, 1):
    w, d = -face * (width / 2 - 0.008), y + face * 0.0185
    picture_on(material, [(x - w, d, top - height + 0.008), (x + w, d, top - height + 0.008), (x + w, d, top - 0.008), (x - w, d, top - 0.008)])
  for side in (-1, 1):
    rod((x + side * width * 0.34, y, top - 0.005), (x, y, z), 0.0045, cord, sides=6)


for x, w, h, m, s in ((-0.9, 0.15, 0.2, stitch, 0.1), (-0.71, 0.16, 0.22, check, 0.13), (0.7, 0.16, 0.22, stitch, 0.12), (0.89, 0.14, 0.19, check, 0.09)):
  bag(x, 1.715, w, h, m, s)

# Rugs over the back rail, seen from both sides.
for x, m in ((-0.62, rug), (0.0, stitch), (0.62, rug)):
  parts.append(kit.block("rug_back", (x, BACK - 0.02, 1.67), (0.52, 0.012, 1.2), cord))
  picture_on(m, [(x - 0.25, BACK - 0.028, 1.08), (x + 0.25, BACK - 0.028, 1.08), (x + 0.25, BACK - 0.028, 2.26), (x - 0.25, BACK - 0.028, 2.26)])
  picture_on(m, [(x + 0.25, BACK - 0.012, 1.08), (x - 0.25, BACK - 0.012, 1.08), (x - 0.25, BACK - 0.012, 2.26), (x + 0.25, BACK - 0.012, 2.26)])

for x, y, turn, pose, size in ((-0.33, 0.26, 14, 0, 1.6), (-0.06, 0.2, -10, 2, 1.55), (0.2, 0.26, -6, 1, 1.65), (0.46, 0.2, -22, 0, 1.5), (-0.2, -0.24, 16, 1, 1.5), (0.1, -0.2, -4, 0, 1.6)):
  figure(x, y, HIGH if y > 0 else LOW, turn, pose, size)
mirror(-0.6, 0.27, HIGH, 12, 1.25)
mirror(0.44, -0.18, LOW, -14, 1.15)
toy_car(0.76, 0.22, HIGH, -24, 1.5)
toy_car(0.76, -0.34, LOW, 20, 1.4)
vase = [(0.05, 0), (0.075, 0.06), (0.088, 0.14), (0.07, 0.23), (0.042, 0.29), (0.05, 0.33), (0.045, 0.33)]
parts.append(kit.lathe("vase", vase, clay, 40, (-0.84, 0.28, HIGH)))
for ring, (radius, height) in enumerate(((0.082, 0.09), (0.088, 0.14), (0.0805, 0.19), (0.062, 0.25))):
  for i in range(16):
    angle = math.tau * (i + ring * 0.5) / 16
    ball((-0.84 + radius * math.cos(angle), 0.28 + radius * math.sin(angle), HIGH + height), 0.0085, carved)
for i in range(7):
  angle = i * 0.9
  ball((0.16 + 0.03 * math.cos(angle), -0.44 + 0.03 * math.sin(angle), LOW + 0.012), 0.012, (clay, carved, bark)[i % 3])


# MARK: - Pots

pot = kit.lighten(pot_file, "pot", 9_000, texture=2048, detail=1024, rough=0.3, ao=0.3)
pots = [pot, pot.copy(), pot.copy()]
for item in pots[1:]:
  item.data = pot.data.copy()
  bpy.context.scene.collection.objects.link(item)
for item, (x, y, z, width, turn) in zip(pots, ((-0.76, -0.38, LOW, 0.29, 0), (-0.46, -0.42, LOW, 0.23, 70), (-0.54, -0.15, LOW, 0.18, 140))):
  low, high = kit.bounds([item])
  scale = width / (high.x - low.x)
  item.scale = (scale,) * 3
  item.rotation_euler.z = math.radians(turn)
  item.location = (x, y, z - low.z * scale)

stall = kit.flatten(parts, "stall", texture=4096, ao=0.6, reach=0.3, rough=0.8)
kit.export([stall, kit.join(mirrors, "mirror"), kit.join(pots, "pots")], "souk-jara-stall")
