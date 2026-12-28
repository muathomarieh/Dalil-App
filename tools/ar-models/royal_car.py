"""The dark red royal car of the Royal Automobile Museum, from the raw Meshy GLB. Unlike stone, a car
needs its chrome, glass and lacquer, so the shine is baked too.

  blender -b -P tools/ar-models/royal_car.py -- model.glb out-dir
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit

source, out = sys.argv[sys.argv.index("--") + 1:][:2]
kit.start(out)


def lacquer(rgb):
  """Lifts the red of the nearly black paint; leaves tyres, chrome and cream leather alone. The black
  rays of the royal standard came out navy, which reads as a British flag, so blue becomes grey."""
  rgb = np.concatenate([rgb[..., :2], np.minimum(rgb[..., 2:3], rgb[..., :2].max(-1, keepdims=True))], -1)
  red = np.clip((rgb[..., 0] - np.maximum(rgb[..., 1], rgb[..., 2]) * 1.5) * 6, 0, 1)[..., None]
  return rgb * (1 - red) + rgb * np.array([2.5, 0.95, 1.0], np.float32) * red


car = kit.lighten(source, "car", 95_000, texture=4096, detail=2048, metal=True, ao=0.3, adjust=lacquer)
kit.export([car], "royal-automobile-museum-car")
