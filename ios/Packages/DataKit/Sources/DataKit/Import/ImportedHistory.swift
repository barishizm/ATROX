import Foundation

/// Training read from another app's export, before it is matched to the catalogue and stored.
public struct ImportedHistory: Sendable, Equatable {
    public enum Source: String, Sendable { case hevy, strong
        /// This app's own export, in Strong's layout.
        case atrox
    }
    public enum Unit: Sendable, Equatable {
        case kilograms, pounds
        func kilograms(_ value: Double) -> Double {
            let kg = self == .kilograms ? value : value * 0.45359237
            return (kg * 1000).rounded() / 1000
        }
    }

    public struct Exercise: Sendable, Equatable {
        public var name: String
        public var supersetGroup: Int?
        public var notes: String?
        /// Weights in kilograms once the unit is known; as written in the file while `needsUnit`.
        public var sets: [SetInput]
    }

    public struct Workout: Sendable, Equatable {
        public var name: String?
        public var start: Date
        public var end: Date
        public var notes: String?
        public var exercises: [Exercise]
    }

    public var source: Source
    /// Oldest first.
    public var workouts: [Workout]
    /// The file does not say whether its weights are kilograms or pounds; ask, then call `withWeights(in:)`.
    public var needsUnit: Bool
    /// Rows left out: timed or distance work without repetitions, and rows that make no sense.
    public var skippedRows: Int

    public var setCount: Int { workouts.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.sets.count } } }

    /// Names as written in the file, the most used first.
    public var exerciseNames: [String] {
        var counts: [String: Int] = [:]
        for exercise in workouts.flatMap(\.exercises) { counts[exercise.name, default: 0] += exercise.sets.count }
        return counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    public func withWeights(in unit: Unit) -> ImportedHistory {
        guard needsUnit else { return self }
        var copy = self
        copy.needsUnit = false
        for w in copy.workouts.indices {
            for e in copy.workouts[w].exercises.indices {
                for s in copy.workouts[w].exercises[e].sets.indices {
                    copy.workouts[w].exercises[e].sets[s].weightKg = unit.kilograms(copy.workouts[w].exercises[e].sets[s].weightKg)
                }
            }
        }
        return copy
    }
}

public enum ImportError: Error, Equatable {
    /// Not a workout export of an app we can read.
    case unknownFormat
    /// The right format without a single set in it.
    case empty
}
