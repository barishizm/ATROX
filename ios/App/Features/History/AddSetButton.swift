import DataKit
import DesignSystem
import SwiftUI

/// "Add set" where an exercise has no numbers yet: the same sheet as on its history page, one touch away. Not there
/// during a workout, where the set belongs into the workout.
struct AddSetButton: View {
    let exerciseID: String
    @Environment(AppContainer.self) private var container
    @Environment(\.isInLiveWorkout) private var isInLiveWorkout
    @State private var opened: ExerciseHistoryModel?

    var body: some View {
        if !isInLiveWorkout {
            WorkoutQuietButton(title: "exprogress.addSet", systemImage: "plus") { Task { await open() } }
                .accessibilityIdentifier("exercise-add-set")
                .sheet(item: $opened) { model in AddSetSheet(model: model) { container.historyEvents.changed() } }
        }
    }

    private func open() async {
        guard let context = await container.makeHistoryContext() else { return }
        let model = ExerciseHistoryModel(ref: ActiveWorkoutView.ref(exerciseID), context: context)
        // The sheet starts from the last set.
        await model.load()
        opened = model
    }
}

extension ExerciseHistoryModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
