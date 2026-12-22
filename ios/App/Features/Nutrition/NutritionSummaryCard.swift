import DataKit
import DesignSystem
import SwiftUI

/// Eaten, the ring with what is left, and the three macros.
struct NutritionSummaryCard: View {
    let model: NutritionModel
    let onTarget: () -> Void
    /// Drawn inside a card owned by the caller (shared with the meals) instead of in a card of its own.
    var embedded = false
    /// A smaller ring and tighter rows, for when the page is short (small phones, or a workout bar above the tabs).
    var compact = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.diaryTint) private var tint

    var body: some View {
        if embedded {
            content.padding(Spacing.md).accessibilityIdentifier("nutrition-summary")
        } else {
            Card { content }.accessibilityIdentifier("nutrition-summary")
        }
    }

    private var content: some View {
            VStack(spacing: compact ? Spacing.sm : Spacing.md) {
                if typeSize.isAccessibilitySize {
                    ring
                    figure(Int(model.summary.calories.rounded()), "nutrition.summary.eaten")
                    burnedFigure
                    VStack(alignment: .leading, spacing: Spacing.sm) { macros }
                } else {
                    HStack(alignment: .center) {
                        figure(Int(model.summary.calories.rounded()), "nutrition.summary.eaten")
                        ring.frame(maxWidth: .infinity)
                        // Same width as the Eaten figure, so the ring stays centred.
                        if model.showsBurned { burnedFigure } else { Color.clear.frame(width: 56, height: 1).accessibilityHidden(true) }
                    }
                    HStack(alignment: .top, spacing: Spacing.md) { macros }
                }
                targetControl
            }
    }

    private var ring: some View {
        CalorieRing(consumed: model.summary.calories, target: model.target?.values.calories, size: compact ? 112 : 150)
    }

    @ViewBuilder
    private var macros: some View {
        MacroBar(title: "nutrition.macro.carbs", grams: model.summary.carbsG, target: model.target?.values.carbsG, tint: DSColor.nutritionCarbs)
        MacroBar(title: "nutrition.macro.protein", grams: model.summary.proteinG, target: model.target?.values.proteinG, tint: DSColor.nutritionProtein)
        MacroBar(title: "nutrition.macro.fat", grams: model.summary.fatG, target: model.target?.values.fatG, tint: DSColor.nutritionFat)
    }

    /// What Apple Health recorded as burned; before the user has connected Health it is a tap target instead.
    @ViewBuilder
    private var burnedFigure: some View {
        if model.showsBurned {
            if model.needsHealthConnect {
                Button { Task { await model.connectHealthEnergy() } } label: {
                    VStack(spacing: Spacing.xxs) {
                        Image(systemName: "heart.fill").font(DSFont.numericMedium).foregroundStyle(tint)
                        Text("nutrition.summary.burned").font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                    }
                    .frame(minWidth: 56, minHeight: HitTarget.minimum)
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("nutrition.summary.burned.connect"))
                .accessibilityIdentifier("nutrition-burned-connect")
            } else {
                figure(Int((model.burnedKcal ?? 0).rounded()), "nutrition.summary.burned")
                    .accessibilityIdentifier("nutrition-burned")
            }
        }
    }

    private func figure(_ value: Int, _ title: LocalizedStringKey) -> some View {
        VStack(spacing: Spacing.xxs) {
            Text(verbatim: "\(value)").font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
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
            VStack(spacing: Spacing.xs) {
                // Short of room, the button alone says it.
                if !compact {
                    Text("nutrition.target.missing").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                SecondaryButton("nutrition.target.set", systemImage: "target") { onTarget() }
                    .accessibilityIdentifier("nutrition-target-set")
            }
        }
    }
}
