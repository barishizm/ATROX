import Foundation
import StrengthKit

/// Last time's sets and the progression engine's next target for an exercise, read from the finished sessions.
/// The live workout pre-fills its sets from it and the day pages show the same target before the workout starts.
public struct ProgressionLookup: Sendable {
    public struct Result: Sendable, Equatable {
        /// The completed sets of the most recent finished session, in order.
        public let last: [SetInput]
        /// nil when the exercise has no history yet.
        public let suggestion: ProgressionSuggestion?

        public init(last: [SetInput], suggestion: ProgressionSuggestion?) {
            self.last = last
            self.suggestion = suggestion
        }
    }

    /// How many finished sessions the progression engine looks at (it needs four to spot a three-session stall).
    static let sessionLimit = 6

    private let userId: UUID
    private let workouts: any WorkoutRepository
    private let progression: ProgressionContext

    public init(userId: UUID, workouts: any WorkoutRepository, progression: ProgressionContext) {
        self.userId = userId
        self.workouts = workouts
        self.progression = progression
    }

    public func callAsFunction(_ ref: ExerciseRef, target: RoutineExerciseInput?) async throws -> Result {
        let sessions = try await workouts.history(userId: userId, ref: ref, limit: Self.sessionLimit)
        let history = sessions.map { session in
            session.sets.map(\.input).filter { $0.setType != .warmup && $0.setType != .drop && $0.reps >= 1 }
                .map { ProgressionSet(weightKg: $0.weightKg, reps: $0.reps, rir: $0.rir) }
        }
        // Held, not repeated: the engine only knows repetitions.
        if progression.isTimed(ref) { return Result(last: sessions.first?.sets.map(\.input) ?? [], suggestion: nil) }
        let range = ProgressionEngine.defaultRepRange
        let suggestion = ProgressionEngine.suggest(
            ProgressionInput(
                history: history, repMin: target?.targetRepsMin ?? target?.targetRepsMax ?? range.lowerBound,
                repMax: target?.targetRepsMax ?? target?.targetRepsMin ?? range.upperBound, targetRir: target?.targetRir,
                loadClass: progression.loadClass(ref), roundingStepKg: progression.roundingStepKg
            )
        )
        return Result(last: sessions.first?.sets.map(\.input) ?? [], suggestion: suggestion)
    }
}
