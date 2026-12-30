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
            .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? 150 : compact ? 92 : 102, alignment: .leading)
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

/// One saved food; tap to edit, long-press for edit and delete.
struct FoodEntryRow: View {
    let entry: FoodEntrySnapshot
    let onEdit: () -> Void
    let onDelete: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let input = entry.input
        return Button(action: onEdit) {
            Card(padding: Spacing.sm) {
                AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                    thumbnail(input)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(input.name).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.leading)
                        MacroLine(protein: input.proteinG, carbs: input.carbsG, fat: input.fatG, grams: input.grams)
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: Spacing.sm) {
                        Text(verbatim: "\(Int(input.calories.rounded()))").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                        Text("nutrition.unit.kcal").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                    .lineLimit(1).fixedSize()
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(action: onEdit) { Label("nutrition.entry.edit", systemImage: "pencil") }
            Button(role: .destructive, action: onDelete) { Label("nutrition.entry.delete", systemImage: "trash") }.tint(DSColor.error)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("nutrition.entry.hint"))
    }

    @ViewBuilder
    private func thumbnail(_ input: FoodEntryInput) -> some View {
        if let data = input.thumbnail, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)).accessibilityHidden(true)
        } else {
            Image(systemName: input.source.systemImage).frame(width: 44, height: 44).foregroundStyle(DSColor.accent)
                .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)).accessibilityHidden(true)
        }
    }
}

/// Everything logged for one meal on the shown day.
struct MealDetailView: View {
    let model: NutritionModel
    let meal: MealType
    let onAdd: () -> Void
    let onEdit: (FoodEntrySnapshot) -> Void

    var body: some View {
        let entries = model.entries(for: meal)
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if entries.isEmpty {
                    MascotState(pose: .eat, title: "nutrition.empty.title", message: "nutrition.meal.empty")
                        .frame(minHeight: 260)
                }
                ForEach(entries) { entry in
                    FoodEntryRow(entry: entry, onEdit: { onEdit(entry) }, onDelete: { Task { await model.remove(entry) } })
                }
            }
            .padding(Spacing.md)
        }
        .dsAnimation(DSMotion.move, value: entries.map(\.id))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let undo = model.undo, !undo.isAddition { FoodUndoBar(undo: undo, model: model).dsTransition(.dsDock) }
        }
        .dsAnimation(DSMotion.move, value: model.undo?.id)
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(meal.titleKey)
        .toolbar {
            DSToolbarItem(placement: .primaryAction) {
                Button(action: onAdd) { Image(systemName: "plus") }.accessibilityLabel(Text("nutrition.add.more"))
            }
        }
        .accessibilityIdentifier("nutrition-meal-detail")
    }
}
