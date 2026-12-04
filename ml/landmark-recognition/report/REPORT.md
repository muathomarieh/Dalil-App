# Landmark classifier report

On-device classifier for the Photo Challenge: `petra`, `qusayr-amra`, `qasr-kharana` or `other`. All numbers below are on the held-out **test** split unless marked otherwise; nothing on this page was used to train, select the backbone, calibrate or pick the threshold (those used train/val only).

## Dataset

Built by `scripts/build_dataset.py` (seed 42) from Wikimedia Commons. 2171 images after filtering.

| class | train | val | test | total | share |
|---|---:|---:|---:|---:|---:|
| other | 725 | 145 | 145 | 1015 | 46.8% |
| petra | 379 | 76 | 75 | 530 | 24.4% |
| qasr_kharana | 183 | 41 | 40 | 264 | 12.2% |
| qusayr_amra | 259 | 51 | 52 | 362 | 16.7% |
| **all** | 1546 | 313 | 312 | 2171 | 100% |

### `other` by source group

| group | images |
|---|---:|
| jordan sites | 456 |
| desert castles | 360 |
| everyday | 199 |

### Licenses

| license | images |
|---|---:|
| CC BY-SA | 1820 |
| CC BY | 303 |
| Public domain | 30 |
| CC0 | 18 |

Exact licenses:

- CC BY-SA 4.0: 1184
- CC BY-SA 3.0: 498
- CC BY 2.0: 197
- CC BY-SA 2.0: 133
- CC BY 3.0: 66
- Public domain: 30
- CC BY 3.0 de: 20
- CC BY 4.0: 18
- CC0: 18
- CC BY 2.5: 2
- CC BY-SA 2.5: 2
- CC BY-SA 2.0 fr: 1
- CC BY-SA 3.0 nl: 1
- CC BY-SA 3.0 igo: 1

### Filtering

Metadata filters (files skipped before download):

- not a plain photo (keyword): 921
- not a JPEG photo: 392
- too small: 368
- panorama/strip: 154
- license: 81
- manual exclusion (visual check): 65
- in two classes: 29

Selected for download (after per-source caps): 2249; downloaded: 2201 (the rest were throttled thumbnail renders of very large originals, skipped).

Image filters:

- grayscale/historical: 24
- exact/near duplicate: 6

Leakage control: images whose perceptual hashes are within 12 bits, and images of the same class by the same author within the same hour (EXIF capture time), share a `leak_group`; a group is never split across train/val/test.

## Model selection (validation)

| backbone | params | best epoch | val macro-F1 | val loss |
|---|---:|---:|---:|---:|
| mobilenet_v3_large | 4.21 M | 15 | 0.947 | 0.281 |
| efficientnet_b0 | 4.01 M | 15 | 0.925 | 0.306 |

Chosen: **mobilenet_v3_large** (best validation macro-F1; within 0.5 points the smaller model wins).

![training curves](training_curves.png)

## Test metrics

| metric | value |
|---|---:|
| images | 312 |
| accuracy | 93.9% |
| balanced accuracy | 93.5% |
| top-2 accuracy | 98.1% |
| macro precision / recall / F1 | 0.948 / 0.935 / 0.941 |
| weighted precision / recall / F1 | 0.940 / 0.939 / 0.939 |
| macro / weighted ROC-AUC (OvR) | 0.991 / 0.989 |
| macro / weighted average precision | 0.975 / 0.973 |
| log loss (calibrated / raw) | 0.222 / 0.273 |
| ECE, 10 bins (calibrated / raw) | 0.029 / 0.105 |
| temperature (fit on val) | 0.516 |

### Per class

| class | precision | recall | F1 | ROC-AUC | AP | support |
|---|---:|---:|---:|---:|---:|---:|
| other | 0.938 | 0.945 | 0.942 | 0.983 | 0.975 | 145 |
| petra | 0.909 | 0.933 | 0.921 | 0.990 | 0.952 | 75 |
| qasr_kharana | 1.000 | 0.900 | 0.947 | 0.992 | 0.979 | 40 |
| qusayr_amra | 0.943 | 0.962 | 0.952 | 0.999 | 0.995 | 52 |

### Confusion matrix (rows = true, columns = predicted)

| | other | petra | qasr_kharana | qusayr_amra |
|---|---:|---:|---:|---:|
| **other** | 137 | 7 | 0 | 1 |
| **petra** | 5 | 70 | 0 | 0 |
| **qasr_kharana** | 2 | 0 | 36 | 2 |
| **qusayr_amra** | 2 | 0 | 0 | 50 |

![confusion matrix](confusion_matrix.png) ![normalized](confusion_matrix_normalized.png)

![ROC](roc_curves.png) ![PR](pr_curves.png)

![reliability](reliability_diagram.png)

## "Not sure" threshold

The app answers **"This is <place>!"** only when the top class is a place and its calibrated probability is at least **0.72**; below that it says "not sure, try another angle". The threshold is the lowest value whose *validation* place-claim precision reaches 95.0% (keeps coverage as high as possible). It ships in the model metadata (`confidenceThreshold`), so the app and the model never drift apart.

| | threshold | place-claim precision | place photos confirmed | coverage (all photos) | false place claims on `other` |
|---|---:|---:|---:|---:|---:|
| validation | 0.72 | 95.5% | 89.3% | 94.6% | 5 |
| test | 0.72 | 96.3% | 92.8% | 97.1% | 6 |
| test at 0.50 | 0.50 | 94.5% | 93.4% | 99.4% | 8 |

![threshold](threshold_tradeoff.png)

## Misclassified test images

![misclassified](misclassified.png)

## Core ML export

- `Dalil/Resources/ML/LandmarkClassifier.mlpackage`: 8.53 MB, float16 weights, ML program, iOS 17+.
- Input `image` (RGB 224x224; ImageNet normalisation is inside the model). Outputs `classLabel` and `classLabel_probs` keyed by `other`, `petra`, `qasr-kharana`, `qusayr-amra`.
- Parity on 120 test images (Core ML fp16 vs PyTorch fp32, same 224 px centre crop): top-1 agreement 100.0%, max |Δp| 0.0377, mean |Δp| 0.0023.

## Limitations and next steps

- **Small test set** (about 40-75 images per place): per-class numbers carry several points of uncertainty. Commons has only ~300-400 usable photos of each castle.
- **Domain gap**: Commons photos are mostly well-composed shots by enthusiasts; real users send selfies, night shots, partial views and blurry phone photos. Collect consented in-app photos (with the label the user confirmed) and fine-tune on them.
- **Petra vs. sandstone landscapes**: most `other` -> `petra` errors are canyons and cliffs (Wadi Rum, Little Petra, the Siq-like gorges) because Petra's class also contains landscape views. More Wadi Rum / Dana / Little Petra negatives, or restricting Petra to monuments, would help.
- **Leakage control is approximate**: perceptual hashes and same-author-same-hour grouping catch near-duplicates and bursts, not every photo of the same visit; the grouping by hour (not day) keeps the splits usable but is less strict.
- **Manual check**: every Qasr Kharana and Qusayr Amra image and 3 of 12 Petra contact sheets were checked by eye (`exclusions.txt`); `other` was only filtered automatically.
- **Single crop**: the app classifies one centre crop; averaging a few crops (or the full image with `scaleToFit`) would help with off-centre landmarks at little cost.
- **Open set**: a photo of a place outside the training distribution can still get a confident answer; the `other` class and the threshold reduce but do not remove this.
