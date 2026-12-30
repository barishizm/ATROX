import DataKit
import DesignSystem
import SwiftUI

// Food that was eaten before, one tap away: in the "+" of a meal and on the meal's own page.

/// "+" that turns into a tick for a moment once the food is in the diary.
struct FoodAddMark: View {
    let isDone: Bool

    var body: some View {
        ZStack {
            Image(systemName: "plus.circle").foregroundStyle(DSColor.accent)
                .opacity(isDone ? 0 : 1).scaleEffect(isDone ? 0.4 : 1)
            Image(systemName: "checkmark.circle.fill").foregroundStyle(DSColor.success)
                .opacity(isDone ? 1 : 0).scaleEffect(isDone ? 1 : 0.4)
        }
        .font(DSFont.icon(.huge, weight: .regular))
        .dsAnimation(DSMotion.celebrate, value: isDone)
        .frame(width: HitTarget.minimum, height: HitTarget.minimum)
        .accessibilityHidden(true)
    }
}

struct FoodAddButton: View {
    let name: String
    let isDone: Bool
    let action: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        Button(action: action) { FoodAddMark(isDone: isDone) }
            .buttonStyle(.plain).allowsHitTesting(!isDone)
            .accessibilityLabel(
                Text(verbatim: "\(LocalizedText.string(isDone ? "nutrition.addfood.added" : "nutrition.addfood.add", locale: locale)), \(name)")
            )
    }
}

/// The same meal of another day, to log as a whole.
struct RepeatMealCard: View {
    let day: Date
    let foods: [FoodEntryInput]
    let model: NutritionModel
    var isDone = false
    let action: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let isYesterday = model.calendar.date(byAdding: .day, value: 1, to: day) == model.calendar.startOfDay(for: model.day)
        let weekday = WeekdayNames.full(model.calendar.component(.weekday, from: day), locale: locale)
        let calories = Int(foods.reduce(0) { $0 + $1.calories }.rounded())
        return Button(action: action) {
            HStack(spacing: Spacing.md) {
                ProfileIcon(systemImage: "arrow.trianglehead.2.clockwise")
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(isYesterday ? "nutrition.repeat.yesterday" : "nutrition.repeat.day \(weekday)")
                        .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Text(verbatim: foods.map(\.name).formatted(.list(type: .and, width: .narrow).locale(locale)))
                        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: Spacing.sm)
                Text("nutrition.addfood.kcal \(calories)").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                // The gap to the edge is that of the rows below it, which bring their own "+".
                FoodAddMark(isDone: isDone).padding(.leading, -Spacing.sm)
            }
            .padding(.leading, Spacing.md).padding(.trailing, Spacing.sm).padding(.vertical, Spacing.sm + 4)
            .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityElement(children: .combine)
    }
}
