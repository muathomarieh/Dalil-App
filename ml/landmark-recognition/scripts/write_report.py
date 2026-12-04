"""Assembles report/REPORT.md from report/DATASET.md, report/metrics.json and checkpoints/*.json."""

from __future__ import annotations

import json

from common import CHECKPOINTS, CLASSES, REPORT


def pct(x: float) -> str:
  return f"{100 * x:.1f}%"


def main() -> None:
  m = json.loads((REPORT / "metrics.json").read_text())
  coreml = json.loads((CHECKPOINTS / "coreml.json").read_text())
  plots = json.loads((CHECKPOINTS / "plots.json").read_text())
  dataset = (REPORT / "DATASET.md").read_text().split("\n", 1)[1].strip()
  t = m["threshold"]

  out = ["# Landmark classifier report", "",
         "On-device classifier for the Photo Challenge: `petra`, `qusayr-amra`, `qasr-kharana` or `other`. "
         "All numbers below are on the held-out **test** split unless marked otherwise; nothing on this page was "
         "used to train, select the backbone, calibrate or pick the threshold (those used train/val only).", "",
         "## Dataset", "", dataset.replace("\n## ", "\n### "), "",
         "## Model selection (validation)", "",
         "| backbone | params | best epoch | val macro-F1 | val loss |", "|---|---:|---:|---:|---:|"]
  for c in m["selection"]["candidates"]:
    out.append(f"| {c['backbone']} | {c['params'] / 1e6:.2f} M | {c['best_epoch']} | {c['best_val_macro_f1']:.3f} | {c['best_val_loss']:.3f} |")
  out += ["", f"Chosen: **{m['backbone']}** (best validation macro-F1; within 0.5 points the smaller model wins).", "",
          f"![training curves]({plots['training']})", "",
          "## Test metrics", "",
          "| metric | value |", "|---|---:|",
          f"| images | {m['test_images']} |",
          f"| accuracy | {pct(m['accuracy'])} |",
          f"| balanced accuracy | {pct(m['balanced_accuracy'])} |",
          f"| top-2 accuracy | {pct(m['top2_accuracy'])} |",
          f"| macro precision / recall / F1 | {m['macro']['precision']:.3f} / {m['macro']['recall']:.3f} / {m['macro']['f1']:.3f} |",
          f"| weighted precision / recall / F1 | {m['weighted']['precision']:.3f} / {m['weighted']['recall']:.3f} / {m['weighted']['f1']:.3f} |",
          f"| macro / weighted ROC-AUC (OvR) | {m['macro']['roc_auc']:.3f} / {m['weighted']['roc_auc']:.3f} |",
          f"| macro / weighted average precision | {m['macro']['average_precision']:.3f} / {m['weighted']['average_precision']:.3f} |",
          f"| log loss (calibrated / raw) | {m['log_loss']:.3f} / {m['log_loss_uncalibrated']:.3f} |",
          f"| ECE, 10 bins (calibrated / raw) | {m['calibration']['ece']:.3f} / {m['calibration']['ece_uncalibrated']:.3f} |",
          f"| temperature (fit on val) | {m['calibration']['temperature']:.3f} |", "",
          "### Per class", "",
          "| class | precision | recall | F1 | ROC-AUC | AP | support |", "|---|---:|---:|---:|---:|---:|---:|"]
  for c in CLASSES:
    r = m["per_class"][c]
    out.append(f"| {c} | {r['precision']:.3f} | {r['recall']:.3f} | {r['f1']:.3f} | {r['roc_auc']:.3f} | {r['average_precision']:.3f} | {r['support']} |")
  out += ["", "### Confusion matrix (rows = true, columns = predicted)", "",
          "| | " + " | ".join(CLASSES) + " |", "|---|" + "---:|" * len(CLASSES)]
  for c, row in zip(CLASSES, m["confusion_matrix"]):
    out.append(f"| **{c}** | " + " | ".join(str(v) for v in row) + " |")
  out += ["", f"![confusion matrix]({plots['cm']}) ![normalized]({plots['cm_norm']})", "",
          f"![ROC]({plots['roc']}) ![PR]({plots['pr']})", "",
          f"![reliability]({plots['reliability']})", "",
          "## \"Not sure\" threshold", "",
          f"The app answers **\"This is <place>!\"** only when the top class is a place and its calibrated "
          f"probability is at least **{t['value']:.2f}**; below that it says \"not sure, try another angle\". "
          f"The threshold is the lowest value whose *validation* place-claim precision reaches "
          f"{pct(t['target_place_claim_precision'])} (keeps coverage as high as possible). It ships in the model "
          "metadata (`confidenceThreshold`), so the app and the model never drift apart.", "",
          "| | threshold | place-claim precision | place photos confirmed | coverage (all photos) | false place claims on `other` |",
          "|---|---:|---:|---:|---:|---:|"]
  for label, s in (("validation", t["validation"]), ("test", t["test"]), ("test at 0.50", t["test_at_0.5"])):
    out.append(f"| {label} | {s['threshold']:.2f} | {pct(s['place_claim_precision'])} | {pct(s['place_recall'])} | "
               f"{pct(s['coverage'])} | {s['other_false_claims']} |")
  out += ["", f"![threshold]({plots['threshold']})", ""]
  if plots.get("misclassified"):
    out += ["## Misclassified test images", "", f"![misclassified]({plots['misclassified']})", ""]
  out += ["## Core ML export", "",
          f"- `Dalil/Resources/ML/{coreml['package']}`: {coreml['size_mb']} MB, {coreml['precision']} weights, ML program, iOS 17+.",
          "- Input `image` (RGB 224x224; ImageNet normalisation is inside the model). Outputs "
          f"`{coreml['outputs'][0]}` and `{coreml['outputs'][1]}` keyed by {', '.join('`' + l + '`' for l in coreml['labels'])}.",
          f"- Parity on {coreml['parity_images']} test images (Core ML fp16 vs PyTorch fp32, same 224 px centre crop): "
          f"top-1 agreement {pct(coreml['top1_agreement'])}, max |Δp| {coreml['max_abs_prob_diff']:.4f}, "
          f"mean |Δp| {coreml['mean_abs_prob_diff']:.4f}.", ""]
  out += ["## Limitations and next steps", "",
          "- **Small test set** (about 40-75 images per place): per-class numbers carry several points of "
          "uncertainty. Commons has only ~300-400 usable photos of each castle.",
          "- **Domain gap**: Commons photos are mostly well-composed shots by enthusiasts; real users send selfies, "
          "night shots, partial views and blurry phone photos. Collect consented in-app photos (with the label the "
          "user confirmed) and fine-tune on them.",
          "- **Petra vs. sandstone landscapes**: most `other` -> `petra` errors are canyons and cliffs (Wadi Rum, "
          "Little Petra, the Siq-like gorges) because Petra's class also contains landscape views. More Wadi Rum / "
          "Dana / Little Petra negatives, or restricting Petra to monuments, would help.",
          "- **Leakage control is approximate**: perceptual hashes and same-author-same-hour grouping catch "
          "near-duplicates and bursts, not every photo of the same visit; the grouping by hour (not day) keeps the "
          "splits usable but is less strict.",
          "- **Manual check**: every Qasr Kharana and Qusayr Amra image and 3 of 12 Petra contact sheets were "
          "checked by eye (`exclusions.txt`); `other` was only filtered automatically.",
          "- **Single crop**: the app classifies one centre crop; averaging a few crops (or the full image with "
          "`scaleToFit`) would help with off-centre landmarks at little cost.",
          "- **Open set**: a photo of a place outside the training distribution can still get a confident "
          "answer; the `other` class and the threshold reduce but do not remove this.", ""]
  (REPORT / "REPORT.md").write_text("\n".join(out))
  print("wrote", REPORT / "REPORT.md")


if __name__ == "__main__":
  main()
