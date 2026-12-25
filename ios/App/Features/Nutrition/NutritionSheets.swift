import DataKit
import DesignSystem
import SwiftUI

/// Picks a fasting plan and starts it.
struct FastPlanSheet: View {
    let onStart: (Double, String) async -> Bool
    @Environment(\.dismiss) private var dismiss
    private let plans: [(hours: Double, label: String)] = [(12, "12:12"), (14, "14:10"), (16, "16:8"), (18, "18:6"), (20, "20:4")]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(plans, id: \.label) { plan in row(plan) }
                } footer: {
                    Text("nutrition.fasting.warning").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        .accessibilityIdentifier("fast-warning")
                }
            }
            .scrollContentBackground(.hidden)
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("nutrition.fasting.choose")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
            .sharedBackgroundVisibility(.hidden) }
        }
        .flatSheet([.medium, .large])
    }

    private func row(_ plan: (hours: Double, label: String)) -> some View {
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
}

/// Where the daily target comes from.
struct NutritionSourcesSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    Text("nutrition.sources.intro")
                    source("nutrition.sources.bmr", "nutrition.sources.open.bmr", "https://doi.org/10.1093/ajcn/51.2.241")
                    source("nutrition.sources.training", "nutrition.sources.open.training", "https://doi.org/10.1249/MSS.0b013e31821ece12")
                    source("nutrition.sources.limits", "nutrition.sources.open.limits", "https://doi.org/10.1161/01.cir.0000437739.71477.ee")
                    source("nutrition.sources.protein", "nutrition.sources.open.protein", "https://doi.org/10.1136/bjsports-2017-097608")
                    source("nutrition.sources.forecast", "nutrition.sources.open.forecast", "https://doi.org/10.1016/S0140-6736(11)60812-X")
                    source("nutrition.sources.checkin", "nutrition.sources.open.checkin", "https://doi.org/10.3945/ajcn.111.014399")
                    Text("nutrition.sources.meals")
                    source("nutrition.sources.water", "nutrition.sources.open.water", "https://doi.org/10.1126/science.abm8668")
                    source("nutrition.sources.water.floor", "nutrition.sources.open.water.floor", "https://doi.org/10.2903/j.efsa.2010.1459")
                    source("nutrition.sources.water.sweat", "nutrition.sources.open.water.sweat", "https://doi.org/10.4085/1062-6050-52.9.02")
                    Text("nutrition.sources.disclaimer").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
                .font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.md)
            }
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("nutrition.sources.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("nutrition.calendar.done") { dismiss() } }
            .sharedBackgroundVisibility(.hidden) }
        }
    }

    /// What is calculated, and the publication behind it one tap away (App Review 1.4.1).
    private func source(_ text: LocalizedStringKey, _ title: LocalizedStringKey, _ link: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(text)
            if let url = URL(string: link) {
                Link(destination: url) { Label(title, systemImage: "arrow.up.right.square") }
                    .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.accent)
                    .frame(minHeight: HitTarget.minimum)
            }
        }
    }
}
