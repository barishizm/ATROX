# ios/Widgets/

The WidgetKit extension `ATROXWidgets`: Home Screen and Lock Screen widgets, the workout Live Activity with Dynamic Island, and a control.

| Path | Contents |
|---|---|
| `Sources/ATROXWidgetsBundle.swift` | Entry point |
| `Sources/ATROXWidgets.swift` | The widgets |
| `Sources/SnapshotProvider.swift` | Timeline provider shared by the widgets |
| `Sources/WorkoutLiveActivity.swift` | Live Activity: Lock Screen, compact, minimal and expanded |
| `Sources/StartWorkoutControl.swift` | "Start workout" for Control Center and the Action button |
| `Resources/` | String Catalog (English and Turkish), privacy manifest, `Widgets.xcassets` |

Widgets never open the database. The app writes a small JSON snapshot (`WidgetSnapshot`) into the app group and the widgets read it.
The snapshot, the activity attributes and the App Intents live in `../Shared/`, which is compiled into both targets.

The pictures in `Widgets.xcassets` are small copies of the app's artwork, because a widget has little memory. Make them again with
`python3 tools/widgets/build_assets.py`.

Checks made by hand are listed in [`docs/TEST-NOTLARI.md`](../../docs/TEST-NOTLARI.md).
