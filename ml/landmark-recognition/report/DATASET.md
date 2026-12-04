# Dataset

Built by `scripts/build_dataset.py` (seed 42) from Wikimedia Commons. 2171 images after filtering.

| class | train | val | test | total | share |
|---|---:|---:|---:|---:|---:|
| other | 725 | 145 | 145 | 1015 | 46.8% |
| petra | 379 | 76 | 75 | 530 | 24.4% |
| qasr_kharana | 183 | 41 | 40 | 264 | 12.2% |
| qusayr_amra | 259 | 51 | 52 | 362 | 16.7% |
| **all** | 1546 | 313 | 312 | 2171 | 100% |

## `other` by source group

| group | images |
|---|---:|
| jordan sites | 456 |
| desert castles | 360 |
| everyday | 199 |

## Licenses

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

## Filtering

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
