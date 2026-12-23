import DataKit
import DesignSystem
import SwiftUI

/// "Create": the one place that starts anything new from the Workout tab: a program from scratch, a program from a
/// template, or a one-off workout without a program.
struct WorkoutCreateView: View {
    @Environment(AppContainer.self) private var container
    @Environment(ActiveWorkoutPresenter.self) private var presenter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var settingUp = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                option("workout.create.scratch.title", art: .chalk, id: "create-scratch") {
                    settingUp = true
                }
                NavigationLink(value: WorkoutRoute.templates) {
                    card("workout.create.template.title", art: .rack)
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityIdentifier("create-template")
                option("workout.start.empty", art: .clap, id: "create-quick-workout") {
                    Task {
                        await presenter.startEmpty(container: container)
                        // Leave Create behind so finishing the workout returns to the Workout home.
                        dismiss()
                    }
                }
            }
            .padding(Spacing.md)
        }
        .workoutScreen()
        .navigationTitle("workout.create.title")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $settingUp) {
            ProgramSetupSheet(source: .scratch)
        }
        .screenIdentifier("workout-create-root")
    }

    private func option(
        _ title: String.LocalizationValue, art: TrainingArt, id: String, action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            card(title, art: art)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier(id)
    }

    private func card(_ title: String.LocalizationValue, art: TrainingArt) -> some View {
        PhotoCard(art: art, title: LocalizedText.text(title, locale: locale), subtitle: "")
            .frame(minHeight: 176)
    }
}
