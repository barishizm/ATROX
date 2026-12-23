import SwiftUI

extension EnvironmentValues {
    /// Whether the surrounding stack opens `WorkoutRoute` values. The Analysis tab shows the same exercise pages on a path
    /// of its own type, where such a link does nothing.
    @Entry var opensWorkoutRoutes = true
    /// Inside a running workout a set belongs into that workout, not into a past day.
    @Entry var isInLiveWorkout = false
}

/// A link from an exercise to its history, or from there to a workout, that works in every tab.
struct WorkoutLink<Label: View>: View {
    let route: WorkoutRoute
    @ViewBuilder let label: () -> Label
    @Environment(\.opensWorkoutRoutes) private var opensWorkoutRoutes

    var body: some View {
        if opensWorkoutRoutes {
            NavigationLink(value: route, label: label)
        } else {
            NavigationLink { destination } label: { label() }
        }
    }

    @ViewBuilder private var destination: some View {
        switch route {
        case .exerciseHistory(let id): ExerciseHistoryView(exerciseID: id).readableWidth()
        case .workoutDetail(let id): WorkoutDetailView(workoutId: id).readableWidth()
        case .exerciseDetail(let id): ExerciseDetailView(exerciseID: id).readableWidth()
        default: EmptyView()
        }
    }
}
