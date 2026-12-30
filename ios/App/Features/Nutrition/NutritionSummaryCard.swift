import DataKit
import DesignSystem
import SwiftUI

/// The day's one large gauge with what is left, eaten and burned beside it, the three macros, and the two quick ways to log.
struct NutritionSummaryCard: View {
    let model: NutritionModel
    let onTarget: () -> Void
    /// Camera or description; the meal is worked out.
    let onLog: (FoodEstimateFlow.Action) -> Void
    /// Opens why the target moved by itself.
    let onChange: () -> Void
    /// Opens the weekly look back.
    let onCheckIn: () -> Void
    /// A smaller gauge and tighter rows, for when the page is short (small phones, or a workout bar above the tabs).
    var compact = false
    /// The line below says something even when nothing needs a look; left out where the meals need the room.
    var showsFacts = true
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale
    @State private var explainsBurned = false
    @Environment(\.diaryTint) private var tint

    var body: some View {
        VStack(spacing: Spacing.sm + 4) {
            if typeSize.isAccessibilitySize {
                gauge
                leadingFigure
                burnedFigure
                VStack(alignment: .leading, spacing: Spacing.sm) { macros }
            } else {
                HStack(alignment: .center, spacing: 0) {
                    leadingFigure.frame(maxWidth: .infinity)
                    gauge
                    // Same width as the Eaten figure, so the gauge stays centred.
                    Group { if model.showsBurned { burnedFigure } else { Color.clear.frame(height: 1).accessibilityHidden(true) } }
                        .frame(maxWidth: .infinity)
                }
                HStack(alignment: .top, spacing: Spacing.sm + 2) { macros }
            }
            logButtons
            if let target = model.target, showsFacts || news?.stands == true { targetLine(target) }
        }
        .screenIdentifier("nutrition-summary")
    }

    /// A tap on what is left changes the target it is counted from.
    @ViewBuilder
    private var gauge: some View {
        let ring = CalorieGauge(
            consumed: model.summary.calories, target: model.target?.values.calories,
            width: typeSize.isAccessibilitySize ? 240 : compact ? 132 : 176
        )
        if model.target == nil {
            ring
        } else {
            Button(action: onTarget) { ring.contentShape(Rectangle()) }
                .buttonStyle(PressScaleStyle())
                .accessibilityHint(Text("nutrition.target.title"))
                .accessibilityIdentifier("nutrition-target-edit")
        }
    }

    @ViewBuilder
    private var macros: some View {
        MacroBar(title: "nutrition.macro.carbs", grams: model.summary.carbsG, target: model.target?.values.carbsG, tint: DSColor.nutritionCarbs)
        MacroBar(title: "nutrition.macro.protein", grams: model.summary.proteinG, target: model.target?.values.proteinG, tint: DSColor.nutritionProtein)
        MacroBar(title: "nutrition.macro.fat", grams: model.summary.fatG, target: model.target?.values.fatG, tint: DSColor.nutritionFat)
    }

    /// Without a target the gauge itself counts what was eaten, so the side says what is missing instead of repeating it.
    @ViewBuilder
    private var leadingFigure: some View {
        if model.target != nil {
            figure(model.summary.calories, "nutrition.summary.eaten").accessibilityIdentifier("nutrition-eaten")
        } else {
            targetButton
        }
    }

    /// Beside the empty gauge it fills: only a bullseye, its name is for VoiceOver.
    private var targetButton: some View {
        Button(action: onTarget) {
            Image(systemName: "target").font(DSFont.icon(.huge, weight: .regular)).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(DSColor.textPrimary)
                .frame(minWidth: 56, minHeight: 56)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(Text("nutrition.target.set"))
        .accessibilityIdentifier("nutrition-target-set")
    }

    private var logButtons: some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
            SecondaryButton("nutrition.quick.text", systemImage: "text.bubble.fill") { onLog(.text) }
                .accessibilityIdentifier("nutrition-log-text")
            PrimaryButton("nutrition.addfood.camera", systemImage: "camera.fill") { onLog(.camera) }
                .accessibilityIdentifier("nutrition-log-camera")
        }
        .dsGlassGroup()
    }

    /// What Apple Health recorded as burned, a heart while it has nothing. The first tap connects Health, a later one explains.
    @ViewBuilder
    private var burnedFigure: some View {
        if model.showsBurned {
            if model.needsHealthConnect {
                Button { Task { await model.connectHealthEnergy() } } label: {
                    figure(nil, "nutrition.summary.burned").frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityHint(Text("nutrition.summary.burned.connect"))
                .accessibilityIdentifier("nutrition-burned-connect")
            } else {
                Button { explainsBurned = true } label: {
                    figure(model.burnedKcal, "nutrition.summary.burned").frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityIdentifier("nutrition-burned")
                .popover(isPresented: $explainsBurned) {
                    Text("nutrition.summary.burned.why").font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true).frame(width: 260).padding(Spacing.md)
                        .presentationCompactAdaptation(.popover)
                        .accessibilityIdentifier("nutrition-burned-why")
                }
            }
        }
    }

    /// Small enough that four digits stand clear of the gauge. Without a number the heart of Health stands on its line.
    private func figure(_ kcal: Double?, _ title: LocalizedStringKey) -> some View {
        VStack(spacing: Spacing.xxs) {
            Group {
                if let kcal {
                    Text(verbatim: Int(kcal.rounded()).formatted(.number.locale(locale))).lineLimit(1).minimumScaleFactor(0.8)
                } else {
                    Text(Image(systemName: "heart.fill")).accessibilityHidden(true)
                }
            }
            .font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
            Text(title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .frame(minWidth: 56)
        .accessibilityElement(children: .combine)
    }

    private struct News {
        var icon: String
        var text: LocalizedStringKey
        /// Something to look at, not just a fact.
        var stands = true
        var opens: Page = .target

        enum Page { case target, change, checkIn }
    }

    /// The one thing worth saying about the target today, the most important first.
    private var news: News? {
        if let change = model.targetChange, let now = model.target?.values.calories {
            return News(
                icon: now < change.old.calories ? "arrow.down.right" : "arrow.up.right",
                text: "nutrition.target.moved \(change.old.calories) \(now)", opens: .change
            )
        }
        if model.typedTargetIsTooLow, let floor = model.targetFloor {
            return News(icon: "heart.text.square", text: "nutrition.target.belowfloor \(floor)")
        }
        if model.checkInIsReady { return News(icon: "calendar.badge.checkmark", text: "nutrition.target.checkin", opens: .checkIn) }
        if model.goalAsksForNewPlan { return News(icon: "target", text: "nutrition.target.newgoal") }
        if model.targetIsOutdated { return News(icon: "arrow.clockwise", text: "nutrition.target.outdated") }
        if model.target?.mode == .auto, model.trainedOnShownDay { return News(icon: "dumbbell.fill", text: "nutrition.target.trained", stands: false) }
        if model.target?.mode == .auto, let left = model.weightToGoalKg {
            let text = WeightFormat.string(kilograms: left, unit: model.profile?.weightUnit ?? .kilograms, locale: locale)
            return News(icon: "flag.checkered", text: "nutrition.target.togo \(text)", stands: false)
        }
        return nil
    }

    private func targetLine(_ target: NutritionTargetInput) -> some View {
        let news = news
        return Button {
            switch news?.opens ?? .target {
            case .target: onTarget()
            case .change: onChange()
            case .checkIn: onCheckIn()
            }
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: news?.icon ?? (target.mode == .auto ? "wand.and.stars" : "slider.horizontal.3")).accessibilityHidden(true)
                Text(news?.text ?? (target.mode == .auto ? "nutrition.target.fromprofile" : "nutrition.target.fromyou"))
                Image(systemName: "chevron.right").font(DSFont.footnote).accessibilityHidden(true)
            }
            .font(news?.stands == true ? DSFont.footnote.weight(.semibold) : DSFont.footnote)
            .padding(.horizontal, news?.stands == true ? Spacing.md : 0)
            .frame(minHeight: HitTarget.minimum)
            .background { if news?.stands == true { DSButtonShape().fill(tint.opacity(0.22)) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .foregroundStyle(news?.stands == true ? DSColor.textPrimary : tint)
        .accessibilityIdentifier("nutrition-target-line")
    }
}
