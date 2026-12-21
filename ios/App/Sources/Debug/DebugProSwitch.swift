#if DEBUG
import Foundation

/// The developer "Pro" switch in Settings: unlocks every Pro feature without a purchase so they can be tried in the
/// simulator, and turns them off again to see the free tier. Saved across launches; compiled out of Staging/Release.
struct DebugProSwitch: Sendable {
    static let key = "Debug.forcePro"

    /// nil uses `UserDefaults.standard`; tests pass their own suite.
    let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    var isOn: Bool {
        get { defaults.bool(forKey: Self.key) }
        nonmutating set { defaults.set(newValue, forKey: Self.key) }
    }
}
#endif
