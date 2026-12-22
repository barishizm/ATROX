import DataKit
import DesignSystem
import SwiftUI

/// The day's one large ring with what is left, eaten and burned beside it, and the three macros.
struct NutritionSummaryCard: View {
    let model: NutritionModel
    let onTarget: () -> Void
    /// A smaller ring and tighter rows, for when the page is short (small phones, or a workout bar above the tabs).
    var compact = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.diaryTint) private var tint

    var body: some View {
        VStack(spacing: Spacing.sm + 4) {
            if typeSize.isAccessibilitySize {
                ring
                leadingFigure
                burnedFigure
                VStack(alignment: .leading, spacing: Spacing.sm) { macros }
            } else {
                HStack(alignment: .center, spacing: 0) {
                    leadingFigure.frame(maxWidth: .infinity)
                    ring
                    // Same width as the Eaten figure, so the ring stays centred.
                    Group { if model.showsBurned { burnedFigure } else { Color.clear.frame(height: 1).accessibilityHidden(true) } }
                        .frame(maxWidth: .infinity)
                }
                HStack(alignment: .top, spacing: Spacing.sm + 2) { macros }
            }
            targetControl
        }
        .screenIdentifier("nutrition-summary")
    }

    private var ring: some View {
        CalorieRing(consumed: model.summary.calories, target: model.target?.values.calories, size: compact ? 124 : 152)
            .padding(Spacing.sm)
            // The ring lights the ground it stands on.
            .background { Circle().fill(tint.opacity(0.22)).blur(radius: 48).scaleEffect(1.1).accessibilityHidden(true) }
    }

    @ViewBuilder
    private var macros: some View {
        MacroBar(title: "nutrition.macro.carbs", grams: model.summary.carbsG, target: model.target?.values.carbsG, tint: DSColor.nutritionCarbs)
        MacroBar(title: "nutrition.macro.protein", grams: model.summary.proteinG, target: model.target?.values.proteinG, tint: DSColor.nutritionProtein)
        MacroBar(title: "nutrition.macro.fat", grams: model.summary.fatG, target: model.target?.values.fatG, tint: DSColor.nutritionFat)
    }

    /// Without a target the ring itself counts what was eaten, so the side says what is missing instead of repeating it.
    @ViewBuilder
    private var leadingFigure: some View {
        if model.target == nil { figure("—", "nutrition.summary.target") } else {
            figure("\(Int(model.summary.calories.rounded()))", "nutrition.summary.eaten")
        }
    }

    /// What Apple Health recorded as burned; before the user has connected Health it is a tap target instead.
    @ViewBuilder
    private var burnedFigure: some View {
        if model.showsBurned {
            if model.needsHealthConnect {
                Button { Task { await model.connectHealthEnergy() } } label: {
                    VStack(spacing: Spacing.xxs) {
                        Image(systemName: "heart.fill").font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                            .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                            .background(DSColor.surfaceRaised, in: Circle())
                        Text("nutrition.summary.connect").font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(minWidth: 56, minHeight: HitTarget.minimum)
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("nutrition.summary.burned.connect"))
                .accessibilityIdentifier("nutrition-burned-connect")
            } else {
                figure("\(Int((model.burnedKcal ?? 0).rounded()))", "nutrition.summary.burned")
                    .accessibilityIdentifier("nutrition-burned")
            }
        }
    }

    private func figure(_ value: String, _ title: LocalizedStringKey) -> some View {
        VStack(spacing: Spacing.xxs) {
            Text(verbatim: value).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
            Text(title).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
        }
        .frame(minWidth: 56)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var targetControl: some View {
        if let target = model.target {
            Button(action: onTarget) {
                Label(
                    target.mode == .auto ? "nutrition.target.fromprofile" : "nutrition.target.fromyou",
                    systemImage: target.mode == .auto ? "wand.and.stars" : "slider.horizontal.3"
                )
                .font(DSFont.footnote)
            }
            .foregroundStyle(tint)
            .accessibilityIdentifier("nutrition-target-edit")
        } else {
            PrimaryButton("nutrition.target.set", systemImage: "target") { onTarget() }
                .accessibilityIdentifier("nutrition-target-set")
        }
    }
}
