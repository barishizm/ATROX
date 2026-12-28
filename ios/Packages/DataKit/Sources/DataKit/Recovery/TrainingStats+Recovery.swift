import Foundation
import SwiftData

public extension TrainingStats {
    /// How rested every muscle is now, from the finished workouts of the last days. Exercises made by the user name no
    /// muscles and are left out, as everywhere in the volume figures; so is cardio.
    func recovery(userId: UUID) -> RecoveryReport {
        let context = ModelContext(modelContainer)
        let now = clock()
        let since = now.addingTimeInterval(-RecoveryModel.window), told = WorkoutSource.onboarding.rawValue
        let everTrained = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil && $0.endedAt != nil && $0.sourceRaw != told }
        )
        guard ((try? context.fetchCount(everTrained)) ?? 0) > 0 else { return .empty }
        let workouts = (try? context.fetch(FetchDescriptor<Workout>(
            predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil && $0.endedAt != nil && $0.startedAt >= since && $0.sourceRaw != told }
        ))) ?? []
        guard !workouts.isEmpty else { return RecoveryReport(muscles: [:], hasTraining: true) }
        let ids = Set(workouts.map(\.id))
        let exercises = (try? context.fetch(FetchDescriptor<WorkoutExercise>(
            predicate: #Predicate { ids.contains($0.workoutId) && $0.deletedAt == nil && $0.exerciseId != nil }
        ))) ?? []
        let rowIds = Set(exercises.map(\.id))
        let sets = (try? context.fetch(FetchDescriptor<SetEntry>(
            predicate: #Predicate { rowIds.contains($0.workoutExerciseId) && $0.deletedAt == nil && $0.isCompleted }
        ))) ?? []
        var effort: [UUID: Double] = [:]
        for set in sets where set.setType != .warmup { effort[set.workoutExerciseId, default: 0] += RecoveryModel.effort(rpe: set.rpe, rir: set.rir) }
        let roles = muscleRoles(context: context)
        var loads: [UUID: [String: Double]] = [:]
        for row in exercises {
            guard let exerciseId = row.exerciseId, let role = roles[exerciseId], let sets = effort[row.id] else { continue }
            for (muscle, weight) in role.weights { loads[row.workoutId, default: [:]][muscle, default: 0] += sets * weight }
        }
        return RecoveryReport(
            muscles: RecoveryModel.recovery(
                // The end of the workout: the rest begins when the last set is done.
                after: workouts.compactMap { workout in
                    loads[workout.id].map { MuscleLoad(date: min(workout.endedAt ?? workout.startedAt, now), sets: $0) }
                }, now: now
            ),
            hasTraining: true
        )
    }

    /// Which muscles each catalog exercise trains.
    func muscleRoles() -> [String: MuscleRoles] { muscleRoles(context: ModelContext(modelContainer)) }
}
