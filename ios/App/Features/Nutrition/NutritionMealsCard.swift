import DataKit
import DesignSystem
import SwiftUI

/// The four meals as photographs, two by two, each with what it has taken of its share of the day; "+" adds food to that meal.
struct NutritionMealsGrid: View {
    let model: NutritionModel
    let onOpen: (MealType) -> Void
    let onAdd: (MealType) -> Void
    /// Shorter tiles for a short page.
    var compact = false
    @Environment(\.diaryTint) private var tint
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if compact, !typeSize.isAccessibilitySize {
                // One row to swipe through: two rows do not fit on a short page.
                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.sm + 2) {
                        ForEach(MealType.allCases, id: \.self) { tile($0).containerRelativeFrame(.horizontal) { width, _ in width * 0.44 } }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            } else {
                let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.sm + 2), count: typeSize.isAccessibilitySize ? 1 : 2)
                LazyVGrid(columns: columns, spacing: Spacing.sm + 2) {
                    ForEach(MealType.allCases, id: \.self) { tile($0) }
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .screenIdentifier("nutrition-meals")
    }

    private func tile(_ meal: MealType) -> some View {
        let eaten = Int(model.calories(for: meal).rounded())
        let budget = model.mealBudgets?[meal]
        let share = budget.map { Double(eaten) / Double(max($0, 1)) }
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        return Button { onOpen(meal) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                Text(meal.titleKey).font(DSFont.headline.weight(.bold)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(typeSize.isAccessibilitySize ? 0.5 : 0.8)
                    // The largest text reaches up to the add button.
                    .padding(.trailing, typeSize.isAccessibilitySize ? HitTarget.minimum : 0)
                Text(verbatim: budget.map { "\(eaten) / \($0) kcal" } ?? "\(eaten) kcal")
                    .font(DSFont.footnote.weight(.medium)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
                    .contentTransition(.numericText(value: Double(eaten)))
            }
            .padding(.horizontal, Spacing.sm + 4).padding(.vertical, Spacing.sm + 2)
            .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? 150 : compact ? 88 : 102, alignment: .leading)
            .background {
                Color.black
                    .overlay { Image(meal.photoName).resizable().scaledToFill().offset(y: -Spacing.sm).scaleEffect(1.12) }
                    .overlay {
                        LinearGradient(colors: [.black.opacity(0), .black.opacity(0.92)], startPoint: UnitPoint(x: 0.5, y: 0.2), endPoint: .bottom)
                    }
            }
            .overlay(alignment: .bottomLeading) { if let share, share > 0 { meter(share) } }
            .clipShape(shape)
            .dsCardShadow(Color.black, in: shape)
            .overlay(shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1
            ))
            // One picture for the press to shrink: a swipe up mostly starts on a tile, and each part of it was painted anew per frame.
            .compositingGroup()
            .contentShape(shape)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("nutrition-meal-\(meal.rawValue)")
        .overlay(alignment: .topTrailing) { addButton(meal) }
    }

    private func addButton(_ meal: MealType) -> some View {
        Button { onAdd(meal) } label: {
            Image(systemName: "plus").font(DSFont.icon(.regular, weight: .bold))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: 36, height: 36).dsGlassChip(isOn: true, in: Circle())
                // On a dark photograph in either appearance.
                .environment(\.colorScheme, .dark)
            .frame(width: HitTarget.minimum + 6, height: HitTarget.minimum + 6)
            .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        .accessibilityLabel(Text("\(Text("nutrition.add.more")), \(Text(meal.titleKey))"))
        .accessibilityIdentifier("nutrition-add-\(meal.rawValue)")
    }

    /// How much of the meal's share is eaten, along the tile's lower edge.
    private func meter(_ share: Double) -> some View {
        GeometryReader { proxy in
            Rectangle().fill(share > 1 ? DSColor.warning : tint)
                .frame(width: proxy.size.width * min(share, 1), height: 4)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .dsAnimation(DSMotion.draw, value: share)
        }
        .accessibilityHidden(true)
    }
}
