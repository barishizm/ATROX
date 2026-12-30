import DataKit
import DesignSystem
import SwiftUI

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
            .toolbar { DSToolbarItem(placement: .confirmationAction, role: .primary) { Button("nutrition.calendar.done") { dismiss() } } }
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
