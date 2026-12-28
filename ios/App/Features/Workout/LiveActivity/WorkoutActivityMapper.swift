import DataKit
import Foundation

/// Workout state → Live Activity content (P038). Pure, so every state can be tested.
enum WorkoutActivityMapper {
    typealias State = WorkoutActivityAttributes.ContentState

    static func attributes(for workout: WorkoutSnapshot, fallbackName: String) -> WorkoutActivityAttributes {
        let name = workout.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return WorkoutActivityAttributes(
            workoutId: workout.id, workoutName: name.isEmpty ? fallbackName : name, startedAt: workout.startedAt
        )
    }

    /// Live content of a running workout: the exercise of the set to do now (the last one when everything is done), and
    /// how far along that exercise is.
    static func state(
        workout: WorkoutSnapshot, order: WorkoutOrder? = nil, rest: RestTimerController.Run?, now: Date,
        target: (SetSnapshot) -> String? = { _ in nil }, name: (ExerciseRef) -> String
    ) -> State {
        let exercises = workout.exercises
        let order = order ?? WorkoutOrder(workout)
        let current = exercises.first { $0.id == order.currentExercise } ?? exercises.last
        let sets = current?.sets ?? []
        // Only a set whose numbers are known can be logged from there.
        let open = sets.first { $0.id == order.current && !$0.input.isCompleted }
        let lift = open.flatMap(target)
        let place = place(of: open?.id ?? sets.last?.id, in: sets)
        let all = exercises.flatMap(\.sets)
        let activeRest = rest.flatMap { $0.endsAt > now ? $0 : nil }
        return State(
            exerciseName: current.map { name($0.ref) } ?? "",
            setNumber: place.number, setCount: place.count,
            setId: lift == nil ? nil : open?.id, target: lift,
            completedSets: all.filter(\.input.isCompleted).count, totalSets: all.count,
            restStart: activeRest?.startedAt, restEnd: activeRest?.endsAt, endedAt: nil
        )
    }

    /// Where a set stands in its exercise. Warm-ups are counted by themselves, as in the log: with four of them in front
    /// the third set is not the seventh.
    static func place(of id: UUID?, in sets: [SetSnapshot]) -> (number: Int, count: Int) {
        guard let set = sets.first(where: { $0.id == id }) else { return (0, 0) }
        let alike = sets.filter { ($0.input.setType == .warmup) == (set.input.setType == .warmup) }
        return ((alike.firstIndex { $0.id == id } ?? 0) + 1, alike.count)
    }

    /// The summary the activity shows when the workout is over.
    static func finalState(of state: State, endedAt: Date) -> State {
        var final = state
        final.restStart = nil
        final.restEnd = nil
        final.setId = nil
        final.target = nil
        final.endedAt = endedAt
        return final
    }

    /// When the system should call the content stale: the moment the rest runs out, so the countdown disappears
    /// even if the app is suspended and cannot send another update.
    static func staleDate(for state: State) -> Date? { state.restEnd }
}
