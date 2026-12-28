"""Shared steps of the Blender scripts that build AR models: load a dense scan or Meshy GLB as a light
mesh, bake a hand-built group into one texture, and export a phone-ready USDZ.

Import it from a script run with `blender -b -P tools/ar-models/<script>.py -- …`.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Vector
from pxr import Usd, UsdShade, UsdUtils

OUT = {"dir": "."}


# MARK: - Scene

def start(out):
  """Opens an empty scene that bakes on the GPU and writes its files to `out`."""
  os.makedirs(out, exist_ok=True)
  OUT["dir"] = out
  bpy.ops.wm.read_factory_settings(use_empty=True)
  scene = bpy.context.scene
  scene.render.engine = "CYCLES"
  preferences = bpy.context.preferences.addons["cycles"].preferences
  preferences.compute_device_type = "METAL"
  preferences.get_devices()
  for device in preferences.devices:
    device.use = device.type == "METAL"
  scene.cycles.device = "GPU"
  scene.world = bpy.data.worlds.new("World")


def select(objects):
  bpy.ops.object.select_all(action="DESELECT")
  for item in objects:
    item.select_set(True)
  bpy.context.view_layer.objects.active = objects[0]


def join(objects, name):
  select(objects)
  for item in objects:
    bpy.context.view_layer.objects.active = item
    for modifier in list(item.modifiers):
      bpy.ops.object.modifier_apply(modifier=modifier.name)
  bpy.context.view_layer.objects.active = objects[0]
  if len(objects) > 1:
    bpy.ops.object.join()
  item = bpy.context.view_layer.objects.active
  item.name = item.data.name = name
  bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
  bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
  return item


def bounds(objects):
  bpy.context.view_layer.update()
  points = [item.matrix_world @ Vector(corner) for item in objects for corner in item.bound_box]
  return (Vector([min(p[i] for p in points) for i in range(3)]), Vector([max(p[i] for p in points) for i in range(3)]))


# MARK: - Pictures

def picture(name, width, height=None, data=False):
  item = bpy.data.images.new(name, width, height or width, alpha=False, is_data=data)
  item.generated_color = (0.5, 0.5, 1, 1) if name.endswith("normal") else (1, 1, 1, 1)
  return item


def pixels(item):
  values = np.empty(item.size[0] * item.size[1] * 4, np.float32)
  item.pixels.foreach_get(values)
  return values.reshape(item.size[1], item.size[0], 4)


def put(item, values):
  item.pixels.foreach_set(values.astype(np.float32).ravel())
  item.update()


def save(item, quality=90):
  path = os.path.join(OUT["dir"], f"{item.name}.jpg")
  bpy.context.scene.render.image_settings.file_format = "JPEG"
  item.filepath_raw = path
  item.file_format = "JPEG"
  item.save(filepath=path, quality=quality)
  item.source = "FILE"
  item.reload()


# MARK: - Materials

def paint(name, color, rough=0.8, metal=0.0, image=None, node=None):
  """A material from a flat linear colour, a picture, or a function that builds colour nodes."""
  material = bpy.data.materials.new(name)
  material.use_nodes = True
  nodes, links = material.node_tree.nodes, material.node_tree.links
  shader = nodes["Principled BSDF"]
  shader.inputs["Base Color"].default_value = (*color, 1)
  shader.inputs["Roughness"].default_value = rough
  shader.inputs["Metallic"].default_value = metal
  if image:
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    links.new(texture.outputs["Color"], shader.inputs["Base Color"])
  if node:
    links.new(node(nodes, links), shader.inputs["Base Color"])
  return material


def textured(name, color, normal=None, rough=0.8, metal=0.0):
  """The shipped material: pictures for whatever was baked, numbers for the rest."""
  material = paint(name, (1, 1, 1), 0.8, 0, image=color)
  nodes, links = material.node_tree.nodes, material.node_tree.links
  shader = nodes["Principled BSDF"]
  for value, socket in ((rough, "Roughness"), (metal, "Metallic")):
    if isinstance(value, (int, float)):
      shader.inputs[socket].default_value = value
    else:
      value.colorspace_settings.name = "Non-Color"
      texture = nodes.new("ShaderNodeTexImage")
      texture.image = value
      links.new(texture.outputs["Color"], shader.inputs[socket])
  if normal:
    normal.colorspace_settings.name = "Non-Color"
    texture, bump = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeNormalMap")
    texture.image = normal
    links.new(texture.outputs["Color"], bump.inputs["Color"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
  return material


# MARK: - Baking

def bake(kind, target, image, samples, source=None, size=1.0, reach=0.02):
  """Bakes `source` (or the object itself) into `image`, through `target`'s UV map."""
  for material in target.data.materials:
    nodes = material.node_tree.nodes
    node = nodes.get("Bake") or nodes.new("ShaderNodeTexImage")
    node.name = "Bake"
    node.image = image
    nodes.active = node
  bpy.context.scene.cycles.samples = samples
  select([target])
  options = {}
  if source:
    source.select_set(True)
    options = dict(use_selected_to_active=True, cage_extrusion=size * reach * 0.3, max_ray_distance=size * reach)
  bpy.ops.object.bake(type=kind, margin=12, use_clear=False, **options)


def bake_input(socket, target, image, source=None, size=1.0, reach=0.02):
  """Bakes one Principled input ("Base Color", "Roughness", "Metallic") exactly, without any light."""
  undo = []
  for material in (source or target).data.materials:
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    output = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
    glow = nodes.new("ShaderNodeEmission")
    value = shader.inputs[socket]
    if value.is_linked:
      links.new(value.links[0].from_socket, glow.inputs["Color"])
    else:
      flat = value.default_value
      glow.inputs["Color"].default_value = tuple(flat) if hasattr(flat, "__len__") else (flat, flat, flat, 1)
    links.new(glow.outputs[0], output.inputs["Surface"])
    undo.append((nodes, links, shader, output, glow))
  bake("EMIT", target, image, 2, source, size, reach)
  for nodes, links, shader, output, glow in undo:
    nodes.remove(glow)
    links.new(shader.outputs[0], output.inputs["Surface"])


def occlude(color, shade, amount):
  """Darkens the crevices of `color`; bounced light keeps them warm, not grey."""
  values, dark = pixels(color), pixels(shade)[..., 0]
  scale = color.size[0] // shade.size[0]
  if scale > 1:
    dark = dark.repeat(scale, 0).repeat(scale, 1)
  values[..., :3] *= (1 - amount + amount * dark)[..., None] ** np.array([0.75, 1, 1.12], np.float32)
  put(color, np.clip(values, 0, 1))


# MARK: - Dense models

def lighten(path, name, triangles, texture=2048, detail=2048, metal=False, ao=0.35, rough=None, tint=None, adjust=None):
  """A dense GLB as a light mesh with its colour, relief and (for metal) shine baked into pictures.

  `tint(material)` may rewire the dense material first; `adjust(rgb)` may correct the baked colour."""
  before = set(bpy.data.objects)
  bpy.ops.import_scene.gltf(filepath=path)
  loaded = [o for o in bpy.data.objects if o not in before]
  high = join([o for o in loaded if o.type == "MESH"], f"{name}_high")
  for item in loaded:
    if item.name in bpy.data.objects and item is not high and item.type == "EMPTY":
      bpy.data.objects.remove(item)
  if tint:
    for material in high.data.materials:
      tint(material)
  size = max(high.dimensions)
  low = high.copy()
  low.data = high.data.copy()
  low.name = low.data.name = name
  bpy.context.scene.collection.objects.link(low)
  select([low])
  # glTF splits vertices along the texture seams; welding them (the UVs stay per corner) avoids cracks.
  bpy.ops.object.mode_set(mode="EDIT")
  bpy.ops.mesh.select_all(action="SELECT")
  bpy.ops.mesh.remove_doubles(threshold=size * 1e-6)
  bpy.ops.object.mode_set(mode="OBJECT")
  modifier = low.modifiers.new("Reduce", "DECIMATE")
  modifier.ratio = min(1, triangles / len(low.data.polygons))
  modifier.use_collapse_triangulate = True
  bpy.ops.object.modifier_apply(modifier=modifier.name)
  if low.data.has_custom_normals:
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
  bpy.ops.object.shade_smooth()
  low.data.materials.clear()
  low.data.materials.append(paint(f"{name}_target", (1, 1, 1)))
  low.rotation_mode = "XYZ"

  hidden = [o for o in bpy.data.objects if o not in (high, low) and not o.hide_render]
  for item in hidden:
    item.hide_render = True
  color, normal = picture(f"{name}_color", texture), picture(f"{name}_normal", detail, data=True)
  bake_input("Base Color", low, color, high, size)
  bake("NORMAL", low, normal, 6, high, size)
  shade = picture(f"{name}_ao", min(texture, 1024), data=True)
  bpy.context.scene.world.light_settings.distance = size * 0.2
  bake("AO", low, shade, 48, high, size)
  if adjust:
    values = pixels(color)
    values[..., :3] = np.clip(adjust(values[..., :3]), 0, 1)
    put(color, values)
  occlude(color, shade, ao)
  shine = {}
  if rough is None:
    shine["rough"] = picture(f"{name}_rough", texture // 2, data=True)
    bake_input("Roughness", low, shine["rough"], high, size)
  if metal:
    shine["metal"] = picture(f"{name}_metal", texture // 2, data=True)
    bake_input("Metallic", low, shine["metal"], high, size)
  for item in (color, normal, *shine.values()):
    save(item, 92 if item is not color else 90)
  low.data.materials.clear()
  low.data.materials.append(textured(name, color, normal, shine.get("rough", rough or 0.8), shine.get("metal", 0.0)))
  mesh = high.data
  bpy.data.objects.remove(high)
  bpy.data.meshes.remove(mesh)
  for item in hidden:
    item.hide_render = False
  return low


# MARK: - Hand-built parts

def flatten(objects, name, texture=4096, ao=0.6, reach=None, rough=0.8, metal=0.0, angle=66):
  """Joins hand-built parts and bakes their paint and contact shadows into one picture. Whatever else is
  in the scene casts its shadow too, so bake after placing everything."""
  for part in objects:
    # Joining matches UV maps by name, so every part's own map must be called the same.
    (part.data.uv_layers.active or part.data.uv_layers.new()).name = "Tile"
  item = join(objects, name)
  item.data.uv_layers.new(name="Atlas")
  item.data.uv_layers["Atlas"].active = True
  select([item])
  bpy.ops.object.mode_set(mode="EDIT")
  bpy.ops.mesh.select_all(action="SELECT")
  bpy.ops.uv.smart_project(angle_limit=math.radians(angle), island_margin=0.0012, area_weight=0.0)
  bpy.ops.object.mode_set(mode="OBJECT")
  color, shade = picture(f"{name}_color", texture), picture(f"{name}_ao", texture // 2, data=True)
  # The painted pictures are read through the first UV map while the bake writes through the atlas.
  item.data.uv_layers[0].active_render = True
  bake_input("Base Color", item, color)
  bpy.context.scene.world.light_settings.distance = reach or max(item.dimensions) * 0.1
  bake("AO", item, shade, 96)
  occlude(color, shade, ao)
  save(color, 91)
  for layer in [layer.name for layer in item.data.uv_layers if layer.name != "Atlas"]:
    item.data.uv_layers.remove(item.data.uv_layers[layer])
  item.data.uv_layers["Atlas"].active_render = True
  item.data.materials.clear()
  item.data.materials.append(textured(name, color, None, rough, metal))
  for polygon in item.data.polygons:
    polygon.material_index = 0
  return item


def box_uv(item, scale=1.0):
  """Lays a tiling picture on every face at the same real size (`scale` metres per repeat)."""
  mesh = item.data
  layer = mesh.uv_layers.active or mesh.uv_layers.new(name="Tile")
  layer.name = "Tile"
  world = item.matrix_world
  turn = world.to_3x3()
  for polygon in mesh.polygons:
    normal = (turn @ polygon.normal).normalized()
    if abs(normal.z) > 0.8:
      across, up = Vector((1, 0, 0)), Vector((0, 1, 0))
    else:
      across = Vector((-normal.y, normal.x, 0)).normalized()
      up = normal.cross(across)
    for index in polygon.loop_indices:
      point = world @ mesh.vertices[mesh.loops[index].vertex_index].co
      layer.data[index].uv = (point.dot(across) / scale, point.dot(up) / scale)


def solid(name, vertices, faces, material, tile=None):
  mesh = bpy.data.meshes.new(name)
  mesh.from_pydata([tuple(v) for v in vertices], [], faces)
  item = bpy.data.objects.new(name, mesh)
  bpy.context.scene.collection.objects.link(item)
  select([item])
  bpy.ops.object.mode_set(mode="EDIT")
  bpy.ops.mesh.select_all(action="SELECT")
  bpy.ops.mesh.normals_make_consistent(inside=False)
  bpy.ops.object.mode_set(mode="OBJECT")
  mesh.materials.append(material)
  mesh.uv_layers.new(name="Tile")
  if tile:
    box_uv(item, tile)
  return item


def block(name, center, size, material, tile=None, turn=0.0, bevel=0.0):
  """A box; `turn` rotates it around the vertical axis, in degrees."""
  x, y, z = (s / 2 for s in size)
  angle = math.radians(turn)
  corners = [(a * x, b * y, c * z) for c in (-1, 1) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
  spin = [(center[0] + a * math.cos(angle) - b * math.sin(angle), center[1] + a * math.sin(angle) + b * math.cos(angle),
           center[2] + c) for a, b, c in corners]
  item = solid(name, spin, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], material, tile)
  if bevel:
    modifier = item.modifiers.new("Bevel", "BEVEL")
    modifier.width, modifier.segments = bevel, 2
  return item


def lathe(name, profile, material, steps=64, center=(0, 0, 0), turn=0.0, tile=None, smooth=True, cap=True):
  """Turns `profile` ((radius, height) from the bottom up) around the vertical axis. UV: u around, v up."""
  vertices = [(center[0] + r * math.cos(math.radians(turn) + math.tau * i / steps),
               center[1] + r * math.sin(math.radians(turn) + math.tau * i / steps), center[2] + z)
              for r, z in profile for i in range(steps)]
  faces, rows = [], len(profile)
  for row in range(rows - 1):
    for i in range(steps):
      j = (i + 1) % steps
      faces.append((row * steps + i, row * steps + j, (row + 1) * steps + j, (row + 1) * steps + i))
  mesh = bpy.data.meshes.new(name)
  if cap:
    faces += [tuple(range(steps))[::-1], tuple(range((rows - 1) * steps, rows * steps))]
  mesh.from_pydata(vertices, [], faces)
  layer = mesh.uv_layers.new(name="Tile")
  lengths = np.cumsum([0] + [math.dist(profile[i], profile[i + 1]) for i in range(rows - 1)])
  for polygon in list(mesh.polygons)[:(rows - 1) * steps]:
    row, i = divmod(polygon.index, steps)
    for index, (u, v) in zip(polygon.loop_indices, ((i, row), (i + 1, row), (i + 1, row + 1), (i, row + 1))):
      layer.data[index].uv = (u / steps, lengths[v] / lengths[-1])
  mesh.materials.append(material)
  item = bpy.data.objects.new(name, mesh)
  bpy.context.scene.collection.objects.link(item)
  if tile:
    box_uv(item, tile)
  if smooth:
    select([item])
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
  return item


# MARK: - Export

def export(objects, name, longest=2.0, clear=None):
  """Stands the model on the ground, centred, `longest` metres on its long side, and writes the USDZ.
  `clear` names see-through materials and their opacity, which Blender's exporter leaves out."""
  low, high = bounds(objects)
  middle = Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, low.z))
  scale = longest / max(high - low)
  for item in objects:
    item.matrix_world = item.matrix_world.copy()
    item.location = (item.location - middle) * scale
    item.scale *= scale
  select(objects)
  bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
  path, stage_path = (os.path.join(OUT["dir"], f"{name}.{kind}") for kind in ("usdz", "usdc"))
  bpy.ops.wm.usd_export(filepath=stage_path, selected_objects_only=True, export_materials=True, generate_preview_surface=True,
                        export_textures_mode="NEW", overwrite_textures=True, convert_orientation=True, export_animation=False,
                        convert_world_material=False, root_prim_path="/Model")
  stage = Usd.Stage.Open(stage_path)
  for prim in stage.Traverse():
    opacity = (clear or {}).get(prim.GetParent().GetName())
    if opacity and prim.IsA(UsdShade.Shader) and UsdShade.Shader(prim).GetInput("opacity"):
      UsdShade.Shader(prim).GetInput("opacity").Set(opacity)
  stage.Save()
  UsdUtils.CreateNewUsdzPackage(stage_path, path)
  total = 0
  for item in objects:
    item.data.calc_loop_triangles()
    total += len(item.data.loop_triangles)
  print(f"DONE {path} triangles={total} bytes={os.path.getsize(path)}")
