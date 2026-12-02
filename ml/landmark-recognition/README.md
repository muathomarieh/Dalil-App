# Landmark recognition (Photo Challenge model)

On-device image classifier behind the place Photo Challenge. Given a photo it answers `petra`,
`qusayr-amra`, `qasr-kharana` or `other` (none of them) with a calibrated confidence. The app
(`CoreMLLandmarkRecognitionService`) runs it through Vision, with no network calls.

Results: [`report/REPORT.md`](report/REPORT.md) (all test metrics and plots). Dataset details:
[`report/DATASET.md`](report/DATASET.md). Every image and its license: [`manifest.csv`](manifest.csv).

## Rebuild

```bash
cd ml/landmark-recognition
make            # venv -> dataset -> train -> evaluate -> export -> report
```

Or one step at a time: `make dataset`, `make train`, `make evaluate`, `make export`, `make report`.

- Needs Python 3.12 (`brew install python@3.12`); PyTorch has no wheels for the system 3.14 yet.
  `make venv` creates `.venv` from `requirements.txt` (pinned versions).
- Training uses Apple MPS when available (about 6-11 s per epoch on an M4 Pro; both backbones train in about 6 minutes).
- `make dataset` is polite to Wikimedia: serial requests, 6.5 s between API calls, 1 s between
  thumbnail downloads, honouring `Retry-After`. A first run takes about 1.5 hours; the metadata
  cache (`data/cache/`) and images (`data/images/`) make later runs offline and fast
  (`python scripts/build_dataset.py --offline`).
- Not committed: `data/`, `.venv/`, `checkpoints/`. Committed: scripts, `sources.json`,
  `exclusions.txt`, `manifest.csv`, `report/` and the model at
  `Dalil/Resources/ML/LandmarkClassifier.mlpackage` (the app target is a synchronized folder,
  so Xcode compiles it into the bundle as `LandmarkClassifier.mlmodelc`).

## Pipeline

1. **Dataset** (`scripts/build_dataset.py`, `sources.json`): Wikimedia Commons categories per class,
   including hard negatives for `other` (the other Umayyad desert castles, Jerash, Amman Citadel,
   Wadi Rum, Little Petra, Umm el-Jimal, Ajloun) and everyday scenes. Keeps only CC0, public domain,
   CC BY and CC BY-SA JPEG photos; drops maps, plans, drawings, scans, artwork reproductions, text,
   logos, panoramas, small and black-and-white/historical images; `exclusions.txt` lists files
   removed after a visual check. Exact and near duplicates are removed by perceptual hash, and a
   seeded stratified 70/15/15 split keeps each leakage group (near-duplicates within 12 bits, or same
   author + same day + same class) in one split. Images are stored at 768 px.
2. **Training** (`scripts/train.py`): ImageNet-pretrained MobileNetV3-Large and EfficientNet-B0
   (torchvision), all layers fine-tuned with AdamW (10x LR on the head), one warm-up epoch then cosine
   decay, class-weighted label-smoothed cross-entropy, augmentations for tourist photos (random
   crops, flips, small rotations and perspective, colour jitter, blur, erasing). Early stopping on
   validation macro-F1; the better backbone on validation wins (the smaller one on a near tie).
3. **Evaluation** (`scripts/evaluate.py`): temperature scaling and the "not sure" threshold are fit
   on validation; the test split is used once for the report.
4. **Export** (`scripts/export_coreml.py`): Core ML ML program, fp16, image input with ImageNet
   normalisation and the temperature folded in, classifier labels = app place slugs,
   `confidenceThreshold` in the model metadata. Checks Core ML against PyTorch on test images.
   (The app path was also checked once by hand: 12 test images through `CoreMLLandmarkRecognitionService`
   on the iOS simulator gave the same labels as PyTorch, confidences within 0.01.)

## Use in the app

`LandmarkRecognitionServiceProtocol.recognize(imageData:)` returns a `LandmarkPrediction`
(`placeSlug`, `confidence`, `threshold`). `PhotoChallengeViewModel` says "This is <place>!" when the
top answer is the current place and `confidence >= threshold`, "doesn't look like <place>" when the
model is confident about something else, and "not sure" below the threshold.

To add a place: add its Commons categories to `sources.json` as a new class, add the class to
`CLASSES`/`APP_LABELS` in `scripts/common.py`, rebuild, and add its slug to
`CoreMLLandmarkRecognitionService.supportedPlaceSlugs`.
