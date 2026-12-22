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
                Text("workout.create.subtitle")
                    .font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                option("workout.create.scratch.title", "workout.create.scratch.message", art: .chalk, id: "create-scratch") {
                    settingUp = true
                }
                NavigationLink(value: WorkoutRoute.templates) {
                    card("workout.create.template.title", "workout.create.template.message", art: .shoulders)
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityIdentifier("create-template")
                option("workout.start.empty", "workout.create.quick.message", art: .full, id: "create-quick-workout") {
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
        _ title: String.LocalizationValue, _ message: String.LocalizationValue, art: TrainingArt, id: String, action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            card(title, message, art: art)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier(id)
    }

    private func card(_ title: String.LocalizationValue, _ message: String.LocalizationValue, art: TrainingArt) -> some View {
        PhotoCard(
            art: art, title: LocalizedText.text(title, locale: locale), subtitle: "",
            detail: LocalizedText.text(message, locale: locale), titleFont: .system(size: 32, weight: .black).width(.condensed)
        )
        .frame(minHeight: 176)
    }
}
