import Foundation

/// The order the sets of a workout are done in, and what comes after each one. The live screen, the rest timer and the
/// Lock Screen all ask here, so they agree on what is next.
///
/// Neighbouring exercises of the same superset group are done in rounds: the first working set of each, then the second
/// of each. Their warm-ups come first, exercise by exercise.
public struct WorkoutOrder: Sendable {
    struct Step: Sendable, Equatable {
        let setId: UUID
        let exerciseId: UUID
        let isCompleted: Bool
        /// Index of the exercise, or of the superset it belongs to.
        let block: Int
        /// Working sets done together in a superset share a round; nil outside supersets and for warm-ups.
        let round: Int?
    }

    let steps: [Step]
    private let lastCompleted: UUID?

    /// - Parameter lastCompleted: the set ticked last. Without it (a workout picked up after a restart) the newest change
    ///   to a completed set stands in, which an edit of an older set can move.
    public init(_ workout: WorkoutSnapshot, lastCompleted known: UUID? = nil) {
        var steps: [Step] = []
        var block = 0
        var index = 0
        let exercises = workout.exercises
        while index < exercises.count {
            var end = index + 1
            if let group = exercises[index].supersetGroup {
                while end < exercises.count, exercises[end].supersetGroup == group { end += 1 }
            }
            steps += Self.steps(of: Array(exercises[index..<end]), block: block)
            block += 1
            index = end
        }
        self.steps = steps
        lastCompleted = steps.contains { $0.setId == known } ? known : exercises.flatMap(\.sets).filter(\.input.isCompleted)
            .max { ($0.updatedAt ?? .distantPast) < ($1.updatedAt ?? .distantPast) }?.id
    }

    private static func steps(of exercises: [WorkoutExerciseSnapshot], block: Int) -> [Step] {
        func step(_ set: SetSnapshot, _ exercise: WorkoutExerciseSnapshot, round: Int?) -> Step {
            Step(setId: set.id, exerciseId: exercise.id, isCompleted: set.input.isCompleted, block: block, round: round)
        }
        guard exercises.count > 1 else {
            return exercises.flatMap { exercise in exercise.sets.map { step($0, exercise, round: nil) } }
        }
        let warmups = exercises.flatMap { exercise in
            exercise.sets.filter { $0.input.setType == .warmup }.map { step($0, exercise, round: nil) }
        }
        let working = exercises.map { exercise in exercise.sets.filter { $0.input.setType != .warmup } }
        let rounds = (0..<(working.map(\.count).max() ?? 0)).flatMap { round in
            zip(exercises, working).compactMap { exercise, sets in
                round < sets.count ? step(sets[round], exercise, round: round) : nil
            }
        }
        return warmups + rounds
    }

    /// The set to do now: the one after the set completed last, so the marker follows a lifter who skips ahead because a
    /// rack is taken. Nil when nothing is open.
    public var current: UUID? {
        if let lastCompleted {
            // Ticked and taken back: it is to be done again.
            if steps.contains(where: { $0.setId == lastCompleted && !$0.isCompleted }) { return lastCompleted }
            return next(after: lastCompleted)
        }
        return steps.first { !$0.isCompleted }?.setId
    }

    /// The exercise of `current`.
    public var currentExercise: UUID? {
        guard let current else { return nil }
        return steps.first { $0.setId == current }?.exerciseId
    }

    /// The open set that follows `setId`: the partner's set of the same superset round, then the rest of the exercise or
    /// superset (sets left open there included), then the exercises after it, then what was skipped before it.
    public func next(after setId: UUID) -> UUID? {
        guard let index = steps.firstIndex(where: { $0.setId == setId }) else { return nil }
        let block = steps[index].block, round = steps[index].round
        let later = steps[(index + 1)...], earlier = steps[..<index]
        let partner = round == nil ? nil : steps.first { $0.block == block && $0.round == round && $0.setId != setId && !$0.isCompleted }
        return partner?.setId
            ?? later.first { $0.block == block && !$0.isCompleted }?.setId
            ?? earlier.first { $0.block == block && !$0.isCompleted }?.setId
            ?? later.first { !$0.isCompleted }?.setId
            ?? earlier.first { !$0.isCompleted }?.setId
    }

    /// Whether completing `setId` is followed by a rest: not after the last open set, and not while the partner's set of
    /// the same superset round is still to do.
    public func restsAfter(_ setId: UUID) -> Bool {
        guard let next = next(after: setId), let done = steps.first(where: { $0.setId == setId }),
              let upcoming = steps.first(where: { $0.setId == next }) else { return false }
        return done.round == nil || upcoming.block != done.block || upcoming.round != done.round
    }

    /// The exercises trained together with `exerciseId` (itself included).
    public func partners(of exerciseId: UUID) -> [UUID] {
        guard let block = steps.first(where: { $0.exerciseId == exerciseId })?.block else { return [exerciseId] }
        var seen: [UUID] = []
        for step in steps where step.block == block && !seen.contains(step.exerciseId) { seen.append(step.exerciseId) }
        return seen
    }
}
