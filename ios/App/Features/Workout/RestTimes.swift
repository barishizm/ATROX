import DataKit
import Foundation

/// The rest a person picked for an exercise that no program plans, per account and only on this device.
struct RestTimes {
    /// What the exercise menu offers.
    static let choices = [30, 45, 60, 75, 90, 105, 120, 150, 180, 210, 240, 300]

    private let defaults: UserDefaults
    private let key: String
    private var seconds: [String: Int]

    init(userId: UUID, defaults: UserDefaults = .device) {
        self.defaults = defaults
        key = "workout.restTimes.\(userId.uuidString)"
        seconds = defaults.dictionary(forKey: key) as? [String: Int] ?? [:]
    }

    subscript(ref: ExerciseRef) -> Int? {
        get { seconds[HistoryContext.id(of: ref)] }
        set {
            seconds[HistoryContext.id(of: ref)] = newValue
            defaults.set(seconds, forKey: key)
        }
    }
}
