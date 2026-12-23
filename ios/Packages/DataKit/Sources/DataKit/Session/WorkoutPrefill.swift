import Foundation
import StrengthKit

/// Pre-fills the planned sets of an exercise when a workout starts or an exercise is added (P035).
/// Pure, so the rules are tested without a store.
public enum WorkoutPrefill {
    /// Set count when there is neither a routine target nor any history.
    public static let defaultSetCount = 3

    /// - Parameters:
    ///   - target: the routine row's targets, when the exercise comes from a routine day.
    ///   - last: the completed sets of the exercise's most recent finished session, in order.
    /// - Returns: uncompleted sets. With a target the count is `targetSets` and every set is a working set whose
    ///   weight and reps come from last time's working sets by index (else the last one; reps fall back to the top of
    ///   the target range); RIR is the target RIR. Without a target last time is repeated as it was (warm-ups
    ///   included), or `defaultSetCount` empty working sets are planned.
    ///   - suggestion: the progression engine's target (P043). When present every working set gets its weight and reps;
    ///     the set count and RIR still come from the target (or from last time), and warm-ups of last time are kept
    ///     when there is no routine target.
    public static func sets(
        target: RoutineExerciseInput?, last: [SetInput], suggestion: ProgressionSuggestion? = nil
    ) -> [SetInput] {
        if let suggestion {
            let working = last.filter { $0.setType != .warmup }
            let count = target?.targetSets ?? max(working.count, 1)
            let rir = target?.targetRir
            let warmups = target == nil ? last.filter { $0.setType == .warmup } : []
            let planned = (0..<count).map { index in
                var reps = suggestion.reps
                // "One more on your weakest set" never asks the first set for less than it did at this weight last time.
                if suggestion.rationale.addsReps, working.indices.contains(index),
                    abs(working[index].weightKg - suggestion.weightKg) < RecordMath.weightTolerance {
                    reps = max(reps, working[index].reps)
                }
                return SetInput(weightKg: suggestion.weightKg, reps: reps, rir: rir, setType: .working)
            }
            return warmups.map(\.planned) + planned
        }
        guard let target else {
            guard !last.isEmpty else { return Array(repeating: SetInput(), count: defaultSetCount) }
            return last.map(\.planned)
        }
        let working = last.filter { $0.setType != .warmup }
        let targetReps = target.targetRepsMax ?? target.targetRepsMin ?? 0
        return (0..<target.targetSets).map { index in
            let base = index < working.count ? working[index] : working.last
            return SetInput(
                weightKg: base?.weightKg ?? 0, reps: base?.reps ?? targetReps, rir: target.targetRir,
                setType: .working
            )
        }
    }

    /// The set appended by "add set": a copy of the exercise's last set, not completed.
    public static func nextSet(after existing: [SetInput]) -> SetInput {
        guard let last = existing.last else { return SetInput() }
        var next = last.planned
        if next.setType == .warmup { next.setType = .working }
        return next
    }

    /// Seconds of the first hold nobody has a last time for.
    public static let defaultHold = 30

    /// The sets of an exercise that is held: as long as last time, set by set. Repetitions logged before times existed say
    /// nothing about how long.
    public static func holds(target: RoutineExerciseInput?, last: [SetInput]) -> [SetInput] {
        let held = last.filter { $0.isTimed && $0.setType != .warmup }
        let count = target?.targetSets ?? (held.isEmpty ? defaultSetCount : held.count)
        return (0..<count).map { index in
            let base = held.indices.contains(index) ? held[index] : held.last
            return SetInput(weightKg: base?.weightKg ?? 0, durationSeconds: base?.durationSeconds ?? defaultHold)
        }
    }
}
