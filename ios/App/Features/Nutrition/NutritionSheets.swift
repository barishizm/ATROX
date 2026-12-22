import DataKit
import DesignSystem
import SwiftUI

/// Shared chrome of the small input sheets: a form with Cancel and Save.
private struct InputSheet<Content: View>: View {
    let title: LocalizedStringKey
    let canSave: Bool
    let onSave: () async -> Bool
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false
    @State private var saving = false

    var body: some View {
        NavigationStack {
            WorkoutForm {
                content()
                if failed { Text("nutrition.save.failed").foregroundStyle(DSColor.error) }
            }
            .scrollContentBackground(.hidden)
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    Button("nutrition.editor.save") {
                        // Set before the task starts: a second tap must not save twice.
                        saving = true
                        failed = false
                        Task { if await onSave() { dismiss() } else { (saving, failed) = (false, true) } }
                    }
                    .disabled(!canSave || saving)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .flatSheet([.medium, .large])
    }
}

/// Picks a fasting plan and starts it.
struct FastPlanSheet: View {
    let onStart: (Double, String) async -> Bool
    @Environment(\.dismiss) private var dismiss
    private let plans: [(hours: Double, label: String)] = [(12, "12:12"), (14, "14:10"), (16, "16:8"), (18, "18:6"), (20, "20:4")]

    var body: some View {
        NavigationStack {
            List(plans, id: \.label) { plan in
                Button {
                    Task { if await onStart(plan.hours, plan.label) { dismiss() } }
                } label: {
                    HStack {
                        Text(verbatim: plan.label).font(DSFont.headline)
                        Spacer()
                        Text("nutrition.fasting.hours \(Int(plan.hours))").foregroundStyle(DSColor.textSecondary)
                    }
                    .frame(minHeight: HitTarget.minimum)
                }
                .foregroundStyle(DSColor.textPrimary)
                .accessibilityIdentifier("fast-plan-\(plan.label)")
                .listRowBackground(DSColor.surface)
            }
            .scrollContentBackground(.hidden)
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("nutrition.fasting.choose")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
            .sharedBackgroundVisibility(.hidden) }
        }
        .flatSheet([.medium])
    }
}

/// Where the daily target comes from.
struct NutritionSourcesSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    Text("nutrition.sources.intro")
                    Text("nutrition.sources.bmr")
                    Text("nutrition.sources.protein")
                    Text("nutrition.sources.meals")
                    Text("nutrition.sources.water")
                    Text("nutrition.sources.disclaimer").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
                .font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.md)
            }
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("nutrition.sources.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("nutrition.calendar.done") { dismiss() } }
            .sharedBackgroundVisibility(.hidden) }
        }
    }
}
