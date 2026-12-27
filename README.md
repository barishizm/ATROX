# ATROX

An iOS workout tracker that tells you how strong you are compared with people like you.

- **Strength Score:** our own model gives every lift a score from 0 to 100, a percentile among gym lifters of the same sex, age and
  body weight. Muscle group scores, an overall score, rate of progress and imbalances are built on it. Everything is computed on the device.
- **Workout tracking:** offline first, with fast set entry, rest timer, Live Activity, plate and warm-up suggestions, programs, records
  and history. Imports from Strong and Hevy.
- **AI Coach:** reads your training through server-side tools and proposes changes; nothing is applied without your tap. It runs on DeepSeek
  through our own Edge Function, and only after consent.
- **Nutrition:** food diary, calorie and macro targets, barcode scanning, recipes, water and fasting. Photo and text analysis are optional and
  need a consent of their own.
- **Friends (optional):** follow people, with private profiles by default.

Turkish and English. iOS 26 or later. Works without an account; the coach, food analysis and friends need one.

## Status

Preparing the first public beta on TestFlight. The app is not on the App Store yet. What is left before release is in
[`docs/YAYIN-KONTROL.md`](docs/YAYIN-KONTROL.md) and [`docs/BLOCKED.md`](docs/BLOCKED.md); progress by step is in
[`docs/ILERLEME.md`](docs/ILERLEME.md).

## Repository

| Folder | Contents |
|---|---|
| [`ios/`](ios/README.md) | The app, its widgets and four local Swift packages (XcodeGen project) |
| [`ml/`](ml/README.md) | Training pipeline of the Strength Score model (Python, uv) |
| [`supabase/`](supabase/README.md) | Database migrations, row level security, Edge Functions, tests |
| [`web/`](web/README.md) | Static site at [atrox.online](https://atrox.online): home page, legal pages, invite links |
| [`tools/`](tools/README.md) | Exercise catalogue, artwork, store pictures and repository checks |
| [`docs/`](docs/README.md) | Decisions, architecture, design system and release notes (mostly Turkish) |

## Getting started

You need macOS with Xcode 27 and, from Homebrew, `xcodegen`, `swiftlint` and `swiftformat`. Work outside `ios/` also needs `uv`, `deno`
or the `supabase` CLI (with Docker).

```bash
cd ios
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # then fill in your own values
xcodegen generate
open ATROX.xcodeproj
```

Choose the `ATROX` scheme and an iPhone simulator. Accounts and keys, and where each one is stored, are described in
[`docs/KURULUM.md`](docs/KURULUM.md). Secrets never enter the repository: `Secrets.xcconfig` and `.env*` are ignored by Git, and server
keys live only in Edge Function secrets.

## Tests

GitHub Actions runs the tests:

| Workflow | Covers |
|---|---|
| [`core.yml`](.github/workflows/core.yml) | Secret scan, web security headers, StrengthKit on Linux, ML pipeline, Edge Functions, database and RLS |
| [`ios.yml`](.github/workflows/ios.yml) | SwiftLint, localization, privacy manifest and recipe checks, package tests, app unit and UI tests (pull requests only) |

The commands behind each job are in the README of the folder it covers.

## Technology

Swift 6 · SwiftUI · SwiftData · StoreKit 2 · HealthKit · ActivityKit · WidgetKit · Supabase (Postgres, Auth, Edge Functions, Storage) ·
Deno · Python (Polars, PyTorch, LightGBM, Optuna)

## Contributing

Bug reports, ideas and pull requests are welcome. Start with [`CONTRIBUTING.md`](CONTRIBUTING.md) and the
[Code of Conduct](CODE_OF_CONDUCT.md). For help with the app, see [`SUPPORT.md`](SUPPORT.md).

## Security and privacy

Please report vulnerabilities privately, as described in [`SECURITY.md`](SECURITY.md), and not in an issue. What the app collects, why, and
who receives it is in the [privacy policy](https://atrox.online/privacy); the terms of use are at
[atrox.online/terms](https://atrox.online/terms).

## Licence

[PolyForm Noncommercial License 1.0.0](LICENSE). You may read, use, change and share the code for noncommercial purposes. Companies and
anyone else who wants to use it commercially need permission first: hello@atrox.online. This makes ATROX source-available, not open source
in the strict sense.

Versions up to commit [`9e02e3e2`](https://github.com/barishizm/ATROX/tree/9e02e3e260c13e8e2c7d0ca6fe49ce4b861b634b) were published under the GNU General Public License v3.0
and stay available under it. The licence does not cover the ATROX name, logo and mascot as brands.

Third-party libraries, data and artwork keep their own licences; they are listed in
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
