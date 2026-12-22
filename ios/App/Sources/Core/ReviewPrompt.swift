import Foundation

/// When to ask for an App Store rating: right after a workout that went well, to someone who has used the app for a
/// while. The system decides whether the dialog appears and shows it at most three times a year; this only makes sure
/// that one of those times is not wasted on a first workout or a bad day.
struct ReviewPrompt {
    static let minimumWorkouts = 8
    static let interval: TimeInterval = 120 * 86_400
    private static let askedKey = "review.lastAsked"

    let defaults: UserDefaults
    let now: Date

    init(defaults: UserDefaults = .device, now: Date = Date()) {
        self.defaults = defaults
        self.now = now
    }

    /// - Parameters:
    ///   - rating: the "How did it feel?" stars, if given.
    func shouldAsk(finishedWorkouts: Int, brokeRecord: Bool, rating: Int?) -> Bool {
        guard finishedWorkouts >= Self.minimumWorkouts, brokeRecord || (rating ?? 0) >= 4, (rating ?? 5) >= 3 else { return false }
        guard let last = defaults.object(forKey: Self.askedKey) as? Date else { return true }
        return now.timeIntervalSince(last) >= Self.interval
    }

    func noteAsked() { defaults.set(now, forKey: Self.askedKey) }
}
