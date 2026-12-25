"""Opens Qasr Kharana's central courtyard, which the generated model lacks (it has a flat roof).

The court is about 12.8 m square in a 35 m building: two storeys, each with doors under arched windows
(after the photo art/place-images/qasr-kharana/qasr-kharana-courtyard.jpg).

  blender -b -P tools/ar-models/kharana_courtyard.py -- model.glb out-dir
Writes out-dir/open.glb (the building with the roof opened) and out-dir/courtyard.glb.
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

source, out = sys.argv[sys.argv.index("--") + 1:][:2]
os.makedirs(out, exist_ok=True)
random.seed(7)

CENTRE = Vector((-0.01, 0.09))
METRE = 1.42 / 35
HALF = 12.8 * METRE / 2
ROOF, FLOOR = 0.306, -0.25
STOREY = (ROOF - FLOOR) / 2
WALL = 0.05

# MARK: - Open the roof

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
building = next(o for o in bpy.data.objects if o.type == "MESH")
bpy.context.view_layer.objects.active = building
building.select_set(True)
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
mesh = bmesh.new()
mesh.from_mesh(building.data)


def is_over_court(face, margin):
  middle = face.calc_center_median()
  return (abs(middle.x - CENTRE.x) < HALF + margin and abs(middle.y - CENTRE.y) < HALF + margin
          and middle.z > ROOF - 0.12)


for axis in (Vector((1, 0, 0)), Vector((0, 1, 0))):
  for side in (-1, 1):
    faces = [f for f in mesh.faces if is_over_court(f, 0.05)]
    geometry = faces + list({e for f in faces for e in f.edges}) + list({v for f in faces for v in f.verts})
    point = Vector((CENTRE.x, CENTRE.y, 0)) + axis * side * HALF
    bmesh.ops.bisect_plane(mesh, geom=geometry, plane_co=point, plane_no=axis, dist=1e-7)
roof = [f for f in mesh.faces if is_over_court(f, 0)]
bmesh.ops.delete(mesh, geom=roof, context="FACES")
mesh.to_mesh(building.data)
mesh.free()
bpy.ops.export_scene.gltf(filepath=os.path.join(out, "open.glb"), use_selection=True, export_image_format="AUTO")
bpy.data.objects.remove(building)

# MARK: - Shapes

scene = bpy.context.scene


def add(name, vertices, faces):
  data = bpy.data.meshes.new(name)
  data.from_pydata(vertices, [], faces)
  item = bpy.data.objects.new(name, data)
  scene.collection.objects.link(item)
  return item


def box(name, low, high):
  x0, y0, z0 = low
  x1, y1, z1 = high
  return add(name, [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                    (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
             [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])


def opening(side, along, bottom, width, height, is_arched):
  """A cutter through one court wall. `side` is the wall, 0 to 3; `along` runs from its middle."""
  outline = [(-width / 2, 0), (width / 2, 0)]
  if is_arched:
    straight = height - width / 2
    outline += [(math.cos(a) * width / 2, straight + math.sin(a) * width / 2)
                for a in np.linspace(0, math.pi, 13)]
  else:
    outline += [(width / 2, height), (-width / 2, height)]
  turn = side * math.pi / 2
  points = []
  for depth in (HALF - 0.02, HALF + WALL * 0.8):
    for u, v in outline:
      x, y = along + u, depth
      points.append((CENTRE.x + x * math.cos(turn) - y * math.sin(turn),
                     CENTRE.y + x * math.sin(turn) + y * math.cos(turn), bottom + v))
  count = len(outline)
  faces = [tuple(range(count)), tuple(reversed(range(count, 2 * count)))]
  faces += [((i + 1) % count, i, i + count, (i + 1) % count + count) for i in range(count)]
  cutter = add("cutter", points, faces)
  tidy = bmesh.new()
  tidy.from_mesh(cutter.data)
  bmesh.ops.recalc_face_normals(tidy, faces=tidy.faces)
  tidy.to_mesh(cutter.data)
  tidy.free()
  return cutter


def cut(item, cutters):
  collection = bpy.data.collections.new("cutters")
  for cutter in cutters:
    scene.collection.objects.unlink(cutter)
    collection.objects.link(cutter)
  modifier = item.modifiers.new("Cut", "BOOLEAN")
  modifier.operation = "DIFFERENCE"
  modifier.operand_type = "COLLECTION"
  modifier.collection = collection
  modifier.solver = "EXACT"
  bpy.context.view_layer.objects.active = item
  scene.collection.children.link(collection)
  bpy.ops.object.modifier_apply(modifier="Cut")
  for cutter in cutters:
    bpy.data.objects.remove(cutter)


outer = HALF + WALL
court = box("court", (CENTRE.x - outer, CENTRE.y - outer, FLOOR - 0.02), (CENTRE.x + outer, CENTRE.y + outer, ROOF + 0.004))
cutters = [box("shaft", (CENTRE.x - HALF, CENTRE.y - HALF, FLOOR), (CENTRE.x + HALF, CENTRE.y + HALF, ROOF + 0.1))]
for side in range(4):
  for level in (0, 1):
    ground = FLOOR + level * STOREY + (0.001 if level == 0 else 0.02)
    for along in (-0.165, 0, 0.165):
      # The passage from the gate comes in on the south side (side 2).
      is_gate = side == 2 and level == 0 and along == 0
      width = 0.085 if is_gate else 0.046
      door = 0.15 if is_gate else 0.108
      along += random.uniform(-0.012, 0.012)
      if is_gate:
        cutters.append(opening(side, 0, ground, width, door + 0.03, True))
      else:
        cutters.append(opening(side, along, ground, width, door, False))
        cutters.append(opening(side, along, ground + door + 0.014, width, 0.052, True))
cut(court, cutters)

parts = [court]
for side in range(4):
  turn = side * math.pi / 2

  def place(u0, u1, d0, d1, z0, z1):
    corners = [(u, d) for u in (u0, u1) for d in (d0, d1)]
    xs = [CENTRE.x + u * math.cos(turn) - d * math.sin(turn) for u, d in corners]
    ys = [CENTRE.y + u * math.sin(turn) + d * math.cos(turn) for u, d in corners]
    return box("part", (min(xs), min(ys), z0), (max(xs), max(ys), z1))

  # The ledge that held the gallery between the storeys.
  middle = FLOOR + STOREY
  parts.append(place(-HALF, HALF, HALF - 0.008, HALF + 0.005, middle - 0.004, middle + 0.006))
  # The worn parapet around the court.
  u = -HALF - 0.028
  while u < HALF + 0.028:
    length = random.uniform(0.018, 0.04)
    height = random.uniform(0.012, 0.026) if random.random() < 0.85 else 0.007
    parts.append(place(u, min(u + length, HALF + 0.028), HALF - 0.001, HALF + 0.028, ROOF - 0.01, ROOF + height))
    u += length

bpy.ops.object.select_all(action="DESELECT")
for part in parts:
  part.select_set(True)
bpy.context.view_layer.objects.active = court
bpy.ops.object.join()

# Nothing sees the outside of the block: it is inside the building.
tidy = bmesh.new()
tidy.from_mesh(court.data)
hidden = [f for f in tidy.faces if f.calc_center_median().z < ROOF - 0.012
          and max(abs(f.calc_center_median().x - CENTRE.x), abs(f.calc_center_median().y - CENTRE.y)) > outer - 0.002]
hidden += [f for f in tidy.faces if f.calc_center_median().z < FLOOR - 0.01 and f not in hidden]
bmesh.ops.delete(tidy, geom=hidden, context="FACES")
bevel = [e for e in tidy.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.9]
bmesh.ops.bevel(tidy, geom=bevel, offset=0.0016, segments=1, affect="EDGES")
bmesh.ops.triangulate(tidy, faces=tidy.faces)
tidy.to_mesh(court.data)
tidy.free()

bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.003)
bpy.ops.object.mode_set(mode="OBJECT")

# MARK: - Stone and plaster

material = bpy.data.materials.new("court")
material.use_nodes = True
tree = material.node_tree
shader = tree.nodes["Principled BSDF"]
court.data.materials.clear()
court.data.materials.append(material)


def node(kind, **values):
  item = tree.nodes.new(kind)
  for key, value in values.items():
    if key in item.inputs:
      item.inputs[key].default_value = value
    else:
      setattr(item, key, value)
  return item


def ramp(factor, *stops):
  item = tree.nodes.new("ShaderNodeValToRGB")
  elements = item.color_ramp.elements
  while len(elements) < len(stops):
    elements.new(0.5)
  for element, (position, colour) in zip(elements, stops):
    element.position, element.color = position, (*colour, 1)
  tree.links.new(factor, item.inputs["Fac"])
  return item.outputs["Color"]


place_node = node("ShaderNodeTexCoord").outputs["Object"]
stretch = node("ShaderNodeMapping")
stretch.inputs["Scale"].default_value = (1, 1, 1.7)
tree.links.new(place_node, stretch.inputs["Vector"])
warp = node("ShaderNodeTexNoise", Scale=30.0)
tree.links.new(place_node, warp.inputs["Vector"])
bent = node("ShaderNodeVectorMath", operation="MULTIPLY_ADD")
tree.links.new(warp.outputs["Color"], bent.inputs[0])
bent.inputs[1].default_value = (0.012, 0.012, 0.012)
tree.links.new(stretch.outputs["Vector"], bent.inputs[2])
edges = node("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE", Scale=42.0)
cells = node("ShaderNodeTexVoronoi", Scale=42.0)
for texture in (edges, cells):
  tree.links.new(bent.outputs["Vector"], texture.inputs["Vector"])
tone = node("ShaderNodeSeparateColor")
tree.links.new(cells.outputs["Color"], tone.inputs["Color"])
stones = ramp(tone.outputs["Red"], (0, (0.36, 0.22, 0.10)), (0.5, (0.50, 0.33, 0.16)), (1, (0.64, 0.47, 0.27)))
gaps = ramp(edges.outputs["Distance"], (0.02, (0, 0, 0)), (0.09, (1, 1, 1)))
fine = node("ShaderNodeTexNoise", Scale=140.0, Detail=6.0)
broad = node("ShaderNodeTexNoise", Scale=13.0, Detail=5.0, Roughness=0.62)
for texture in (fine, broad):
  tree.links.new(place_node, texture.inputs["Vector"])
plaster = ramp(fine.outputs["Fac"], (0.3, (0.43, 0.27, 0.125)), (0.7, (0.55, 0.36, 0.185)))
covered = ramp(broad.outputs["Fac"], (0.47, (0, 0, 0)), (0.51, (1, 1, 1)))


def mix(factor, first, second):
  item = tree.nodes.new("ShaderNodeMix")
  item.data_type = "RGBA"
  tree.links.new(factor, item.inputs["Factor"])
  for value, slot in ((first, 6), (second, 7)):
    if isinstance(value, tuple):
      item.inputs[slot].default_value = value
    else:
      tree.links.new(value, item.inputs[slot])
  return item.outputs[2]


wall = mix(gaps, (0.20, 0.115, 0.05, 1), stones)
surface = mix(covered, wall, plaster)
depth = mix(covered, gaps, (0.92, 0.92, 0.92, 1))
rough = mix(fine.outputs["Fac"], (0, 0, 0, 1), (1, 1, 1, 1))
tree.links.new(surface, shader.inputs["Base Color"])
grain = node("ShaderNodeBump", Strength=0.35, Distance=0.002)
tree.links.new(rough, grain.inputs["Height"])
bump = node("ShaderNodeBump", Strength=0.9, Distance=0.004)
tree.links.new(depth, bump.inputs["Height"])
tree.links.new(grain.outputs["Normal"], bump.inputs["Normal"])
tree.links.new(bump.outputs["Normal"], shader.inputs["Normal"])

# MARK: - Bake and export

SIDE = 2048
scene.render.engine = "CYCLES"
world = bpy.data.worlds.new("World")
scene.world = world
world.light_settings.distance = 0.3
target = tree.nodes.new("ShaderNodeTexImage")
bpy.ops.object.select_all(action="DESELECT")
court.select_set(True)
bpy.context.view_layer.objects.active = court


def bake(kind, is_data, samples, **options):
  picture = bpy.data.images.new(f"court_{kind.lower()}", SIDE, SIDE, is_data=is_data)
  target.image = picture
  tree.nodes.active = target
  scene.cycles.samples = samples
  bpy.ops.object.bake(type=kind, margin=12, **options)
  return picture


def pixels(picture):
  values = np.empty(SIDE * SIDE * 4, np.float32)
  picture.pixels.foreach_get(values)
  return values.reshape(-1, 4)


colour = bake("DIFFUSE", False, 8, pass_filter={"COLOR"})
normal = bake("NORMAL", True, 16)
shade = bake("AO", True, 64)
values, dark = pixels(colour), pixels(shade)[:, :1]
values[:, :3] *= (0.35 + 0.65 * dark) ** np.array([0.7, 1, 1.15], np.float32)
colour.pixels.foreach_set(values.ravel())
colour.update()

final = bpy.data.materials.new("courtyard")
final.use_nodes = True
tree = final.node_tree
shader = tree.nodes["Principled BSDF"]
shader.inputs["Roughness"].default_value = 0.88
for picture, name in ((colour, "courtyard_color"), (normal, "courtyard_normal")):
  picture.name = name
  picture.filepath_raw = os.path.join(out, f"{name}.jpg")
  picture.file_format = "JPEG"
  picture.save()
colour_node = node("ShaderNodeTexImage", image=colour)
normal_node = node("ShaderNodeTexImage", image=normal)
tree.links.new(colour_node.outputs["Color"], shader.inputs["Base Color"])
normal_map = node("ShaderNodeNormalMap")
tree.links.new(normal_node.outputs["Color"], normal_map.inputs["Color"])
tree.links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
court.data.materials.clear()
court.data.materials.append(final)
court.name = court.data.name = "courtyard"
bpy.ops.export_scene.gltf(filepath=os.path.join(out, "courtyard.glb"), use_selection=True)
print(f"DONE courtyard triangles={len(court.data.polygons)}")
