"""A table at Hashem Restaurant: falafel and hummus (raw Meshy GLBs) with bread, tea, tomato and onion
built here.

  blender -b -P tools/ar-models/hashem_table.py -- falafel.glb hummus.glb out-dir
"""
import math
import os
import random
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit

falafel_file, hummus_file, out = sys.argv[sys.argv.index("--") + 1:][:3]
kit.start(out)
random.seed(4)


def place(item, width, x, y, z, turn=0):
  """Scales `item` to `width` metres and sets its underside at `z`."""
  item.scale *= width / max(item.dimensions.x, item.dimensions.y)
  item.rotation_euler.z = math.radians(turn)
  kit.select([item])
  bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
  low, high = kit.bounds([item])
  item.location = (x - (low.x + high.x) / 2, y - (low.y + high.y) / 2, z - low.z)


# MARK: - Meshy dishes

falafel = kit.lighten(falafel_file, "falafel", 34_000, texture=2048, detail=2048, rough=0.75, ao=0.35,
                      adjust=lambda rgb: rgb * np.array([1.42, 1.3, 1.12], np.float32))
place(falafel, 0.27, -0.13, 0.045, 0, 8)
hummus = kit.lighten(hummus_file, "hummus", 26_000, texture=2048, detail=2048, rough=0.5, ao=0.3)
hummus.rotation_euler.x = math.radians(-90)
kit.select([hummus])
bpy.ops.object.transform_apply(rotation=True)
place(hummus, 0.215, 0.115, -0.065, 0, 20)


# MARK: - Colours

def noise(low, high, scale, start=0.35, stop=0.65, detail=5):
  def build(nodes, links):
    where, spots, ramp = nodes.new("ShaderNodeTexCoord"), nodes.new("ShaderNodeTexNoise"), nodes.new("ShaderNodeValToRGB")
    spots.inputs["Scale"].default_value, spots.inputs["Detail"].default_value = scale, detail
    links.new(where.outputs["Object"], spots.inputs["Vector"])
    links.new(spots.outputs[0], ramp.inputs[0])
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = start, stop
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (*low, 1), (*high, 1)
    return ramp.outputs[0]
  return build


marble = kit.paint("marble", (1, 1, 1), node=noise((0.5, 0.49, 0.47), (0.8, 0.79, 0.76), 9, 0.3, 0.5, 9))
steel = kit.paint("steel", (0.42, 0.42, 0.43))
bread = kit.paint("bread", (1, 1, 1), node=noise((0.72, 0.5, 0.27), (0.36, 0.17, 0.06), 42, 0.52, 0.76, 3))
china = kit.paint("china", (0.84, 0.83, 0.8))
tomato, seed = kit.paint("tomato", (0.62, 0.05, 0.02)), kit.paint("seed", (0.78, 0.25, 0.08))
onion, ring = kit.paint("onion", (0.86, 0.82, 0.8)), kit.paint("ring", (0.5, 0.16, 0.3))
mint = kit.paint("mint", (1, 1, 1), node=noise((0.03, 0.14, 0.02), (0.1, 0.3, 0.05), 60))


# MARK: - Table, bread and vegetables

top = 0.0
parts = [kit.block("top", (0, 0, top - 0.011), (0.58, 0.4, 0.022), marble, bevel=0.004),
         kit.block("edge", (0, 0, top - 0.017), (0.588, 0.408, 0.02), steel, bevel=0.003)]


def flatbread(x, y, z, radius, lean=0.0, turn=0.0):
  steps, rings = 56, 14
  rise = lambda r, a: 0.0035 * math.sin(3 * a + r * 60) * r / radius + 0.004 * math.sin(r / radius * 5 + a * 2) + 0.007 * (1 - (r / radius) ** 4)
  points, faces = [], []
  for side in (1, -1):
    for i in range(rings + 1):
      for j in range(steps):
        a = math.tau * j / steps
        r = radius * i / rings * (1 + 0.025 * math.sin(3 * a + turn) + 0.015 * math.sin(7 * a))
        points.append((r * math.cos(a), r * math.sin(a), rise(r, a) + (0 if side > 0 else -0.004)))
  row = (rings + 1) * steps
  for base in (0, row):
    faces += [(base + i * steps + j, base + i * steps + (j + 1) % steps, base + (i + 1) * steps + (j + 1) % steps, base + (i + 1) * steps + j)
              for i in range(rings) for j in range(steps)]
  faces += [(rings * steps + j, rings * steps + (j + 1) % steps, row + rings * steps + (j + 1) % steps, row + rings * steps + j) for j in range(steps)]
  item = kit.solid("bread", points, faces, bread)
  kit.select([item])
  bpy.ops.object.shade_smooth()
  item.rotation_euler = (math.radians(lean), 0, turn)
  item.location = (x, y, z)
  return item


parts += [flatbread(-0.17, -0.115, 0.006, 0.082, 0, 0.4), flatbread(-0.155, -0.11, 0.019, 0.08, 1.5, 2.1), flatbread(-0.175, -0.105, 0.033, 0.078, -2, 4.0)]

plate = (0.16, 0.125)
parts.append(kit.lathe("dish", [(0.03, 0), (0.04, 0.002), (0.066, 0.011), (0.069, 0.012), (0.067, 0.014), (0.04, 0.006), (0.0005, 0.005)], china, center=(*plate, top)))
for i in range(5):
  angle = i * 0.62 + 2.2
  x, y = plate[0] + 0.036 * math.cos(angle), plate[1] + 0.036 * math.sin(angle)
  z = top + 0.009 + i * 0.0022
  parts.append(kit.lathe("tomato", [(0.019, 0), (0.0205, 0.0025), (0.019, 0.005)], tomato, 28, (x, y, z)))
  for k in range(5):
    a = k * math.tau / 5
    parts.append(kit.lathe("seed", [(0.0045, 0), (0.0045, 0.0006)], seed, 10, (x + 0.0105 * math.cos(a), y + 0.0105 * math.sin(a), z + 0.005)))
for i in range(4):
  angle = i * 0.75 - 0.9
  x, y = plate[0] + 0.034 * math.cos(angle), plate[1] + 0.034 * math.sin(angle)
  for r in (0.018, 0.013, 0.008):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=0.0019, major_segments=30, minor_segments=8, location=(x, y, top + 0.012 + i * 0.003))
    item = bpy.context.object
    item.data.materials.append(ring if r > 0.015 else onion)
    kit.select([item])
    bpy.ops.object.shade_smooth()
    parts.append(item)


# MARK: - Tea

def leaf(x, y, z, size, turn, lean):
  points = [(0, 0, 0), (0.35, 0.26, 0.05), (0.7, 0.24, 0.05), (1, 0, -0.05), (0.7, -0.24, 0.05), (0.35, -0.26, 0.05), (0.5, 0, -0.03)]
  item = kit.solid("leaf", [tuple(c * size for c in p) for p in points], [(0, 6, 1), (1, 6, 2), (2, 6, 3), (3, 6, 4), (4, 6, 5), (5, 6, 0)], mint)
  item.modifiers.new("Thick", "SOLIDIFY").thickness = size * 0.05
  item.rotation_euler, item.location = (0, math.radians(lean), math.radians(turn)), (x, y, z)
  return item


glasses, teas = [], []
clear = kit.paint("glass", (0.3, 0.2, 0.12), 0.05)
amber = kit.paint("tea", (0.42, 0.095, 0.01), 0.08)
for x, y in ((0.02, 0.145), (-0.03, -0.14)):
  parts.append(kit.lathe("saucer", [(0.02, 0), (0.036, 0.006), (0.038, 0.007), (0.03, 0.005), (0.0005, 0.003)], china, 48, (x, y, top)))
  teas.append(kit.lathe("tea", [(0.0215, 0.006), (0.0205, 0.02), (0.0205, 0.035), (0.0235, 0.058)], amber, 48, (x, y, top)))
  glasses.append(kit.lathe("glass", [(0.0235, 0.0035), (0.0222, 0.02), (0.0222, 0.035), (0.0262, 0.072), (0.0252, 0.072), (0.0243, 0.062)], clear, 48, (x, y, top), cap=False))
  for k in range(6):
    parts.append(leaf(x, y, top + 0.058, 0.021, k * 61 + x * 900, -12 - 17 * (k % 3)))

table = kit.flatten(parts, "table", texture=2048, ao=0.6, reach=0.06, rough=0.55)
tea, glass = kit.join(teas, "tea"), kit.join(glasses, "glass")
kit.export([table, falafel, hummus, tea, glass], "hashem-table", clear={"glass": 0.16})
