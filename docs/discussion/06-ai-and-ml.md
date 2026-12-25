# 6. AI and machine learning

Dalil uses AI in four places. Two run in the cloud through Dalil's server, and two run entirely on the phone.

| Feature | Where it runs | Model |
|---|---|---|
| AI guide (chat) | Server → OpenAI | `gpt-6-luna` + `text-embedding-3-small` (RAG) |
| Voice guide: wake word and live captions (iPhone) | **On device** | Apple `SpeechAnalyzer` |
| Voice guide: understanding the question (iPhone and Apple Watch) | Server → OpenAI | `gpt-transcribe` |
| Voice guide: speaking | Server → OpenAI | `gpt-realtime-2.1-mini` |
| Place narration | Generated once, stored as MP3 | ElevenLabs text-to-speech |
| Photo challenge | **On device** | Dalil's own Core ML model (MobileNetV3-Large) |

## 1. The AI guide: Retrieval-Augmented Generation (RAG)

**Problem:** a general language model doesn't know Dalil's own guide content and may invent facts.
**Solution:** RAG. Before answering, find the most relevant passages from Dalil's guides and give
them to the model as context.

### Building the knowledge base (offline, `tools/rag/ingest.py`)
1. Read the guide text for each place in Arabic and English (`content/places/<place>/<lang>.md`)
   and the `places` table.
2. Split it by heading into chunks of about 450 tokens with a 60-token overlap.
3. Turn each chunk into a **1536-number vector (embedding)** with `text-embedding-3-small`.
4. Store the chunks in PostgreSQL (`knowledge_chunks`) with a pgvector **HNSW** index.
   A SHA-256 hash of each chunk's text means only new or changed chunks are embedded again (saves cost).

### Answering a question (`ai-chat` server function)
1. Check the user's daily limit and save the question.
2. Embed the question and find the closest chunks by **cosine similarity**: up to 7 chunks, with a
   minimum similarity of 0.2, preferring the current place and the user's language.
3. Send the system prompt, the chunks, the last 10 messages and the question to the OpenAI
   Responses API.
4. **Stream** the answer back to the app as Server-Sent Events, word by word.
5. The model ends its reply with a hidden emotion tag (`<<emotion:happy>>`). The server removes the
   tag from the text and the app's oryx animation shows that emotion.
6. Save the answer and the token usage.

### Prompt rules
Dalil's own information comes first and wins. Questions it doesn't cover are answered from general
knowledge, saying so when unsure and never inventing exact prices or opening hours. Replies use the
question's language, in a short, friendly tour-guide tone.

### Cost and limits
- About 3,600 input and 200 output tokens per question: roughly **$0.0005** per answer (about 2,000 answers per dollar).
- 30 questions per user per day, at most 600 output tokens per reply. The day resets at midnight in Jordan.
- The OpenAI key exists only on the server.

## 2. The voice guide

- **Wake word:** "يا دليل" / "Hey Dalil". A voice-activity detector and a wake-word matcher run on
  the device (`Services/Voice/`).
- **Speech-to-text (iPhone and Apple Watch):** a short WAV recording of the question (30 seconds at most) goes
  to `ai-transcribe` (OpenAI `gpt-transcribe`, with the place names as hints). Dalil does not store it. Limit:
  600 seconds per user per day. It replaced on-device recognition on the iPhone, which misheard quiet speech and
  local names.
- **On the iPhone itself:** Apple's `SpeechAnalyzer` (iOS 26) hears the wake word, shows live captions and is the
  fallback when the server can't be reached.
- **Text-to-speech:** `ai-voice` uses the OpenAI Realtime model as a voice over a WebSocket and streams raw
  audio (PCM, 24 kHz) back while it is generated. Limit: 8,000 characters per user per day (about 8 to 10 minutes).

## 3. Place narration (ElevenLabs)

The descriptions of the three sites were voiced once with ElevenLabs text-to-speech (voice
"Christian" for English, "Hazem" for Arabic). That makes 6 MP3 files of about 1.2 to 1.5 MB each, stored in
Supabase Storage (`place-audio`) and linked from the `places` table. Pre-recording costs nothing per
listen and gives higher quality than real-time speech. The total cost was 3,129 ElevenLabs credits (about $0.63).

## 4. Photo challenge: on-device landmark recognition

The user takes a photo at a site, and the app checks that it really is that place, on the phone and
without internet.

### Task
Image classification into 4 classes: `petra`, `qusayr-amra`, `qasr-kharana`, `other`.

### Dataset (`ml/landmark-recognition`)
- **2,171 images** from Wikimedia Commons, only openly licensed ones (CC0, public domain, CC BY,
  CC BY-SA). Every image and its licence are recorded in `manifest.csv`.
- **Hard negatives** in `other`: similar Jordanian sites (other desert castles, Jerash, Amman Citadel,
  Wadi Rum, Little Petra, Umm el-Jimal, Ajloun) plus everyday scenes. This teaches the model what is *not* the place.
- **Cleaning:** drawings, maps, scans, panoramas, small and black-and-white images were removed, plus a manual visual check.
- **Duplicate and leakage control:** near-duplicates were found with **perceptual hashing**. Similar
  photos, and photos by the same author within the same hour, are kept in the same split, so the
  test set really is unseen.
- **Split:** 70% train / 15% validation / 15% test, stratified and seeded (seed 42).

| Class | Train | Val | Test | Total |
|---|---:|---:|---:|---:|
| other | 725 | 145 | 145 | 1,015 |
| petra | 379 | 76 | 75 | 530 |
| qasr_kharana | 183 | 41 | 40 | 264 |
| qusayr_amra | 259 | 51 | 52 | 362 |

### Training
- **Transfer learning:** ImageNet-pretrained **MobileNetV3-Large** and **EfficientNet-B0** (PyTorch / torchvision), all layers fine-tuned.
- AdamW optimiser (10× learning rate on the new head), one warm-up epoch, cosine learning-rate decay.
- **Class-weighted, label-smoothed cross-entropy** (the classes are imbalanced).
- **Data augmentation** for tourist photos: random crops, flips, small rotations and perspective
  changes, colour jitter, blur, random erasing.
- Early stopping on validation macro-F1. Trained on Apple Silicon (MPS) in about 6 minutes for both backbones.
- **Model selection:** MobileNetV3-Large won (validation macro-F1 0.947 vs 0.925). It has 4.2 M parameters.

### Results on the held-out test set (312 images, never used for training or tuning)

| Metric | Value |
|---|---:|
| Accuracy | **93.9%** |
| Balanced accuracy | 93.5% |
| Top-2 accuracy | 98.1% |
| Macro precision / recall / F1 | 0.948 / 0.935 / **0.941** |
| Macro ROC-AUC (one-vs-rest) | 0.991 |
| Expected Calibration Error (after / before calibration) | **0.029** / 0.105 |

| Class | Precision | Recall | F1 |
|---|---:|---:|---:|
| other | 0.938 | 0.945 | 0.942 |
| petra | 0.909 | 0.933 | 0.921 |
| qasr_kharana | 1.000 | 0.900 | 0.947 |
| qusayr_amra | 0.943 | 0.962 | 0.952 |

### Calibration and the "not sure" answer
- **Temperature scaling** (T = 0.516, fit on validation) makes the confidence numbers honest.
- The app says "This is Petra!" only when the calibrated confidence is at least **0.72**. Otherwise it says
  "not sure, try another angle". The threshold was chosen on validation so that place claims are at least
  95% precise. On the test set they are **96.3%** precise.
- The threshold ships inside the model's metadata, so the app and the model can't disagree.

### Deployment
Exported with coremltools as a Core ML **ML Program** in **16-bit floating point**. Normalisation and
temperature are built into the model. The app runs it through the **Vision** framework
(`CoreMLLandmarkRecognitionService`). Core ML output was checked against PyTorch on the test images.

Full report with plots (confusion matrix, ROC, PR, reliability diagram): [`ml/landmark-recognition/report/REPORT.md`](../../ml/landmark-recognition/report/REPORT.md).

## Responsible AI

- Grounded answers (RAG) reduce invented facts. The model is told not to make up prices or opening hours.
- Per-user daily limits on every paid AI feature, enforced on the server. The setup guide also says to set a monthly budget on the OpenAI project.
- Photos and the wake word are processed on the device. A spoken question is sent only once it is asked, and Dalil does not store the recording.
- Training data uses only openly licensed images, with attribution recorded.
- The classifier can say "not sure" instead of guessing.
