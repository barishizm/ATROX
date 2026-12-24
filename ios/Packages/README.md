# ios/Packages/

Local Swift packages, wired into [`project.yml`](../project.yml). They target iOS 26 and macOS 26.

| Package | Responsibility | Depends on |
|---|---|---|
| `StrengthKit` | Score engine and signed model bundle, progress and imbalance analysis, progression rules, records, plates, warm-up | Foundation; must also build on Linux |
| `DataKit` | SwiftData models, repositories, sync, sign-in, catalogue, nutrition, social, import | `StrengthKit`, supabase-swift |
| `DesignSystem` | Design tokens, components, muscle map and anatomy figure | SwiftUI |
| `CoachKit` | AI Coach client: streaming, proposals, consent gate, food analysis, on-device workout comment | Apple frameworks only |

Responsibilities in detail: [`docs/02-MIMARI.md`](../../docs/02-MIMARI.md) §2.1.

## Tests

```bash
swift test --package-path ios/Packages/<Name>
```

`DesignSystem` is the exception: its String Catalog is compiled only by `xcodebuild`, so its tests run on a simulator. In CI, `StrengthKit`
is tested on Linux by `core.yml` and the other three by `ios.yml`.

`StrengthKit` is checked against the Python model with the vectors in [`ml/golden/`](../../ml/golden) (tolerance 1e-4).
