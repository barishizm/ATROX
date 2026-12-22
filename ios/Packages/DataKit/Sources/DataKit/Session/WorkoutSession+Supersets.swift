import Foundation

/// Supersets made and taken apart while the workout runs.
extension WorkoutSession {
    /// Alternates an exercise with the one after it from now on: it joins that one's superset, or both start one.
    public func supersetWithNext(_ workoutExerciseId: UUID) async throws {
        guard let workout, let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseId }) else { throw activeOr(.unknownExercise) }
        guard index + 1 < workout.exercises.count else { return }
        let first = workout.exercises[index], second = workout.exercises[index + 1]
        let group = first.supersetGroup ?? second.supersetGroup ?? (workout.exercises.compactMap(\.supersetGroup).max() ?? 0) + 1
        for exercise in [first, second] { try await workouts.updateSuperset(exerciseId: exercise.id, group: group) }
        try await reload()
    }

    /// Takes an exercise out of its superset. What is left of it below becomes a superset of its own, so exercises on
    /// both sides are not tied together across this one; a partner left alone is not a superset any more.
    public func leaveSuperset(_ workoutExerciseId: UUID) async throws {
        guard let workout, let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseId }) else { throw activeOr(.unknownExercise) }
        guard let group = workout.exercises[index].supersetGroup else { return }
        let exercises = workout.exercises
        let above = Array(exercises[..<index].reversed().prefix { $0.supersetGroup == group })
        let below = Array(exercises[(index + 1)...].prefix { $0.supersetGroup == group })
        try await workouts.updateSuperset(exerciseId: workoutExerciseId, group: nil)
        if above.count == 1 { try await workouts.updateSuperset(exerciseId: above[0].id, group: nil) }
        let rest = below.count > 1 ? (exercises.compactMap(\.supersetGroup).max() ?? 0) + 1 : nil
        for exercise in below { try await workouts.updateSuperset(exerciseId: exercise.id, group: rest) }
        try await reload()
    }
}
