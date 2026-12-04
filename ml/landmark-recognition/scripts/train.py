"""Fine-tunes ImageNet backbones on the landmark dataset and keeps the best on validation macro-F1.

Usage: python scripts/train.py [--backbones mobilenet_v3_large efficientnet_b0] [--epochs 30]
Writes checkpoints/<backbone>.pt, checkpoints/<backbone>_history.json and checkpoints/selection.json.
"""

from __future__ import annotations

import argparse
import json
import math
import time

import numpy as np
import torch
from sklearn.metrics import f1_score
from torch import nn
from torch.utils.data import DataLoader

from common import (BACKBONES, CHECKPOINTS, CLASSES, LandmarkDataset, build_model, device, eval_transform,
                    head_parameters, predict_logits, rows_for, seed_everything, train_transform)


def class_weights(targets: list[int]) -> torch.Tensor:
  counts = np.bincount(targets, minlength=len(CLASSES)).astype(np.float32)
  weights = counts.sum() / (len(CLASSES) * counts)
  return torch.tensor(weights, dtype=torch.float32)


def train_one(name: str, epochs: int, patience: int, batch_size: int) -> dict:
  seed_everything()
  dev = device()
  train_set = LandmarkDataset(rows_for("train"), train_transform)
  val_set = LandmarkDataset(rows_for("val"), eval_transform)
  generator = torch.Generator().manual_seed(42)
  train_loader = DataLoader(train_set, batch_size=batch_size, shuffle=True, num_workers=4,
                            persistent_workers=True, generator=generator, drop_last=True)
  val_loader = DataLoader(val_set, batch_size=64, num_workers=4, persistent_workers=True)

  model = build_model(name).to(dev)
  head = head_parameters(model, name)
  head_ids = {id(p) for p in head}
  body = [p for p in model.parameters() if id(p) not in head_ids]
  optimizer = torch.optim.AdamW([
    {"params": body, "lr": 2e-4},
    {"params": head, "lr": 2e-3},
  ], weight_decay=0.02)
  steps_per_epoch = len(train_loader)
  warmup = steps_per_epoch  # one epoch of linear warm-up, then cosine decay
  total = steps_per_epoch * epochs
  scheduler = torch.optim.lr_scheduler.LambdaLR(
    optimizer, lambda s: (s + 1) / warmup if s < warmup else 0.5 * (1 + math.cos(math.pi * (s - warmup) / max(1, total - warmup))))
  criterion = nn.CrossEntropyLoss(weight=class_weights(train_set.targets).to(dev), label_smoothing=0.1)
  eval_criterion = nn.CrossEntropyLoss()

  history, best_f1, best_epoch, stale = [], -1.0, 0, 0
  CHECKPOINTS.mkdir(exist_ok=True)
  for epoch in range(1, epochs + 1):
    started = time.time()
    model.train()
    running_loss, correct, seen = 0.0, 0, 0
    for x, y in train_loader:
      x, y = x.to(dev), y.to(dev)
      optimizer.zero_grad(set_to_none=True)
      logits = model(x)
      loss = criterion(logits, y)
      loss.backward()
      optimizer.step()
      scheduler.step()
      running_loss += loss.item() * len(y)
      correct += (logits.argmax(1) == y).sum().item()
      seen += len(y)

    val_logits, val_targets = predict_logits(model, val_loader, dev)
    val_loss = eval_criterion(torch.from_numpy(val_logits), torch.from_numpy(val_targets)).item()
    val_pred = val_logits.argmax(1)
    val_f1 = f1_score(val_targets, val_pred, average="macro")
    row = {"epoch": epoch, "train_loss": running_loss / seen, "train_acc": correct / seen,
           "val_loss": val_loss, "val_acc": float((val_pred == val_targets).mean()), "val_macro_f1": val_f1}
    history.append(row)
    print(f"[{name}] epoch {epoch:2d} train_loss {row['train_loss']:.3f} acc {row['train_acc']:.3f} | "
          f"val_loss {val_loss:.3f} acc {row['val_acc']:.3f} macroF1 {val_f1:.3f} ({time.time() - started:.0f}s)", flush=True)

    if val_f1 > best_f1 + 1e-4 or (abs(val_f1 - best_f1) <= 1e-4 and val_loss < history[best_epoch - 1]["val_loss"]):
      best_f1, best_epoch, stale = val_f1, epoch, 0
      torch.save(model.state_dict(), CHECKPOINTS / f"{name}.pt")
    else:
      stale += 1
      if stale >= patience:
        print(f"[{name}] early stop at epoch {epoch} (best {best_epoch})", flush=True)
        break

  params = sum(p.numel() for p in model.parameters())
  summary = {"backbone": name, "best_epoch": best_epoch, "best_val_macro_f1": best_f1,
             "best_val_loss": history[best_epoch - 1]["val_loss"], "params": params, "history": history}
  (CHECKPOINTS / f"{name}_history.json").write_text(json.dumps(summary, indent=2))
  return summary


def main() -> None:
  parser = argparse.ArgumentParser()
  parser.add_argument("--backbones", nargs="+", default=list(BACKBONES))
  parser.add_argument("--epochs", type=int, default=30)
  parser.add_argument("--patience", type=int, default=7)
  parser.add_argument("--batch-size", type=int, default=32)
  args = parser.parse_args()

  results = [train_one(name, args.epochs, args.patience, args.batch_size) for name in args.backbones]
  # Best validation macro-F1 wins; within 0.5 points the smaller (faster on phone) model wins.
  top = max(r["best_val_macro_f1"] for r in results)
  chosen = min((r for r in results if r["best_val_macro_f1"] >= top - 0.005), key=lambda r: r["params"])
  selection = {"chosen": chosen["backbone"],
               "candidates": [{k: r[k] for k in ("backbone", "best_epoch", "best_val_macro_f1", "best_val_loss", "params")}
                              for r in results]}
  (CHECKPOINTS / "selection.json").write_text(json.dumps(selection, indent=2))
  print(json.dumps(selection, indent=2))


if __name__ == "__main__":
  main()
