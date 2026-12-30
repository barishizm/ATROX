import DataKit
import DesignSystem
import SwiftUI

/// One meal of the shown day: what it came to, what it is made of and its foods; below them what usually belongs to it, one tap away.
struct MealDetailView: View {
    let model: NutritionModel
    let meal: MealType
    let onAdd: () -> Void
    let onEdit: (FoodEntrySnapshot) -> Void
    @Environment(\.locale) private var locale
    /// Logged before and not in this meal yet, the best guess first.
    @State private var usual: [FoodEntryInput] = []
    /// This meal on the last day it was logged; nil as soon as something is in it.
    @State private var previous: (day: Date, foods: [FoodEntryInput])?
    /// Nothing is said to be missing before the diary was asked.
    @State private var hasLooked = false
    @State private var adding: Set<String> = []
    @State private var failed = false
    @State private var isUnderBars = true

    private nonisolated static let photoHeight: CGFloat = 300

    var body: some View {
        let entries = model.entries(for: meal)
        ScrollView {
            VStack(spacing: 0) {
                FadingPhoto(height: Self.photoHeight) { Image(meal.photoName).resizable().scaledToFill() }
                VStack(spacing: Spacing.lg) {
                    MealTotal(meal: meal, eaten: Int(model.calories(for: meal).rounded()), budget: model.mealBudgets?[meal])
                    if !entries.isEmpty { eaten(entries) }
                    if failed { Text("nutrition.save.failed").font(DSFont.footnote).foregroundStyle(DSColor.error) }
                    if let previous {
                        RepeatMealCard(day: previous.day, foods: previous.foods, model: model, isDone: adding.contains("repeat")) {
                            add(previous.foods, id: "repeat", named: LocalizedText.string("nutrition.repeat.name", locale: locale))
                        }
                        .accessibilityIdentifier("meal-repeat")
                        .dsTransition(.opacity)
                    }
                    if !usual.isEmpty { usualFoods.dsTransition(.opacity) }
                    if entries.isEmpty, hasLooked, previous == nil, usual.isEmpty {
                        MascotState(pose: .eat, title: "nutrition.empty.title") {
                            WorkoutQuietButton(title: "nutrition.add.more", systemImage: "plus", action: onAdd)
                        }
                    }
                }
                .padding(.horizontal, Spacing.md)
                // The words begin where the photograph has faded.
                .padding(.top, -(Spacing.xxl + Spacing.md))
                .padding(.bottom, Spacing.lg)
            }
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top < Self.photoHeight - 140
        } action: { _, isUnder in
            withMotion(DSMotion.state) { isUnderBars = isUnder }
        }
        .dsAnimation(DSMotion.move, value: entries.map(\.id))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let undo = model.undo { FoodUndoBar(undo: undo, model: model).dsTransition(.dsDock) }
        }
        .dsAnimation(DSMotion.move, value: model.undo?.id)
        .background(DSColor.background.ignoresSafeArea())
        // On the photograph the name stands over the total.
        .navigationTitle(isUnderBars ? Text(verbatim: "") : Text(meal.titleKey))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(isUnderBars ? .hidden : .automatic, for: .navigationBar)
        .toolbar {
            DSToolbarItem(placement: .primaryAction) {
                Button(action: onAdd) { Image(systemName: "plus") }.accessibilityLabel(Text("nutrition.add.more"))
            }
        }
        .barsOnPhoto(isUnderBars)
        .photoScroll()
        .task(id: entries.map(\.id)) { await look(past: entries) }
        .accessibilityIdentifier("nutrition-meal-detail")
    }

    /// Asked again after every change: what was just logged is no longer offered, what was deleted may be.
    private func look(past entries: [FoodEntrySnapshot]) async {
        let logged = await model.loggedFoods(for: meal), last = await model.previousMeal(meal)
        guard !Task.isCancelled else { return }
        withMotion(DSMotion.state) {
            usual = Array(MealSuggestions.missing(from: entries.map(\.input), of: logged).prefix(5))
            previous = last
            hasLooked = true
        }
    }

    // MARK: Eaten

    @ViewBuilder
    private func eaten(_ entries: [FoodEntrySnapshot]) -> some View {
        let foods = entries.map(\.input)
        Card {
            MacroSplit(
                protein: foods.reduce(0) { $0 + $1.proteinG }, carbs: foods.reduce(0) { $0 + $1.carbsG }, fat: foods.reduce(0) { $0 + $1.fatG }
            )
        }
        ProfileGroup {
            ForEach(entries) { entry in
                if entry.id != entries.first?.id { ProfileDivider(inset: Spacing.md + HitTarget.minimum + Spacing.sm + Spacing.xs) }
                FoodEntryRow(entry: entry, onEdit: { onEdit(entry) }, onDelete: { Task { await model.remove(entry) } })
            }
        }
    }

    // MARK: Usual foods

    private var usualFoods: some View {
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            WorkoutSectionTitle("nutrition.addfood.logged")
            ProfileGroup {
                ForEach(usual, id: \.name) { food in
                    if food.name != usual.first?.name { ProfileDivider(inset: Spacing.md) }
                    usualRow(food)
                }
            }
        }
    }

    private func usualRow(_ food: FoodEntryInput) -> some View {
        HStack(spacing: Spacing.sm) {
            FoodRowWords(food: food).accessibilityElement(children: .combine)
            FoodAddButton(name: food.name, isDone: adding.contains(food.name)) { add([food], id: food.name, named: food.name) }
                .accessibilityIdentifier("meal-add-\(food.name)")
        }
        .padding(.leading, Spacing.md).padding(.trailing, Spacing.sm)
        .padding(.vertical, Spacing.sm)
    }

    private func add(_ foods: [FoodEntryInput], id: String, named name: String) {
        guard adding.insert(id).inserted else { return }
        failed = false
        Task {
            let isSaved = await model.log(foods.map { $0.again(meal: meal, eatenAt: model.moment()) }, named: name)
            adding.remove(id)
            failed = !isSaved
            Haptics.play(isSaved ? .success : .error)
        }
    }
}

/// What of the foods logged before is not on the plate yet.
enum MealSuggestions {
    static func missing(from eaten: [FoodEntryInput], of logged: [FoodEntryInput]) -> [FoodEntryInput] {
        let names = Set(eaten.map { SearchFolding.fold($0.name) })
        return logged.filter { !names.contains(SearchFolding.fold($0.name)) }
    }
}

/// The meal and what it came to, "465 / 525 kcal", in the middle, and how much of its share of the day that is.
private struct MealTotal: View {
    let meal: MealType
    let eaten: Int
    let budget: Int?
    @Environment(\.diaryTint) private var tint
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: Spacing.sm) {
            VStack(spacing: 0) {
                Text(meal.titleKey).font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(eaten, format: .number.locale(locale)).dsHero(.number).foregroundStyle(DSColor.textPrimary)
                        .contentTransition(.numericText(value: Double(eaten)))
                    Text(verbatim: budget.map { "/ \($0.formatted(.number.locale(locale))) kcal" } ?? "kcal")
                        .font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("meal-total")
            }
            if let budget, budget > 0 {
                let share = Double(eaten) / Double(budget)
                MeterBar(fraction: share, tint: share > 1 ? DSColor.warning : tint).frame(maxWidth: 200)
            }
        }
        .frame(maxWidth: .infinity)
        .dsAnimation(DSMotion.move, value: eaten)
    }
}

/// One saved food; tap to edit, long-press for edit and delete.
struct FoodEntryRow: View {
    let entry: FoodEntrySnapshot
    let onEdit: () -> Void
    let onDelete: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: Spacing.sm + 4) {
                if !typeSize.isAccessibilitySize { thumbnail(entry.input) }
                FoodRowWords(food: entry.input)
                ProfileChevron()
            }
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm + 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .contextMenu {
            Button(action: onEdit) { Label("nutrition.entry.edit", systemImage: "pencil") }
            Button(role: .destructive, action: onDelete) { Label("nutrition.entry.delete", systemImage: "trash") }.tint(DSColor.error)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("nutrition.entry.hint"))
    }

    @ViewBuilder
    private func thumbnail(_ input: FoodEntryInput) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
        if let data = input.thumbnail, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: HitTarget.minimum, height: HitTarget.minimum)
                .clipShape(shape).accessibilityHidden(true)
        } else {
            Image(systemName: input.source.systemImage).foregroundStyle(DSColor.textSecondary)
                .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                .background(DSColor.surfaceOverlay, in: shape).accessibilityHidden(true)
        }
    }
}

/// Name and macros of a food, and at the end of the line its calories.
private struct FoodRowWords: View {
    let food: FoodEntryInput
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: food.name).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.leading)
                MacroLine(protein: food.proteinG, carbs: food.carbsG, fat: food.fatG, grams: food.grams)
                    .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("nutrition.addfood.kcal \(Int(food.calories.rounded()))").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                .lineLimit(1).fixedSize()
        }
        .frame(minHeight: HitTarget.minimum)
    }
}
