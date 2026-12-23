import DataKit
import Foundation

/// Sets that are held for a time instead of repeated (plank).
enum TimedSets {
    /// Off until the server can keep a time (docs/BLOCKED.md X6). A debug build shows the screens with `-debug-timed-sets`.
    static let isOn: Bool = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-debug-timed-sets") { return true }
        #endif
        return ServerSchema.hasSetDuration
    }()

    /// "0:45", "1:30": the same in every language, and told apart from repetitions at a glance.
    static func text(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
}

extension SetInput {
    /// What was done, without the weight: "8", or "0:45" for a set that was held.
    var workText: String { durationSeconds.map(TimedSets.text) ?? String(reps) }

    /// "80 kg × 8", "× 12", "20 kg × 0:45"; a hold without a weight is the time alone.
    func text(load: (Double) -> String) -> String {
        if weightKg > 0 { return "\(load(weightKg)) × \(workText)" }
        return isTimed ? workText : "× \(workText)"
    }
}
