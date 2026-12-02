"""Evaluates the chosen checkpoint on the held-out test set and writes report/.

1. Fits a softmax temperature on the validation set (calibration; it is baked into the Core ML model).
2. Picks the "not sure" confidence threshold on the validation set.
3. Computes every metric on the test set and writes report/metrics.json, report/REPORT.md and PNG plots.

Usage: python scripts/evaluate.py
"""

from __future__ import annotations

import json

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import torch
from PIL import Image
from scipy.optimize import minimize_scalar
from sklearn.metrics import (accuracy_score, average_precision_score, balanced_accuracy_score, confusion_matrix,
                             log_loss, precision_recall_curve, precision_recall_fscore_support, roc_auc_score, roc_curve,
                             top_k_accuracy_score)
from torch.utils.data import DataLoader

from common import (CHECKPOINTS, CLASSES, DATA, PLACE_CLASSES, REPORT, LandmarkDataset, build_model, device,
                    eval_resize, eval_transform, predict_logits, rows_for, softmax)

# Design tokens (dataviz reference palette, light surface).
SURFACE, INK, INK_2, GRID = "#fcfcfb", "#0b0b0b", "#52514e", "#e4e3df"
SERIES = {"other": "#2a78d6", "petra": "#eb6834", "qasr_kharana": "#1baf7a", "qusayr_amra": "#eda100"}
TARGET_PRECISION = 0.95  # the app should be right at least this often when it says "This is <place>!"

plt.rcParams.update({
  "figure.facecolor": SURFACE, "axes.facecolor": SURFACE, "savefig.facecolor": SURFACE,
  "axes.edgecolor": GRID, "axes.labelcolor": INK_2, "xtick.color": INK_2, "ytick.color": INK_2,
  "text.color": INK, "axes.grid": True, "grid.color": GRID, "grid.linewidth": 0.6,
  "axes.spines.top": False, "axes.spines.right": False, "font.size": 10, "lines.linewidth": 2,
  "legend.frameon": False,
})


# MARK: - Calibration & threshold

def fit_temperature(logits: np.ndarray, targets: np.ndarray) -> float:
  def nll(t: float) -> float:
    p = softmax(logits, t)
    return -np.log(p[np.arange(len(targets)), targets] + 1e-12).mean()
  return float(minimize_scalar(nll, bounds=(0.3, 5.0), method="bounded").x)


def ece(probs: np.ndarray, targets: np.ndarray, bins: int = 10) -> tuple[float, list[dict]]:
  conf, pred = probs.max(1), probs.argmax(1)
  edges = np.linspace(0, 1, bins + 1)
  total, rows = 0.0, []
  for lo, hi in zip(edges[:-1], edges[1:]):
    mask = (conf > lo) & (conf <= hi)
    if mask.any():
      acc, avg = float((pred[mask] == targets[mask]).mean()), float(conf[mask].mean())
      total += mask.mean() * abs(acc - avg)
      rows.append({"lo": float(lo), "hi": float(hi), "count": int(mask.sum()), "accuracy": acc, "confidence": avg})
  return float(total), rows


def place_claims(probs: np.ndarray, threshold: float) -> np.ndarray:
  """Mask of images where the app would say "This is <place>!": top-1 is a place and confidence >= threshold."""
  pred = probs.argmax(1)
  return (pred != CLASSES.index("other")) & (probs.max(1) >= threshold)


def selective_stats(probs: np.ndarray, targets: np.ndarray, threshold: float) -> dict:
  pred, conf = probs.argmax(1), probs.max(1)
  claims = place_claims(probs, threshold)
  is_place = targets != CLASSES.index("other")
  confident = conf >= threshold
  return {
    "threshold": threshold,
    "coverage": float(confident.mean()),  # share of photos that get a definite answer
    "selective_accuracy": float((pred[confident] == targets[confident]).mean()) if confident.any() else float("nan"),
    "place_claim_precision": float((pred[claims] == targets[claims]).mean()) if claims.any() else float("nan"),
    "place_recall": float(((pred == targets) & claims)[is_place].mean()),  # place photos confirmed as their place
    "place_coverage": float(confident[is_place].mean()),
    "other_false_claims": int((claims & ~is_place).sum()),
  }


def choose_threshold(probs: np.ndarray, targets: np.ndarray) -> tuple[float, list[dict]]:
  """Lowest threshold whose validation place-claim precision reaches TARGET_PRECISION (max coverage)."""
  sweep = [selective_stats(probs, targets, t) for t in np.round(np.arange(0.30, 0.991, 0.01), 2)]
  passing = [s for s in sweep if s["place_claim_precision"] >= TARGET_PRECISION]
  chosen = passing[0]["threshold"] if passing else 0.9
  return float(chosen), sweep


# MARK: - Plots

def save(fig, name: str) -> str:
  path = REPORT / name
  fig.tight_layout()
  fig.savefig(path, dpi=150)
  plt.close(fig)
  return name


def plot_confusion(cm: np.ndarray, normalized: bool) -> str:
  fig, ax = plt.subplots(figsize=(5.4, 4.6))
  data = cm / cm.sum(1, keepdims=True) if normalized else cm
  ax.imshow(data, cmap="Blues", vmin=0, vmax=1 if normalized else data.max())
  ax.grid(False)
  for i in range(len(CLASSES)):
    for j in range(len(CLASSES)):
      text = f"{data[i, j]:.2f}" if normalized else str(cm[i, j])
      ax.text(j, i, text, ha="center", va="center", color="white" if data[i, j] > (0.55 if normalized else data.max() * 0.55) else INK)
  ax.set_xticks(range(len(CLASSES)), CLASSES, rotation=25, ha="right")
  ax.set_yticks(range(len(CLASSES)), CLASSES)
  ax.set_xlabel("Predicted")
  ax.set_ylabel("True")
  ax.set_title("Confusion matrix (row-normalized)" if normalized else "Confusion matrix (counts)", loc="left")
  return save(fig, "confusion_matrix_normalized.png" if normalized else "confusion_matrix.png")


def plot_curves(probs, targets, kind: str) -> str:
  fig, ax = plt.subplots(figsize=(5.6, 4.6))
  for k, name in enumerate(CLASSES):
    y = (targets == k).astype(int)
    if kind == "roc":
      fpr, tpr, _ = roc_curve(y, probs[:, k])
      ax.plot(fpr, tpr, color=SERIES[name], label=f"{name} (AUC {roc_auc_score(y, probs[:, k]):.3f})")
    else:
      precision, recall, _ = precision_recall_curve(y, probs[:, k])
      ax.plot(recall, precision, color=SERIES[name], label=f"{name} (AP {average_precision_score(y, probs[:, k]):.3f})")
  if kind == "roc":
    ax.plot([0, 1], [0, 1], color=GRID, linestyle="--", linewidth=1)
    ax.set(xlabel="False positive rate", ylabel="True positive rate")
    ax.set_title("ROC curves, one-vs-rest (test)", loc="left")
  else:
    ax.set(xlabel="Recall", ylabel="Precision", ylim=(0, 1.02))
    ax.set_title("Precision-recall curves (test)", loc="left")
  ax.legend(loc="lower right" if kind == "roc" else "lower left")
  return save(fig, f"{kind}_curves.png" if kind == "roc" else "pr_curves.png")


def plot_reliability(rows_before, rows_after, ece_before, ece_after) -> str:
  fig, ax = plt.subplots(figsize=(5.2, 4.6))
  ax.plot([0, 1], [0, 1], color=GRID, linestyle="--", linewidth=1, label="perfect calibration")
  for rows, color, label in ((rows_before, "#2a78d6", f"raw softmax (ECE {ece_before:.3f})"),
                             (rows_after, "#eb6834", f"temperature-scaled (ECE {ece_after:.3f})")):
    ax.plot([r["confidence"] for r in rows], [r["accuracy"] for r in rows], marker="o", markersize=5, color=color, label=label)
  ax.set(xlabel="Mean confidence in bin", ylabel="Accuracy in bin", xlim=(0, 1.02), ylim=(0, 1.02))
  ax.set_title("Reliability diagram (test)", loc="left")
  ax.legend(loc="upper left")
  return save(fig, "reliability_diagram.png")


def plot_history(history: list[dict]) -> str:
  epochs = [h["epoch"] for h in history]
  fig, (a, b) = plt.subplots(1, 2, figsize=(9.5, 3.8))
  a.plot(epochs, [h["train_loss"] for h in history], color="#2a78d6", label="train (augmented, label-smoothed)")
  a.plot(epochs, [h["val_loss"] for h in history], color="#eb6834", label="validation")
  a.set(xlabel="Epoch", ylabel="Cross-entropy loss")
  a.set_title("Loss", loc="left")
  a.legend()
  b.plot(epochs, [h["train_acc"] for h in history], color="#2a78d6", label="train accuracy")
  b.plot(epochs, [h["val_acc"] for h in history], color="#eb6834", label="validation accuracy")
  b.plot(epochs, [h["val_macro_f1"] for h in history], color="#1baf7a", label="validation macro-F1")
  b.set(xlabel="Epoch", ylim=(0, 1.02))
  b.set_title("Accuracy", loc="left")
  b.legend(loc="lower right")
  return save(fig, "training_curves.png")


def plot_threshold(sweep_val, sweep_test, threshold) -> str:
  fig, ax = plt.subplots(figsize=(6.2, 4.2))
  t = [s["threshold"] for s in sweep_test]
  ax.plot(t, [s["place_claim_precision"] for s in sweep_test], color="#2a78d6", label="place-claim precision (test)")
  ax.plot(t, [s["place_recall"] for s in sweep_test], color="#eb6834", label="place photos confirmed (test)")
  ax.plot(t, [s["coverage"] for s in sweep_test], color="#1baf7a", label="coverage: definite answers (test)")
  ax.plot([s["threshold"] for s in sweep_val], [s["place_claim_precision"] for s in sweep_val], color="#2a78d6",
          linestyle=":", linewidth=1.5, label="place-claim precision (val)")
  ax.axvline(threshold, color=INK_2, linewidth=1)
  ax.text(threshold + 0.01, 0.05, f"threshold {threshold:.2f}", color=INK_2)
  ax.set(xlabel="Confidence threshold", ylim=(0, 1.02))
  ax.set_title("Confidence threshold trade-off", loc="left")
  ax.legend(loc="lower left", fontsize=8)
  return save(fig, "threshold_tradeoff.png")


def misclassified_gallery(rows, probs, targets) -> str | None:
  pred = probs.argmax(1)
  wrong = [i for i in range(len(rows)) if pred[i] != targets[i]]
  wrong.sort(key=lambda i: -probs[i].max())
  if not wrong:
    return None
  shown = wrong[:24]
  cols = 4
  fig, axes = plt.subplots((len(shown) + cols - 1) // cols, cols, figsize=(cols * 2.6, 2.9 * ((len(shown) + cols - 1) // cols)))
  for ax in np.atleast_1d(axes).ravel():
    ax.axis("off")
  for ax, i in zip(np.atleast_1d(axes).ravel(), shown):
    with Image.open(DATA / rows[i]["file"]) as image:
      ax.imshow(eval_resize(image.convert("RGB")))
    ax.set_title(f"true {CLASSES[targets[i]]}\npred {CLASSES[pred[i]]} {probs[i].max():.2f}", fontsize=8)
  fig.suptitle(f"Misclassified test images ({len(wrong)} total, most confident first)", x=0.01, ha="left")
  return save(fig, "misclassified.png")


# MARK: - Main

def main() -> None:
  selection = json.loads((CHECKPOINTS / "selection.json").read_text())
  name = selection["chosen"]
  history = json.loads((CHECKPOINTS / f"{name}_history.json").read_text())
  dev = device()
  model = build_model(name)
  model.load_state_dict(torch.load(CHECKPOINTS / f"{name}.pt", map_location="cpu"))
  model.to(dev)

  val_rows, test_rows = rows_for("val"), rows_for("test")
  loader = lambda rows: DataLoader(LandmarkDataset(rows, eval_transform), batch_size=64, num_workers=4)
  val_logits, val_targets = predict_logits(model, loader(val_rows), dev)
  test_logits, test_targets = predict_logits(model, loader(test_rows), dev)

  temperature = fit_temperature(val_logits, val_targets)
  raw = softmax(test_logits)
  probs = softmax(test_logits, temperature)
  val_probs = softmax(val_logits, temperature)
  threshold, sweep_val = choose_threshold(val_probs, val_targets)
  sweep_test = [selective_stats(probs, test_targets, s["threshold"]) for s in sweep_val]

  if REPORT.exists():
    for png in REPORT.glob("*.png"):
      png.unlink()
  REPORT.mkdir(exist_ok=True)
  pred = probs.argmax(1)
  labels = list(range(len(CLASSES)))
  p, r, f, s = precision_recall_fscore_support(test_targets, pred, labels=labels, zero_division=0)
  macro = precision_recall_fscore_support(test_targets, pred, average="macro", zero_division=0)
  weighted = precision_recall_fscore_support(test_targets, pred, average="weighted", zero_division=0)
  cm = confusion_matrix(test_targets, pred, labels=labels)
  onehot = np.eye(len(CLASSES))[test_targets]
  ece_raw, rel_raw = ece(raw, test_targets)
  ece_cal, rel_cal = ece(probs, test_targets)

  metrics = {
    "backbone": name,
    "selection": selection,
    "test_images": int(len(test_targets)),
    "accuracy": accuracy_score(test_targets, pred),
    "balanced_accuracy": balanced_accuracy_score(test_targets, pred),
    "top2_accuracy": top_k_accuracy_score(test_targets, probs, k=2, labels=labels),
    "log_loss": log_loss(test_targets, probs, labels=labels),
    "log_loss_uncalibrated": log_loss(test_targets, raw, labels=labels),
    "per_class": {c: {"precision": float(p[k]), "recall": float(r[k]), "f1": float(f[k]), "support": int(s[k]),
                      "roc_auc": float(roc_auc_score(onehot[:, k], probs[:, k])),
                      "average_precision": float(average_precision_score(onehot[:, k], probs[:, k]))}
                  for k, c in enumerate(CLASSES)},
    "macro": {"precision": macro[0], "recall": macro[1], "f1": macro[2],
              "roc_auc": roc_auc_score(test_targets, probs, multi_class="ovr", average="macro"),
              "average_precision": average_precision_score(onehot, probs, average="macro")},
    "weighted": {"precision": weighted[0], "recall": weighted[1], "f1": weighted[2],
                 "roc_auc": roc_auc_score(test_targets, probs, multi_class="ovr", average="weighted"),
                 "average_precision": average_precision_score(onehot, probs, average="weighted")},
    "confusion_matrix": cm.tolist(),
    "calibration": {"temperature": temperature, "ece_uncalibrated": ece_raw, "ece": ece_cal, "bins": rel_cal},
    "threshold": {"value": threshold, "target_place_claim_precision": TARGET_PRECISION, "chosen_on": "validation",
                  "validation": selective_stats(val_probs, val_targets, threshold),
                  "test": selective_stats(probs, test_targets, threshold),
                  "test_at_0.5": selective_stats(probs, test_targets, 0.5)},
    "validation": {"accuracy": accuracy_score(val_targets, val_probs.argmax(1)),
                   "macro_f1": precision_recall_fscore_support(val_targets, val_probs.argmax(1), average="macro", zero_division=0)[2]},
    "history": history["history"],
  }
  metrics = json.loads(json.dumps(metrics, default=float))
  (REPORT / "metrics.json").write_text(json.dumps(metrics, indent=2))
  (CHECKPOINTS / "calibration.json").write_text(json.dumps({"temperature": temperature, "threshold": threshold}))

  plots = {
    "training": plot_history(history["history"]),
    "cm": plot_confusion(cm, False),
    "cm_norm": plot_confusion(cm, True),
    "roc": plot_curves(probs, test_targets, "roc"),
    "pr": plot_curves(probs, test_targets, "pr"),
    "reliability": plot_reliability(rel_raw, rel_cal, ece_raw, ece_cal),
    "threshold": plot_threshold(sweep_val, sweep_test, threshold),
    "misclassified": misclassified_gallery(test_rows, probs, test_targets),
  }
  (CHECKPOINTS / "plots.json").write_text(json.dumps(plots))
  print(json.dumps({k: metrics[k] for k in ("accuracy", "balanced_accuracy", "top2_accuracy", "log_loss", "macro")}, indent=2))
  print(json.dumps(metrics["threshold"], indent=2))


if __name__ == "__main__":
  main()
