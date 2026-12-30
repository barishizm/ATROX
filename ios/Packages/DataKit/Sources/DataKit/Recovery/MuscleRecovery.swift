import Foundation

// How rested each muscle is, worked out from the logged sets (docs/ANTRENMAN-MANTIGI.md, "Toparlanma"). An estimate from
// published averages, not a measurement; it is never stored, so every device and every edit of the history agrees.

/// What one workout asked of each muscle: weighted sets (`MuscleVolume`), a hard set counted for more than an easy one.
public struct MuscleLoad: Sendable, Equatable {
    public var date: Date
    public var sets: [String: Double]

    public init(date: Date, sets: [String: Double]) {
        self.date = date
        self.sets = sets
    }
}

public struct MuscleRecovery: Sendable, Equatable {
    public enum State: String, Sendable, CaseIterable {
        case ready
        /// Ready within half a day.
        case nearly
        case resting
    }

    /// When the muscle was last trained enough to need rest.
    public var trainedAt: Date
    public var readyAt: Date
    /// The longest rest this muscle can be given; the share below is measured against it.
    public var longestRest: TimeInterval

    public init(trainedAt: Date, readyAt: Date, longestRest: TimeInterval) {
        self.trainedAt = trainedAt
        self.readyAt = readyAt
        self.longestRest = longestRest
    }

    public func remaining(at now: Date) -> TimeInterval { max(readyAt.timeIntervalSince(now), 0) }

    /// 0 right after the hardest workout, 1 when ready. Falls and rises with the hours that are left, nothing else.
    public func share(at now: Date) -> Double {
        guard longestRest > 0 else { return 1 }
        return min(max(1 - remaining(at: now) / longestRest, 0), 1)
    }

    /// The share in whole per cent; 100 only for a muscle that is ready.
    public func percent(at now: Date) -> Int {
        state(at: now) == .ready ? 100 : min(Int((share(at: now) * 100).rounded()), 99)
    }

    public func state(at now: Date) -> State {
        let left = remaining(at: now)
        if left <= 0 { return .ready }
        return left <= RecoveryModel.nearly ? .nearly : .resting
    }
}

public enum RecoveryModel {
    /// Hours of rest a muscle needs after very many sets. Trained men had their strength back after 48 to 72 hours when legs
    /// were trained to failure, and after 24 to 48 hours when a few repetitions were left.
    static let ceilingHours = 72.0
    /// Sets after which about two thirds of the ceiling are reached: more sets add less and less.
    static let setsScale = 4.0
    /// Large lower-body muscles take longer.
    static let lowerBodyFactor = 1.2
    static let lowerBody: Set<String> = ["quadriceps", "hamstrings", "glutes", "adductors", "lower_back"]
    /// How much of the rest still open is added when a muscle is trained again before it is ready.
    static let carried = 0.5
    static let nearly: TimeInterval = 12 * 3600
    /// A few indirect sets do not send a muscle to rest.
    static let smallestLoad = 1.0
    /// Older workouts cannot matter any more.
    public static let window: TimeInterval = 10 * 86_400

    static func longestRest(of muscle: String) -> TimeInterval { ceilingHours * (lowerBody.contains(muscle) ? lowerBodyFactor : 1) * 3600 }

    /// Rest after `sets` weighted sets of a rested muscle.
    static func rest(after sets: Double, of muscle: String) -> TimeInterval {
        guard sets >= smallestLoad else { return 0 }
        return longestRest(of: muscle) * (1 - exp(-sets / setsScale))
    }

    /// How much a set counts for: close to failure more, far from it less. Unknown effort counts as an ordinary set.
    public static func effort(rpe: Double?, rir: Int?) -> Double {
        guard let effort = rpe ?? rir.map({ 10 - Double($0) }) else { return 1 }
        if effort >= 9 { return 1.25 }
        return effort <= 6 ? 0.7 : 1
    }

    /// The muscles that were trained within the window. A muscle that is missing has had all the rest it needs.
    public static func recovery(after loads: [MuscleLoad], now: Date) -> [String: MuscleRecovery] {
        var result: [String: MuscleRecovery] = [:]
        for load in loads.sorted(by: { $0.date < $1.date }) where load.date <= now && now.timeIntervalSince(load.date) <= window {
            for (muscle, sets) in load.sets {
                let fresh = rest(after: sets, of: muscle)
                guard fresh > 0 else { continue }
                let longest = longestRest(of: muscle)
                let open = result[muscle]?.remaining(at: load.date) ?? 0
                // Never sooner than it already was, never longer than the longest rest.
                let needed = min(max(fresh + open * carried, open), longest)
                result[muscle] = MuscleRecovery(trainedAt: load.date, readyAt: load.date.addingTimeInterval(needed), longestRest: longest)
            }
        }
        return result
    }
}

/// Every muscle's rest at one moment, and what that means for a program day.
public struct RecoveryReport: Sendable, Equatable {
    public var muscles: [String: MuscleRecovery]
    /// False until a workout was logged: then nothing can be said, and nothing is.
    public var hasTraining: Bool

    public static let empty = RecoveryReport(muscles: [:], hasTraining: false)

    public init(muscles: [String: MuscleRecovery], hasTraining: Bool) {
        self.muscles = muscles
        self.hasTraining = hasTraining
    }

    public func state(of muscle: String, at now: Date) -> MuscleRecovery.State { muscles[muscle]?.state(at: now) ?? .ready }

    /// The muscles that still rest, the longest rest first.
    public func resting(at now: Date) -> [String] {
        muscles.filter { $0.value.state(at: now) != .ready }
            .sorted { ($0.value.readyAt, $1.key) > ($1.value.readyAt, $0.key) }
            .map(\.key)
    }

    /// The muscles trained lately that are ready again, the one that has waited longest first.
    public func rested(at now: Date) -> [String] {
        muscles.filter { $0.value.state(at: now) == .ready }
            .sorted { ($0.value.trainedAt, $0.key) < ($1.value.trainedAt, $1.key) }
            .map(\.key)
    }

    /// Of the muscles a day mainly trains, those that are clearly not ready (`nearly` ones are fine to train).
    public func tired(among muscles: Set<String>, at now: Date) -> [String] {
        resting(at: now).filter { muscles.contains($0) && state(of: $0, at: now) == .resting }
    }

    /// When the last of the named muscles is ready; nil when all are.
    public func readyAt(_ names: [String], now: Date) -> Date? {
        names.compactMap { muscles[$0]?.readyAt }.filter { $0 > now }.max()
    }
}

public extension RecoveryReport {
    /// The muscles a program day mainly trains: at least two sets as the primary muscle.
    static func mainMuscles(of day: [(exerciseId: String, sets: Int)], roles: [String: MuscleRoles]) -> Set<String> {
        var sets: [String: Int] = [:]
        for exercise in day { for muscle in Set(roles[exercise.exerciseId]?.primary ?? []) { sets[muscle, default: 0] += exercise.sets } }
        return Set(sets.filter { $0.value >= 2 }.keys)
    }
}
