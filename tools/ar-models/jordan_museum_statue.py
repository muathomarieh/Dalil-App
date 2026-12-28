"""The two-headed 'Ain Ghazal statue of The Jordan Museum, from the raw Meshy GLB.

The museum photo was lit orange, so the model came out as one flat orange. This paints it as the real
statue: pale lime plaster, darker in the cracks, with bitumen-black eyes, on a small museum plinth.

  blender -b -P tools/ar-models/jordan_museum_statue.py -- model.glb out-dir
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit

source, out = sys.argv[sys.argv.index("--") + 1:][:2]
kit.start(out)


def plaster(material):
  nodes, links = material.node_tree.nodes, material.node_tree.links
  shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
  colour = shader.inputs["Base Color"].links[0].from_socket
  grey = nodes.new("ShaderNodeRGBToBW")
  links.new(colour, grey.inputs[0])
  place = nodes.new("ShaderNodeTexCoord")
  stains, grain = nodes.new("ShaderNodeTexNoise"), nodes.new("ShaderNodeTexNoise")
  for noise, scale, detail in ((stains, 3.2, 6), (grain, 38, 4)):
    noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = scale, detail
    links.new(place.outputs["Object"], noise.inputs["Vector"])
  ramp = nodes.new("ShaderNodeValToRGB")
  ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = 0.36, 0.62
  ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (0.43, 0.29, 0.18, 1), (0.72, 0.59, 0.43, 1)
  links.new(stains.outputs[0], ramp.inputs[0])
  speckle = nodes.new("ShaderNodeMapRange")
  speckle.inputs["To Min"].default_value, speckle.inputs["To Max"].default_value = 0.8, 1.16
  links.new(grain.outputs[0], speckle.inputs[0])
  # How much lighter or darker the model's own paint is than its usual tone: cracks, pupils, eye whites.
  own = nodes.new("ShaderNodeMapRange")
  own.clamp = False
  own.inputs["From Min"].default_value, own.inputs["From Max"].default_value = 0.0, TONE
  links.new(grey.outputs[0], own.inputs[0])
  power = nodes.new("ShaderNodeMath")
  power.operation, power.inputs[1].default_value = "POWER", 1.5
  links.new(own.outputs[0], power.inputs[0])
  both = nodes.new("ShaderNodeMath")
  both.operation = "MULTIPLY"
  links.new(power.outputs[0], both.inputs[0])
  links.new(speckle.outputs[0], both.inputs[1])
  mix = nodes.new("ShaderNodeVectorMath")
  mix.operation = "SCALE"
  links.new(ramp.outputs[0], mix.inputs[0])
  links.new(both.outputs[0], mix.inputs["Scale"])
  links.new(mix.outputs[0], shader.inputs["Base Color"])


# The usual (median) linear luminance of the raw model's colour.
TONE = 0.26
statue = kit.lighten(source, "statue", 60_000, texture=4096, detail=2048, tint=plaster, rough=0.92, ao=0.5)
low, high = kit.bounds([statue])
stone = kit.paint("plinth", (0.05, 0.05, 0.055), 0.5)
plinth = kit.block("plinth", ((low.x + high.x) / 2, (low.y + high.y) / 2, low.z - 0.05), (high.x - low.x + 0.18, high.y - low.y + 0.22, 0.12), stone, bevel=0.012)
plinth = kit.flatten([plinth], "plinth", texture=512, rough=0.45)
kit.export([statue, plinth], "jordan-museum-statue")
