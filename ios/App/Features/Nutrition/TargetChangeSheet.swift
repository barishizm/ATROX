import DataKit
import DesignSystem
import SwiftUI

/// Why the calculated target moved: old and new, what caused it, and the way back.
struct TargetChangeSheet: View {
    let model: NutritionModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    /// Kept while the sheet is open: closing it marks the change as read.
    @State private var record: TargetRecord?
    @State private var takesBack = false
    @State private var canTakeBack = false

    var body: some View {
        ScrollView {
            if let record, let change = record.basis.change {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    Text(TargetKeeper.reasons(for: record).first == .goalReached ? "nutrition.change.reached.title" : "nutrition.change.title")
                        .font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                        Text(change.old.calories, format: .number.locale(locale)).font(DSFont.numericLarge).foregroundStyle(DSColor.textTertiary)
                        Image(systemName: "arrow.right").foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
                        Text(record.basis.values.calories, format: .number.locale(locale)).dsHero(size: 56, weight: .black).foregroundStyle(DSColor.textPrimary)
                        Text("nutrition.unit.kcal").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        ForEach(TargetKeeper.reasons(for: record).map(sentence), id: \.self) { reason in
                            Label { Text(verbatim: reason) } icon: { Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(DSColor.accent) }
                                .font(DSFont.callout).foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    EnergyBreakdown(plan: record.energy, input: record.basis.input)
                    PrimaryButton("nutrition.change.ok") { dismiss() }.accessibilityIdentifier("target-change-ok")
                    if canTakeBack {
                        Button("nutrition.change.undo \(change.old.calories)") {
                            takesBack = true
                            dismiss()
                        }
                        .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                        .accessibilityIdentifier("target-change-undo")
                    }
                }
                .padding(Spacing.lg)
            }
        }
        .background(DSColor.background.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .onAppear {
            record = model.record
            canTakeBack = model.canTakeBackTargetChange
        }
        .onDisappear { Task { if takesBack { await model.takeBackTargetChange() } else { await model.seenTargetChange() } } }
        .screenIdentifier("target-change")
    }

    private func sentence(_ reason: TargetChangeReason) -> String {
        let unit = model.profile?.weightUnit ?? .kilograms
        switch reason {
        case .goalReached: return LocalizedText.string("nutrition.change.reason.goal", locale: locale)
        case .weight(let old, let new):
            let text = { (kg: Double) in WeightFormat.string(kilograms: kg, unit: unit, locale: locale) }
            return LocalizedText.string("nutrition.change.reason.weight", locale: locale, text(old), text(new))
        case .training(let old, let new):
            return LocalizedText.string("nutrition.change.reason.training", locale: locale, Int(old.rounded()), Int(new.rounded()))
        case .profile: return LocalizedText.string("nutrition.change.reason.profile", locale: locale)
        }
    }
}
