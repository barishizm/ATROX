import DataKit
import DesignSystem
import SwiftUI

/// The recipe page template every recipe uses: photo, tags, per-serving macros, scalable ingredients, steps, a tip,
/// and a button that logs one serving to the diary.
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

    init(recipe: Recipe, nutrition: NutritionModel) {
        self.recipe = recipe
        self.nutrition = nutrition
        _servings = State(initialValue: recipe.servings)
    }

    private var text: RecipeText { recipe.text(language: locale.recipeLanguage) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                RecipePhoto(recipe: recipe, name: text.name, cornerRadius: Radius.xl)
                    .frame(height: 260)
                header
                macros
                ingredients
                steps
                if let tip = text.tip { tipCard(tip) }
                Text("nutrition.recipes.sources")
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textTertiary)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.hidden)
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(Text(verbatim: text.name))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { addBar }
        .toolbar {
            if container.isAdmin, container.contentRemote != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("admin.recipe.edit", systemImage: "pencil") { editing = true }.accessibilityIdentifier("admin-edit-recipe")
                }
            }
        }
        .sheet(isPresented: $editing) {
            if let remote = container.contentRemote {
                RecipeEditorView(existing: recipe, remote: remote, store: container.contentStore) { dismiss() }
            }
        }
        .confirmationDialog("nutrition.recipes.add.meal", isPresented: $choosingMeal, titleVisibility: .visible) {
            ForEach(MealType.allCases, id: \.self) { meal in
                Button(meal.titleKey) { Task { await add(to: meal) } }
            }
        }
        .accessibilityIdentifier("recipe-detail-\(recipe.id)")
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.xs) {
                Text(verbatim: recipe.cuisineFlag)
                Text(cuisineTitleKey(recipe.cuisine))
                Text(verbatim: "·")
                Text(recipe.course.titleKey)
            }
            .font(DSFont.overline)
            .foregroundStyle(DSColor.textSecondary)
            Text(verbatim: text.name)
                .font(DSFont.display)
                .foregroundStyle(DSColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: text.summary)
                .font(DSFont.callout)
                .foregroundStyle(DSColor.textSecondary)
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.sm) {
                    TagChip("nutrition.recipes.minutes \(recipe.activeMinutes)", systemImage: "clock", style: .accent)
                    TagChip(recipe.difficulty.titleKey, systemImage: "chart.bar.fill")
                    if recipe.diet != .anything {
                        TagChip(recipe.diet.recipeTitleKey, systemImage: "leaf.fill", style: .success)
                    }
                    if let wait = recipe.wait {
                        TagChip(wait.titleKey, systemImage: wait == .overnight ? "moon.zzz.fill" : "timer", style: .highlight)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    // MARK: Macros

    private var macros: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("nutrition.recipes.perServing").dsOverline()
                HStack(alignment: .top) {
                    macro("nutrition.recipes.macro.kcal", value: "\(recipe.perServing.kcal)")
                    macro("nutrition.recipes.macro.protein", value: grams(recipe.perServing.proteinG))
                    macro("nutrition.recipes.macro.carbs", value: grams(recipe.perServing.carbsG))
                    macro("nutrition.recipes.macro.fat", value: grams(recipe.perServing.fatG))
                }
            }
        }
    }

    private func macro(_ title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: value).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
            Text(title).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func grams(_ value: Double) -> String { "\(Int(value.rounded())) g" }

    // MARK: Ingredients

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack {
                sectionTitle("nutrition.recipes.ingredients")
                Spacer()
                Stepper(value: $servings, in: 1...8) {
                    Text("nutrition.recipes.servings \(servings)")
                        .font(DSFont.callout.weight(.semibold))
                        .foregroundStyle(DSColor.textSecondary)
                }
                .fixedSize()
                .accessibilityIdentifier("recipe-servings")
            }
            VStack(spacing: 0) {
                ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { index, ingredient in
                    if index > 0 { Divider().overlay(DSColor.separator) }
                    ingredientRow(ingredient)
                }
            }
            .padding(.horizontal, Spacing.md)
            .dsGlassFill(cornerRadius: Radius.lg)
        }
    }

    private func ingredientRow(_ ingredient: RecipeIngredient) -> some View {
        let language = locale.recipeLanguage
        let amount = recipe.grams(of: ingredient, servings: servings)
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: ingredient.name[language] ?? ingredient.name["en"] ?? ingredient.id)
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textPrimary)
                // The kitchen measure is written for the recipe's own serving count.
                if servings == recipe.servings, let note = ingredient.note?[language] ?? ingredient.note?["en"] {
                    Text(verbatim: note).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                }
            }
            Spacer(minLength: Spacing.md)
            Group {
                if nutrition.profile?.weightUnit == .pounds {
                    Text("nutrition.recipes.ounces \(ingredient.ounces(grams: amount).formatted(.number.precision(.fractionLength(0...2))))")
                } else {
                    Text("nutrition.recipes.grams \(max(1, Int(amount.rounded())))")
                }
            }
            .font(DSFont.numericSmall)
            .foregroundStyle(DSColor.textPrimary)
        }
        .padding(.vertical, Spacing.sm + 2)
        .accessibilityElement(children: .combine)
    }

    // MARK: Steps

    private var steps: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            sectionTitle("nutrition.recipes.steps")
            ForEach(Array(text.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: Spacing.md) {
                    Text(verbatim: "\(index + 1)")
                        .font(DSFont.numericSmall)
                        .foregroundStyle(DSColor.onAccent)
                        .frame(width: 28, height: 28)
                        .background(DSColor.accent, in: Circle())
                        .accessibilityHidden(true)
                    Text(verbatim: step)
                        .font(DSFont.body)
                        .foregroundStyle(DSColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func tipCard(_ tip: String) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Label("nutrition.recipes.tip", systemImage: "lightbulb.fill")
                    .font(DSFont.headline)
                    .foregroundStyle(DSColor.highlight)
                Text(verbatim: tip).font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
            }
        }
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
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
    }

    private func add(to meal: MealType) async {
        saving = true
        failed = false
        let input = recipe.entryInput(servings: 1, language: locale.recipeLanguage, meal: meal, eatenAt: nutrition.now())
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
