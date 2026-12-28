import Foundation
import StrengthKit

/// The best a person has done on one exercise, as the record book shows it.
public struct ExerciseRecord: Sendable, Equatable, Identifiable {
    /// How much a record went beyond the one it beat.
    public enum Gain: Sendable, Equatable {
        case weight(kg: Double)
        case reps(Int)
    }

    public struct Lift: Sendable, Equatable {
        /// 0 for an exercise that was only done with the body's own weight.
        public let weightKg: Double
        public let reps: Int
        public let date: Date
        /// Nil for a first entry, which beat nothing.
        public let gain: Gain?
    }

    public struct Estimate: Sendable, Equatable {
        public let valueKg: Double
        public let date: Date
        public let gain: Gain?
    }

    public let ref: ExerciseRef
    /// The heaviest set, with the most repetitions done at that weight; the longest set when there was never a weight.
    public let best: Lift
    public let e1rm: Estimate?

    public var id: ExerciseRef { ref }
}

public enum RecordBook {
    /// How long a broken record counts as new.
    public static let newDays = 30

    /// Nil when no set counts (warm-ups, held exercises).
    public static func record(of ref: ExerciseRef, sets: [RecordSet]) -> ExerciseRecord? {
        let replay = RecordMath.replay(sets)
        guard let best = best(in: replay, sets: sets) else { return nil }
        let estimate = replay.board.first { $0.metric == .e1rm }.map { mark in
            ExerciseRecord.Estimate(
                valueKg: mark.value, date: mark.date,
                gain: replay.breaks[mark.setId]?.first { $0.metric == .e1rm }.map { .weight(kg: $0.value - $0.previousValue) }
            )
        }
        return ExerciseRecord(ref: ref, best: best, e1rm: estimate)
    }

    private static func best(in replay: RecordReplay, sets: [RecordSet]) -> ExerciseRecord.Lift? {
        let reps = replay.board.filter { $0.metric == .reps }
        func gain(_ metric: RecordMetric, of setId: UUID) -> ExerciseRecord.Gain? {
            guard let found = replay.breaks[setId]?.first(where: { $0.metric == metric }) else { return nil }
            let step = found.value - found.previousValue
            return metric == .reps ? .reps(Int(step.rounded())) : .weight(kg: step)
        }
        guard let weight = replay.board.first(where: { $0.metric == .weight }) else {
            guard let most = reps.max(by: { $0.value < $1.value }) else { return nil }
            return .init(weightKg: 0, reps: Int(most.value), date: most.date, gain: gain(.reps, of: most.setId))
        }
        // The weight may have been lifted again since, for more repetitions: that set is the better one.
        let atWeight = reps.filter { $0.weightKg >= weight.value - RecordMath.weightTolerance }.max { $0.value < $1.value }
        guard let atWeight, atWeight.setId != weight.setId else {
            let count = sets.first { $0.id == weight.setId }?.reps ?? 1
            return .init(weightKg: weight.value, reps: count, date: weight.date, gain: gain(.weight, of: weight.setId))
        }
        // On the same day the new weight is the news, not the repetition more in the set after it.
        let step = atWeight.date == weight.date ? gain(.weight, of: weight.setId) : gain(.reps, of: atWeight.setId)
        return .init(weightKg: weight.value, reps: Int(atWeight.value), date: atWeight.date, gain: step)
    }
}
