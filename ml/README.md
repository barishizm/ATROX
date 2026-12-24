# ml/

Training pipeline of the Strength Score model. Python 3.12, managed with `uv`. It turns public powerlifting results and published
strength norms into a small signed bundle that the app evaluates on the device.

- Design: [`docs/03-ML-MODEL.md`](../docs/03-ML-MODEL.md)
- Model card with data, results and known limits: [`MODEL_CARD.md`](MODEL_CARD.md)
- Data sources and licences: [`data/SOURCES.md`](data/SOURCES.md)

## Quick start

```bash
cd ml
uv sync          # locked dependencies
make smoke       # short trial run, writes to runs/
make lint
make test
```

On macOS LightGBM needs OpenMP: `brew install libomp`. CI runs `uv run pytest` on Linux ([`core.yml`](../.github/workflows/core.yml)).

## Pipeline

| Command | Result |
|---|---|
| `make data` | Downloads and imports OpenPowerlifting |
| `make eda` | Cohort tables and `reports/eda.md` |
| `make baselines` | Baselines on the shared evaluation |
| `make train-a`, `train-b`, `train-c` | The three candidates: spline LMS, LightGBM quantiles, neural |
| `make tune`, `make bakeoff` | Tuning, then the comparison in `reports/bakeoff.md` |
| `make calibrate` | Calibration from competitors to gym lifters and the general population |
| `make profiles` | Correlation of the main lifts and scores of sample profiles |
| `make export` | Signed bundle, golden vectors and the copy embedded in `StrengthKit` |
| `make retrain` | New bundle from anonymous contributions; written only if it passes the gates |
| `make retrain-synthetic` | The same pipeline with made-up contributions, unsigned |
| `make latent` | Research prototype of a latent factor model |

The shipped model is candidate A, a spline LMS model with the BCPE distribution. `export` and `retrain` sign the bundle with an Ed25519
key that is not in the repository; see [`docs/KURULUM.md`](../docs/KURULUM.md).

## Bundle and parity with Swift

The bundle holds JSON only: `manifest.json`, `params.json`, lookup tables of the main lifts, the exercise taxonomy and a smoke test. The app
reads it in plain Swift; Core ML is not used. Python and Swift are held together by the vectors in `golden/*.json`, which the
`StrengthKit` tests check with a tolerance of 1e-4. After a change to the maths, export again and commit both.

## Layout

| Path | Contents |
|---|---|
| `src/gymml/` | Code: `data`, `models`, `eval`, `tune`, `calibration`, `export`, `retrain`, `research` |
| `configs/` | Run settings |
| `data/` | Calibration anchors, repetition norms and [external validation data](data/external/README.md) |
| `params_draft/` | Fitted parameters that go into the bundle |
| `golden/` | Golden vectors |
| `reports/` | Results of each stage |
| `schemas/` | JSON schemas of the bundle |

Not in Git: the contents of `data/raw`, `data/interim` and `data/processed`, and `runs/`.
