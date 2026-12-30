import DataKit
import DesignSystem
import SwiftUI

/// The recipe page template every recipe uses: a full-bleed photo, quick facts, per-serving macros, scalable
/// ingredients in kitchen units that can be ticked off, steps that can be ticked off, cooking mode, a tip, and a
/// button that logs one serving to the diary.
struct RecipeDetailView: View {
    let recipe: Recipe
    let nutrition: NutritionModel
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(AppContainer.self) private var container
    @State private var editing = false
    @State private var servings: Int
    @State private var choosingMeal = false
    @State private var saving = false
    @State private var added = false
    @State private var failed = false
    @State private var cooking = false
    @State private var checkedIngredients: Set<Int> = []
    @State private var doneSteps: Set<Int> = []
    @State private var titleVisible = false

    private nonisolated static let heroHeight: CGFloat = 380

    init(recipe: Recipe, nutrition: NutritionModel) {
        self.recipe = recipe
        self.nutrition = nutrition
        _servings = State(initialValue: recipe.servings)
    }

    private var text: RecipeText { recipe.text(language: locale.recipeLanguage) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    header
                    facts
                    macros
                    ingredients
                    steps
                    if let tip = text.tip { tipCard(tip) }
                    Text("nutrition.recipes.sources")
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textTertiary)
                }
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.md)
                .padding(.bottom, Spacing.xl)
            }
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > Self.heroHeight - 120
        } action: { _, visible in
            withMotion(DSMotion.state) { titleVisible = visible }
        }
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(Text(verbatim: titleVisible ? text.name : ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(titleVisible ? .automatic : .hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) { addBar }
        .toolbar {
            if container.isAdmin, container.contentRemote != nil {
                DSToolbarItem(placement: .primaryAction) {
                    Button("admin.recipe.edit", systemImage: "pencil") { editing = true }.accessibilityIdentifier("admin-edit-recipe")
                }
            }
        }
        .sheet(isPresented: $editing) {
            if let remote = container.contentRemote {
                RecipeEditorView(existing: recipe, remote: remote, store: container.contentStore) { dismiss() }
            }
        }
        .fullScreenCover(isPresented: $cooking) { RecipeCookingView(name: text.name, steps: text.steps) }
        .confirmationDialog("nutrition.recipes.add.meal", isPresented: $choosingMeal, titleVisibility: .visible) {
            ForEach(MealType.allCases, id: \.self) { meal in
                Button(meal.titleKey) { Task { await add(to: meal) } }
            }
        }
        .barsOnPhoto(!titleVisible)
        .photoScroll()
        .accessibilityIdentifier("recipe-detail-\(recipe.id)")
    }

    // MARK: Hero

    private var hero: some View {
        FadingPhoto(height: Self.heroHeight) { RecipePhoto(recipe: recipe, name: text.name, cornerRadius: 0) }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(verbatim: text.name)
                .dsHero(.title)
                .foregroundStyle(DSColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: Spacing.xs) {
                Text(cuisineTitleKey(recipe.cuisine))
                Text(verbatim: "·").accessibilityHidden(true)
                Text(recipe.course.titleKey)
            }
            .font(DSFont.subheadline.weight(.semibold))
            .foregroundStyle(DSColor.textPrimary)
            Text(verbatim: text.summary)
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if recipe.diet != .anything || recipe.wait != nil {
                HStack(spacing: Spacing.sm) {
                    if recipe.diet != .anything {
                        TagChip(recipe.diet.recipeTitleKey, systemImage: "leaf.fill", style: .success)
                    }
                    if let wait = recipe.wait {
                        TagChip(wait.titleKey, systemImage: wait == .overnight ? "moon.zzz.fill" : "timer", style: .highlight)
                    }
                }
                .padding(.top, Spacing.xxs)
            }
        }
        .padding(.top, -Spacing.xl)
    }

    // MARK: Facts

    private var facts: some View {
        HStack(spacing: 0) {
            fact("clock.fill", value: Text("nutrition.recipes.minutes \(recipe.activeMinutes)"), label: "nutrition.recipes.fact.time")
            factDivider
            fact("flame.fill", value: Text(verbatim: "\(recipe.perServing.kcal)"), label: "nutrition.recipes.macro.kcal")
            factDivider
            fact("chart.bar.fill", value: Text(recipe.difficulty.titleKey), label: "nutrition.recipes.filter.difficulty")
            factDivider
            fact("person.2.fill", value: Text(verbatim: "\(recipe.servings)"), label: "nutrition.recipes.fact.servings")
        }
        // Four figures share one line.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.vertical, Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityIdentifier("recipe-facts")
    }

    private func fact(_ systemImage: String, value: Text, label: LocalizedStringKey) -> some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: systemImage).font(DSFont.icon(.regular, weight: .regular)).foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
            value.font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var factDivider: some View {
        Rectangle().fill(DSColor.separator).frame(width: 1, height: 36)
    }

    // MARK: Macros

    private var macros: some View {
        let serving = recipe.perServing
        return Card {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(alignment: .firstTextBaseline) {
                    Text("nutrition.recipes.perServing").dsLabel()
                    Spacer()
                    Text("nutrition.recipes.kcal \(serving.kcal)")
                        .font(DSFont.numericSmall)
                        .foregroundStyle(DSColor.textPrimary)
                }
                MacroSplit(protein: serving.proteinG, carbs: serving.carbsG, fat: serving.fatG)
            }
        }
        .accessibilityIdentifier("recipe-macros")
    }

    // MARK: Ingredients

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    sectionTitle("nutrition.recipes.ingredients")
                    Text("nutrition.recipes.ingredients.count \(recipe.ingredients.count)")
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                servingsControl
            }
            VStack(spacing: 0) {
                ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { index, ingredient in
                    if index > 0 { Divider().overlay(DSColor.separator) }
                    RecipeIngredientRow(
                        recipe: recipe, ingredient: ingredient, servings: servings,
                        usesPounds: nutrition.profile?.weightUnit == .pounds,
                        checked: Binding(
                            get: { checkedIngredients.contains(index) },
                            set: { if $0 { checkedIngredients.insert(index) } else { checkedIngredients.remove(index) } }
                        )
                    )
                }
            }
            .padding(.horizontal, Spacing.md)
            .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        }
    }

    /// − 2 servings + : scales every ingredient amount.
    private var servingsControl: some View {
        HStack(spacing: 0) {
            servingsButton("minus", label: "nutrition.recipes.servings.fewer", enabled: servings > 1) { servings -= 1 }
            Text("nutrition.recipes.servings \(servings)")
                .font(DSFont.subheadline.weight(.semibold))
                .foregroundStyle(DSColor.textPrimary)
                .contentTransition(.numericText(value: Double(servings)))
                .frame(minWidth: 84)
            servingsButton("plus", label: "nutrition.recipes.servings.more", enabled: servings < 12) { servings += 1 }
        }
        .padding(Spacing.xxs)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recipe-servings")
    }

    private func servingsButton(_ systemImage: String, label: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.play(.selection)
            withMotion(DSMotion.move) { action() }
        } label: {
            Image(systemName: systemImage)
                .font(DSFont.icon(.regular, weight: .bold))
                .foregroundStyle(enabled ? DSColor.accent : DSColor.textTertiary)
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text(label))
    }

    // MARK: Steps

    private var steps: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .center) {
                sectionTitle("nutrition.recipes.steps")
                Spacer()
                Button {
                    Haptics.play(.medium)
                    cooking = true
                } label: {
                    Label("nutrition.recipes.cook.start", systemImage: "play.fill")
                }
                .buttonStyle(.dsGlass(.primary, size: .compact))
                .disabled(text.steps.isEmpty)
                .accessibilityIdentifier("recipe-cook-start")
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(text.steps.enumerated()), id: \.offset) { index, step in
                    stepRow(index: index, step: step, isLast: index == text.steps.count - 1)
                }
            }
        }
    }

    private func stepRow(index: Int, step: String, isLast: Bool) -> some View {
        let done = doneSteps.contains(index)
        return Button {
            Haptics.play(.selection)
            withMotion(DSMotion.state) {
                if done { doneSteps.remove(index) } else { doneSteps.insert(index) }
            }
        } label: {
            HStack(alignment: .top, spacing: Spacing.md) {
                VStack(spacing: 0) {
                    ZStack {
                        Circle().fill(done ? DSColor.success : DSColor.surfaceOverlay)
                        if done {
                            Image(systemName: "checkmark").font(DSFont.icon(.small, weight: .bold)).foregroundStyle(DSColor.onAccent)
                        } else {
                            Text(verbatim: "\(index + 1)").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                        }
                    }
                    .frame(width: 30, height: 30)
                    if !isLast {
                        Rectangle().fill(DSColor.separator).frame(width: 2).frame(maxHeight: .infinity)
                    }
                }
                .accessibilityHidden(true)
                Text(verbatim: step)
                    .font(DSFont.body)
                    .foregroundStyle(done ? DSColor.textTertiary : DSColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                    .padding(.bottom, isLast ? 0 : Spacing.lg)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(done ? .isSelected : [])
        .accessibilityIdentifier("recipe-step-\(index + 1)")
    }

    private func tipCard(_ tip: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            Image(systemName: "lightbulb.max.fill")
                .font(DSFont.icon(.large, weight: .regular))
                .foregroundStyle(DSColor.textPrimary)
                .frame(width: 40, height: 40)
                .background(DSColor.surfaceOverlay, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("nutrition.recipes.tip").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Text(verbatim: tip).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }

    private func sectionTitle(_ key: LocalizedStringKey) -> some View {
        Text(key).font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
    }

    // MARK: Add to diary

    private var addBar: some View {
        VStack(spacing: Spacing.xs) {
            if failed {
                Text("nutrition.recipes.add.failed").font(DSFont.footnote).foregroundStyle(DSColor.error)
            }
            PrimaryButton(added ? "nutrition.recipes.added" : "nutrition.recipes.add", systemImage: added ? "checkmark" : "plus", isLoading: saving) {
                // Not `.disabled`: that dims the bar and lets the page show through it.
                if !added && !saving { choosingMeal = true }
            }
            .accessibilityIdentifier("recipe-add-to-diary")
        }
        .pinnedAction()
    }

    private func add(to meal: MealType) async {
        saving = true
        failed = false
        let input = recipe.entryInput(servings: 1, language: locale.recipeLanguage, meal: meal, eatenAt: nutrition.moment())
        let ok = await nutrition.save(input)
        saving = false
        if ok {
            Haptics.play(.success)
            added = true
            try? await Task.sleep(for: .seconds(2))
            added = false
        } else {
            Haptics.play(.error)
            failed = true
        }
    }
}

extension RecipeWait {
    var titleKey: LocalizedStringKey { LocalizedStringKey("nutrition.recipes.wait." + rawValue) }
}
