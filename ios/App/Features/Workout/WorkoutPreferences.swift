import DataKit
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Settings of the workout screen, stored in `UserDefaults` (`@AppStorage` in views).
enum WorkoutPreferences {
    static let showRirKey = "workout.showRir"
    static let keepAwakeKey = "workout.keepAwake"
    static let restAutoStartKey = "workout.rest.autoStart"
    /// Rest after a heavy set of an exercise whose program names no time.
    static let restSecondsKey = "workout.rest.seconds"
    static let restChoices = [60, 75, 90, 105, 120, 150, 180, 210, 240, 300]
    static let liveActivityKey = "workout.liveActivity"

    /// RIR picker is on by default; the user can turn it off in Settings.
    static func showsRir(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: showRirKey) as? Bool ?? true
    }

    /// The rest timer starts by itself after each completed set; on by default.
    static func autoStartsRest(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: restAutoStartKey) as? Bool ?? true
    }

    static func restSeconds(_ defaults: UserDefaults = .standard) -> Int {
        defaults.object(forKey: restSecondsKey) as? Int ?? RestDefaults.compoundSeconds
    }

    /// The workout Live Activity / Dynamic Island is on by default; the user can turn it off in Settings.
    static func showsLiveActivity(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: liveActivityKey) as? Bool ?? true
    }

    @MainActor
    static func setIdleTimerDisabled(_ disabled: Bool) {
        #if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = disabled
        #endif
    }
}
