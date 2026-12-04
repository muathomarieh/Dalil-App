"""Exports the chosen checkpoint to Core ML and checks it against PyTorch.

The exported model takes an RGB image (224x224, Vision scales/crops it) and returns `classLabel` plus
`classLabel_probs` keyed by the app's place slugs. ImageNet normalisation and the calibration temperature
are folded into the model, so the probabilities are calibrated and the app needs no preprocessing.

Usage: python scripts/export_coreml.py
Writes Dalil/Resources/ML/LandmarkClassifier.mlpackage and checkpoints/coreml.json.
"""

from __future__ import annotations

import json
import shutil
import subprocess

import coremltools as ct
import numpy as np
import torch
from PIL import Image
from torch import nn

from common import (APP_LABELS, CHECKPOINTS, CLASSES, DATA, IMAGE_SIZE, MEAN, ROOT, STD, build_model, eval_resize,
                    eval_transform, rows_for, softmax)

# Saved straight into the app target (synchronized folder group), the only committed copy.
PACKAGE = ROOT.parent.parent / "Dalil" / "Resources" / "ML" / "LandmarkClassifier.mlpackage"
PARITY_SAMPLE = 120


class Deployable(nn.Module):
  """Pixels in [0, 1] -> normalise -> backbone -> logits / T -> softmax."""

  def __init__(self, backbone: nn.Module, temperature: float) -> None:
    super().__init__()
    self.backbone = backbone
    self.register_buffer("mean", torch.tensor(MEAN).view(1, 3, 1, 1))
    self.register_buffer("std", torch.tensor(STD).view(1, 3, 1, 1))
    self.temperature = temperature

  def forward(self, x: torch.Tensor) -> torch.Tensor:
    return torch.softmax(self.backbone((x - self.mean) / self.std) / self.temperature, dim=1)


def main() -> None:
  name = json.loads((CHECKPOINTS / "selection.json").read_text())["chosen"]
  calibration = json.loads((CHECKPOINTS / "calibration.json").read_text())
  backbone = build_model(name)
  backbone.load_state_dict(torch.load(CHECKPOINTS / f"{name}.pt", map_location="cpu"))
  model = Deployable(backbone, calibration["temperature"]).eval()

  example = torch.rand(1, 3, IMAGE_SIZE, IMAGE_SIZE)
  traced = torch.jit.trace(model, example)
  mlmodel = ct.convert(
    traced,
    inputs=[ct.ImageType(name="image", shape=example.shape, scale=1 / 255.0, color_layout=ct.colorlayout.RGB)],
    classifier_config=ct.ClassifierConfig([APP_LABELS[c] for c in CLASSES]),
    convert_to="mlprogram",
    compute_precision=ct.precision.FLOAT16,
    minimum_deployment_target=ct.target.iOS17,
  )
  mlmodel.short_description = (
    "Recognizes Petra, Qusayr Amra and Qasr Kharana in a photo; 'other' means none of them. "
    f"Fine-tuned {name}; probabilities are temperature-calibrated.")
  mlmodel.author = "Dalil"
  mlmodel.license = "Model weights: Dalil. Training images: Wikimedia Commons (CC0/PD/CC BY/CC BY-SA), see manifest.csv."
  mlmodel.version = "1.0"
  mlmodel.input_description["image"] = "Photo; Vision center-crops it to 224x224"
  mlmodel.user_defined_metadata["confidenceThreshold"] = f"{calibration['threshold']:.2f}"
  mlmodel.user_defined_metadata["temperature"] = f"{calibration['temperature']:.4f}"
  mlmodel.user_defined_metadata["backbone"] = name
  if PACKAGE.exists():
    shutil.rmtree(PACKAGE)
  PACKAGE.parent.mkdir(parents=True, exist_ok=True)
  mlmodel.save(str(PACKAGE))

  # Parity: same centre-cropped image through PyTorch (fp32) and Core ML (fp16).
  rows = rows_for("test")
  rng = np.random.default_rng(42)
  sample = [rows[i] for i in rng.choice(len(rows), size=min(PARITY_SAMPLE, len(rows)), replace=False)]
  loaded = ct.models.MLModel(str(PACKAGE))
  probs_name = loaded.get_spec().description.predictedProbabilitiesName
  diffs, agree = [], 0
  for row in sample:
    with Image.open(DATA / row["file"]) as image:
      image = image.convert("RGB")
    cropped = eval_resize(image)
    with torch.no_grad():
      torch_probs = model(torch.from_numpy(np.asarray(cropped, dtype=np.float32) / 255.0).permute(2, 0, 1)[None])[0].numpy()
      # also confirm the deployable wrapper equals the evaluation pipeline
      ref = softmax(backbone(eval_transform(image)[None]).numpy(), calibration["temperature"])[0]
    out = loaded.predict({"image": cropped})[probs_name]
    coreml_probs = np.array([out[APP_LABELS[c]] for c in CLASSES])
    diffs.append(np.abs(coreml_probs - torch_probs).max())
    agree += int(coreml_probs.argmax() == torch_probs.argmax())
    assert np.abs(ref - torch_probs).max() < 1e-4

  size = int(subprocess.check_output(["du", "-sk", str(PACKAGE)]).split()[0]) * 1024
  result = {"backbone": name, "package": PACKAGE.name, "size_bytes": size, "size_mb": round(size / 1e6, 2),
            "precision": "float16", "parity_images": len(sample), "top1_agreement": agree / len(sample),
            "max_abs_prob_diff": float(np.max(diffs)), "mean_abs_prob_diff": float(np.mean(diffs)),
            "labels": [APP_LABELS[c] for c in CLASSES], "outputs": ["classLabel", probs_name], **calibration}
  (CHECKPOINTS / "coreml.json").write_text(json.dumps(result, indent=2))
  print(json.dumps(result, indent=2))



if __name__ == "__main__":
  main()
