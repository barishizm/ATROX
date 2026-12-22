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

    /// After a move: an exercise that no longer stands next to its partners is not in a superset, and two parts of one
    /// that was split are two supersets. A number left behind would tie in whatever comes next to it later.
    func tidySupersets() async throws {
        guard let workout else { return }
        let exercises = workout.exercises
        var used: Set<Int> = [], changed = false, index = 0
        while index < exercises.count {
            var end = index + 1
            guard let group = exercises[index].supersetGroup else { index = end; continue }
            while end < exercises.count, exercises[end].supersetGroup == group { end += 1 }
            var wanted: Int? = end - index > 1 ? group : nil
            if let number = wanted, used.contains(number) { wanted = (exercises.compactMap(\.supersetGroup) + used).max().map { $0 + 1 } }
            if let wanted { used.insert(wanted) }
            for exercise in exercises[index..<end] where exercise.supersetGroup != wanted {
                try await workouts.updateSuperset(exerciseId: exercise.id, group: wanted)
                changed = true
            }
            index = end
        }
        if changed { try await reload() }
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
