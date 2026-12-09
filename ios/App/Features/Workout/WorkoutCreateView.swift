import DataKit
import DesignSystem
import SwiftUI

/// "Create": the one place that starts anything new from the Workout tab: a program from scratch, a program from a
/// template, or a one-off workout without a program.
struct WorkoutCreateView: View {
    @Environment(AppContainer.self) private var container
    @Environment(ActiveWorkoutPresenter.self) private var presenter
    @Environment(\.dismiss) private var dismiss
    @State private var settingUp = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text("workout.create.subtitle")
                    .font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        option(
                            "workout.create.scratch.title", "workout.create.scratch.message", icon: "square.and.pencil", id: "create-scratch"
                        ) {
                            settingUp = true
                        }
                        Divider().overlay(DSColor.separator).padding(.leading, 56)
                        NavigationLink(value: WorkoutRoute.templates) {
                            optionLabel("workout.create.template.title", "workout.create.template.message", icon: "square.grid.2x2")
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("create-template")
                    }
                }
                Card(padding: 0) {
                    option(
                        "workout.start.empty", "workout.create.quick.message", icon: "bolt.fill", id: "create-quick-workout"
                    ) {
                        Task {
                            await presenter.startEmpty(container: container)
                            // Leave Create behind so finishing the workout returns to the Workout home.
                            dismiss()
                        }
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
        .accessibilityIdentifier("workout-create-root")
    }

    private func option(
        _ title: LocalizedStringKey, _ message: LocalizedStringKey, icon: String, id: String, action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            optionLabel(title, message, icon: icon)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func optionLabel(_ title: LocalizedStringKey, _ message: LocalizedStringKey, icon: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
            Image(systemName: icon)
                .font(.system(.title3, weight: .semibold)).foregroundStyle(DSColor.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Text(message)
                    .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Spacing.sm)
            Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                .accessibilityHidden(true)
        }
        .padding(Spacing.md)
        .contentShape(Rectangle())
    }
}
