"""Makes a phone-ready USDZ from a dense model (a scan or a raw Meshy GLB).

The dense mesh is reduced, then its lost detail is baked back as a normal map and its contact shadows as
ambient occlusion, so the light mesh looks like the dense one.

  blender -b -P tools/ar-models/bake_ar_model.py -- model.glb out-dir name [--triangles 95000] [--texture 4096]
          [--saturation 1.0] [--contrast 1.0] [--rough 0.85] [--add part.glb]
"""
import argparse
import os
import sys

import bpy
import numpy as np

parser = argparse.ArgumentParser()
parser.add_argument("source")
parser.add_argument("out")
parser.add_argument("name")
parser.add_argument("--triangles", type=int, default=95_000)
parser.add_argument("--texture", type=int, default=4096)
parser.add_argument("--normal", type=int, default=2048)
parser.add_argument("--ao", type=float, default=0.45, help="how strongly the crevices darken the colour")
parser.add_argument("--saturation", type=float, default=1.0)
parser.add_argument("--contrast", type=float, default=1.0)
parser.add_argument("--rough", type=float, default=0.85)
parser.add_argument("--add", help="a finished GLB to ship with the model as it is (Kharana's courtyard)")
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
os.makedirs(args.out, exist_ok=True)

# MARK: - Load

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=args.source)
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for mesh in meshes:
  mesh.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
  bpy.ops.object.join()
high = bpy.context.view_layer.objects.active
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
size = max(high.dimensions)

scene = bpy.context.scene
scene.render.engine = "CYCLES"
preferences = bpy.context.preferences.addons["cycles"].preferences
preferences.compute_device_type = "METAL"
preferences.get_devices()
for device in preferences.devices:
  device.use = device.type == "METAL"
scene.cycles.device = "GPU"

# MARK: - Reduce

low = high.copy()
low.data = high.data.copy()
low.name = low.data.name = args.name
scene.collection.objects.link(low)
bpy.ops.object.select_all(action="DESELECT")
low.select_set(True)
bpy.context.view_layer.objects.active = low

# glTF splits vertices along the texture seams. Welding them (the UVs stay per corner) avoids cracks.
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=size * 1e-6)
bpy.ops.object.mode_set(mode="OBJECT")
low.data.calc_loop_triangles()
before = len(low.data.loop_triangles)
if before > args.triangles:
  modifier = low.modifiers.new("Reduce", "DECIMATE")
  modifier.ratio = args.triangles / before
  modifier.use_collapse_triangulate = True
  bpy.ops.object.modifier_apply(modifier=modifier.name)
if low.data.has_custom_normals:
  bpy.ops.mesh.customdata_custom_splitnormals_clear()
bpy.ops.object.shade_smooth()

# MARK: - Bake

def image(name, side, is_data):
  picture = bpy.data.images.new(name, side, side, alpha=False, is_data=is_data)
  picture.generated_color = (0.5, 0.5, 1, 1) if name.endswith("normal") else (1, 1, 1, 1)
  return picture


material = bpy.data.materials.new(args.name)
material.use_nodes = True
nodes, links = material.node_tree.nodes, material.node_tree.links
low.data.materials.clear()
low.data.materials.append(material)
target = nodes.new("ShaderNodeTexImage")
nodes.active = target


def bake(kind, picture, samples, **options):
  target.image = picture
  nodes.active = target
  scene.cycles.samples = samples
  bpy.ops.object.select_all(action="DESELECT")
  high.select_set(True)
  low.select_set(True)
  bpy.context.view_layer.objects.active = low
  bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=size * 0.006,
                      max_ray_distance=size * 0.02, margin=16, use_clear=False, **options)


color = image(f"{args.name}_color", args.texture, False)
normal = image(f"{args.name}_normal", args.normal, True)
shade = image(f"{args.name}_ao", args.normal, True)
bake("DIFFUSE", color, 4, pass_filter={"COLOR"})
bake("NORMAL", normal, 8)
# Occlusion is seen by the dense mesh, whose normal map would only add noise.
world = bpy.data.worlds.new("World")
scene.world = world
world.light_settings.distance = size * 0.25
low.hide_render = False
bake("AO", shade, 64)

# MARK: - Colour

def pixels(picture):
  values = np.empty(picture.size[0] * picture.size[1] * 4, np.float32)
  picture.pixels.foreach_get(values)
  return values.reshape(picture.size[1], picture.size[0], 4)


values = pixels(color)
rgb = values[..., :3]
occlusion = pixels(shade)[..., 0]
scale = args.texture // args.normal
if scale > 1:
  occlusion = occlusion.repeat(scale, 0).repeat(scale, 1)
grey = (rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32))[..., None]
rgb = grey + (rgb - grey) * args.saturation
middle = float(np.median(grey))
rgb = middle + (rgb - middle) * args.contrast
# Light that bounces around in warm stone keeps the crevices warm, not grey.
rgb *= (1 - args.ao + args.ao * occlusion)[..., None] ** np.array([0.7, 1, 1.15], np.float32)
values[..., :3] = np.clip(rgb, 0, 1)
color.pixels.foreach_set(values.ravel())
color.update()

# MARK: - Material and export

nodes.remove(target)
shader = nodes["Principled BSDF"]
shader.inputs["Roughness"].default_value = args.rough
shader.inputs["Metallic"].default_value = 0
for picture, quality in ((color, 90), (normal, 95)):
  path = os.path.join(args.out, f"{picture.name}.jpg")
  scene.render.image_settings.file_format = "JPEG"
  picture.filepath_raw = path
  picture.file_format = "JPEG"
  picture.save(filepath=path, quality=quality)
  picture.source = "FILE"
  picture.reload()
color_node = nodes.new("ShaderNodeTexImage")
color_node.image = color
links.new(color_node.outputs["Color"], shader.inputs["Base Color"])
normal_node = nodes.new("ShaderNodeTexImage")
normal_node.image = normal
normal.colorspace_settings.name = "Non-Color"
normal_map = nodes.new("ShaderNodeNormalMap")
links.new(normal_node.outputs["Color"], normal_map.inputs["Color"])
links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])

bpy.data.objects.remove(high)
bpy.ops.object.select_all(action="DESELECT")
if args.add:
  bpy.ops.import_scene.gltf(filepath=args.add)
low.select_set(True)
bpy.context.view_layer.objects.active = low
path = os.path.join(args.out, f"{args.name}.usdz")
bpy.ops.wm.usd_export(filepath=path, selected_objects_only=True, export_materials=True,
                      generate_preview_surface=True, export_textures_mode="NEW", convert_orientation=True,
                      export_animation=False, convert_world_material=False, root_prim_path="/Model")
low.data.calc_loop_triangles()
print(f"DONE {path} triangles={len(low.data.loop_triangles)} from={before} bytes={os.path.getsize(path)}")
