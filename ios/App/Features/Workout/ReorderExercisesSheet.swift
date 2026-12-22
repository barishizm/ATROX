import DesignSystem
import SwiftUI

/// The exercises of the running workout by name only, to be dragged into another order.
struct ReorderExercisesSheet: View {
    let model: ActiveWorkoutModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.cards) { card in
                    HStack {
                        Text(verbatim: card.name).font(DSFont.body.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                        Spacer(minLength: Spacing.sm)
                        Text(verbatim: "\(card.rows.count(where: \.isCompleted)) / \(card.rows.count)")
                            .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                    }
                    .frame(minHeight: HitTarget.minimum)
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(DSColor.separator)
                    .accessibilityElement(children: .combine)
                }
                .onMove { source, destination in
                    guard let index = source.first else { return }
                    Haptics.play(.light)
                    Task { await model.moveExercise(from: index, to: destination) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
            .navigationTitle("workout.exercise.reorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("common.done") { dismiss() } }
                    .sharedBackgroundVisibility(.hidden)
            }
        }
        .flatSheet([.medium, .large])
        .screenIdentifier("workout-reorder")
    }
}
