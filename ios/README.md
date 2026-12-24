# ios/

The iOS app. Swift 6 with strict concurrency, SwiftUI, SwiftData, iOS 26 or later, iPhone only.

| Path | Contents |
|---|---|
| [`App/`](App/README.md) | App target: screens, services and the composition root |
| [`Packages/`](Packages/README.md) | Local packages: `StrengthKit`, `DataKit`, `DesignSystem`, `CoachKit` |
| [`Widgets/`](Widgets/README.md) | Widgets, Live Activity and the Control Center control |
| `Shared/` | Sources compiled into both the app and the widget extension |
| `Tests/` | App unit tests and UI tests |
| `Config/` | Build settings per configuration |
| `StoreKit/` | Local StoreKit configuration for purchases in Debug runs |
| `project.yml` | Project definition. The `.xcodeproj` is generated and not committed |

## Build

```bash
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # once; fill in your own values
xcodegen generate                                            # after adding, moving or removing files
open ATROX.xcodeproj
```

To run on your own device with a free Apple ID, copy `Config/Personal.example.xcconfig` to `Config/Personal.xcconfig`.
Both copies are ignored by Git.

| Configuration | Environment | Bundle ID suffix |
|---|---|---|
| Debug | `local` | `.debug` |
| Staging | `staging` | `.staging` |
| Release | `production` | none |

The app name, base bundle ID, version and build number are set in `Config/Base.xcconfig`.

## Rules

- `@Observable` and `async/await`; no Combine, no `ObservableObject`.
- Every visible text is in a String Catalog, in English and Turkish.
- Scores are computed only in `StrengthKit`.
- Weights are stored in kilograms and lengths in centimetres; conversion happens on display.
- Sizes, colours, type and motion come from `DesignSystem`. See [`docs/DESIGN.md`](../docs/DESIGN.md).

## Tests

[`ios.yml`](../.github/workflows/ios.yml) runs them on pull requests: lint and audits, package tests, app unit tests and the UI tests
split over several simulators. Time budgets run in a step of their own so that other tests do not distort them.

Debug builds take launch arguments that open the app with made-up data, for example `-uitest-fake-auth -debug-open onboarding/result`.
They are defined in `App/Sources/Debug/`.
