"""Shared pieces for training, evaluation and export."""

from __future__ import annotations

import csv
import random
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import torch
from PIL import Image
from torch import nn
from torch.utils.data import Dataset
from torchvision import models, transforms

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
CHECKPOINTS = ROOT / "checkpoints"
REPORT = ROOT / "report"
MANIFEST = ROOT / "manifest.csv"
SEED = 42

# Dataset class names (folder names) in model output order, and the slug each one has in the app.
CLASSES = ["other", "petra", "qasr_kharana", "qusayr_amra"]
APP_LABELS = {"other": "other", "petra": "petra", "qasr_kharana": "qasr-kharana", "qusayr_amra": "qusayr-amra"}
PLACE_CLASSES = [c for c in CLASSES if c != "other"]

IMAGE_SIZE = 224
MEAN = (0.485, 0.456, 0.406)
STD = (0.229, 0.224, 0.225)


@dataclass(frozen=True)
class Backbone:
  name: str
  build: callable
  head_attr: str  # where the final Linear lives


def _mobilenet() -> nn.Module:
  return models.mobilenet_v3_large(weights=models.MobileNet_V3_Large_Weights.IMAGENET1K_V2)


def _efficientnet() -> nn.Module:
  return models.efficientnet_b0(weights=models.EfficientNet_B0_Weights.IMAGENET1K_V1)


BACKBONES = {
  "mobilenet_v3_large": Backbone("mobilenet_v3_large", _mobilenet, "classifier.3"),
  "efficientnet_b0": Backbone("efficientnet_b0", _efficientnet, "classifier.1"),
}


def build_model(name: str) -> nn.Module:
  """ImageNet-pretrained backbone with a fresh 4-class head."""
  spec = BACKBONES[name]
  model = spec.build()
  parent_name, _, leaf = spec.head_attr.rpartition(".")
  parent = model.get_submodule(parent_name)
  old: nn.Linear = getattr(parent, leaf)
  setattr(parent, leaf, nn.Linear(old.in_features, len(CLASSES)))
  return model


def head_parameters(model: nn.Module, name: str):
  parent_name = BACKBONES[name].head_attr.rpartition(".")[0]
  return list(model.get_submodule(parent_name).parameters())


def seed_everything(seed: int = SEED) -> None:
  random.seed(seed)
  np.random.seed(seed)
  torch.manual_seed(seed)


def device() -> torch.device:
  if torch.backends.mps.is_available():
    return torch.device("mps")
  return torch.device("cuda" if torch.cuda.is_available() else "cpu")


# MARK: - Data

def read_manifest() -> list[dict]:
  with MANIFEST.open() as handle:
    return list(csv.DictReader(handle))


def rows_for(split: str) -> list[dict]:
  return [r for r in read_manifest() if r["split"] == split]


# Tourist photos: off-centre framing, partial views, phone colour casts, tilt, people in front.
train_transform = transforms.Compose([
  transforms.RandomResizedCrop(IMAGE_SIZE, scale=(0.3, 1.0), ratio=(0.7, 1.4)),
  transforms.RandomHorizontalFlip(),
  transforms.RandomApply([transforms.RandomRotation(12)], p=0.3),
  transforms.RandomPerspective(distortion_scale=0.2, p=0.3),
  transforms.ColorJitter(brightness=0.35, contrast=0.3, saturation=0.3, hue=0.04),
  transforms.RandomGrayscale(p=0.03),
  transforms.RandomApply([transforms.GaussianBlur(5, sigma=(0.1, 1.5))], p=0.15),
  transforms.ToTensor(),
  transforms.Normalize(MEAN, STD),
  transforms.RandomErasing(p=0.2, scale=(0.02, 0.15)),
])

# Matches Vision's `.centerCrop` on iOS: shortest side to 224, then a centred 224x224 crop.
eval_resize = transforms.Compose([transforms.Resize(IMAGE_SIZE), transforms.CenterCrop(IMAGE_SIZE)])
eval_transform = transforms.Compose([eval_resize, transforms.ToTensor(), transforms.Normalize(MEAN, STD)])


class LandmarkDataset(Dataset):
  def __init__(self, rows: list[dict], transform) -> None:
    self.rows = rows
    self.transform = transform
    self.targets = [CLASSES.index(r["label"]) for r in rows]

  def __len__(self) -> int:
    return len(self.rows)

  def __getitem__(self, index: int):
    with Image.open(DATA / self.rows[index]["file"]) as image:
      image = image.convert("RGB")
    return self.transform(image), self.targets[index]


@torch.no_grad()
def predict_logits(model: nn.Module, loader, dev: torch.device) -> tuple[np.ndarray, np.ndarray]:
  model.eval()
  logits, targets = [], []
  for x, y in loader:
    logits.append(model(x.to(dev)).float().cpu())
    targets.append(y)
  return torch.cat(logits).numpy(), torch.cat(targets).numpy()


def softmax(logits: np.ndarray, temperature: float = 1.0) -> np.ndarray:
  z = logits / temperature
  z = z - z.max(axis=1, keepdims=True)
  e = np.exp(z)
  return e / e.sum(axis=1, keepdims=True)
