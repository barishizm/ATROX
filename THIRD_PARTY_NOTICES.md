# Third-party notices

ATROX itself is under the [PolyForm Noncommercial License 1.0.0](LICENSE). The work of others listed here keeps its own licence, and the noncommercial limit does not apply to it. The linked
files hold the exact sources, versions and, where required, the full notices.

## Included in this repository

| Work | Used for | Licence | Details |
|---|---|---|---|
| [BodyParts3D](https://dbarchive.biosciencedbc.jp/en/bodyparts3d/lic.html), © The Database Center for Life Science | Anatomy figure (modified and rendered) | CC BY 4.0 | [`tools/anatomy/README.md`](tools/anatomy/README.md) |
| [react-native-body-highlighter](https://github.com/HichamELBSI/react-native-body-highlighter), © 2022 ELABBASSI Hicham | Muscle map paths | MIT | [`tools/musclemap/SOURCES.md`](tools/musclemap/SOURCES.md) |
| [free-exercise-db](https://github.com/yuhonas/free-exercise-db) | Exercise catalogue and pictures | Unlicense (public domain) | [`tools/catalog/SOURCES.md`](tools/catalog/SOURCES.md) |
| [OpenPowerlifting](https://www.openpowerlifting.org) | Training data of the Strength Score model | Public domain | [`ml/data/SOURCES.md`](ml/data/SOURCES.md) |
| [GymStreak, "How lifters train"](https://www.gymstreak.com/research/how-lifters-train/b5_strength_standards.csv) | Strength standards in the calibration of the Strength Score (1RM estimates converted to our own formula) | CC BY 4.0 | [`ml/data/GYM_APPS.md`](ml/data/GYM_APPS.md) |
| [Gravitus strength standards](https://gravitus.com/strength-standards/) | Strength standards in the calibration of the Strength Score | Used with attribution | [`ml/data/GYM_APPS.md`](ml/data/GYM_APPS.md) |
| [Archivo](https://github.com/Omnibus-Type/Archivo) | Website font | SIL Open Font License 1.1 | [`web/fonts/ARCHIVO-OFL.txt`](web/fonts/ARCHIVO-OFL.txt) |
| "lilac-meadow-landing", © Kedhareswer Naidu | Layout patterns of the website | MIT | [`web/THIRD_PARTY_NOTICES.md`](web/THIRD_PARTY_NOTICES.md) |

The Strength Score uses data from the OpenPowerlifting project, https://www.openpowerlifting.org. A copy of the data is available at
https://gitlab.com/openpowerlifting/opl-data.

## Libraries

Downloaded by the package managers and not stored here.

| Part | Library | Licence |
|---|---|---|
| App | [supabase-swift](https://github.com/supabase/supabase-swift) | MIT |
| App | [GoogleSignIn-iOS](https://github.com/google/GoogleSignIn-iOS) | Apache-2.0 |
| App | [TelemetryDeck SwiftSDK](https://github.com/TelemetryDeck/SwiftSDK) | MIT |
| App | [DGCharts](https://github.com/ChartsOrg/Charts) | Apache-2.0 |
| Edge Functions | [supabase-js](https://github.com/supabase/supabase-js), [Zod](https://github.com/colinhacks/zod) | MIT |
| Model training | [Polars](https://github.com/pola-rs/polars), [DuckDB](https://github.com/duckdb/duckdb), [LightGBM](https://github.com/lightgbm-org/LightGBM), [Optuna](https://github.com/optuna/optuna), [PyYAML](https://github.com/yaml/pyyaml), [jsonschema](https://github.com/python-jsonschema/jsonschema) | MIT |
| Model training | [Apache Arrow](https://github.com/apache/arrow) | Apache-2.0 |
| Model training | [SciPy](https://github.com/scipy/scipy), [coremltools](https://github.com/apple/coremltools) | BSD-3-Clause |
| Model training | [cryptography](https://github.com/pyca/cryptography) | Apache-2.0 or BSD |
| Model training | [NumPy](https://github.com/numpy/numpy), [PyTorch](https://github.com/pytorch/pytorch), [Matplotlib](https://github.com/matplotlib/matplotlib) | See the licence files of each project |

These libraries bring dependencies of their own, under their own licences.

## Data requested while the app runs

Barcode and product searches use [Open Food Facts](https://world.openfoodfacts.org). Its database is available under the
[Open Database License](https://opendatacommons.org/licenses/odbl/1-0/).

## Trademarks

Apple, Google, Supabase, DeepSeek, Strong, Hevy and other names belong to their owners. Naming them does not mean that they endorse ATROX.

Is something missing or wrong? Please [open an issue](https://github.com/barishizm/ATROX/issues/new/choose) or write to hello@atrox.online.
