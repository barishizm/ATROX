import DataKit
import DesignSystem
import SwiftUI

/// The Recipes tab: a "For you" row from the kitchen questions, filter chips and every recipe in a grid.
struct RecipesView: View {
    @Bindable var model: RecipesModel
    let nutrition: NutritionModel
    /// Opens the kitchen questions.
    let onKitchen: () -> Void
    @State private var openID: String?
    @Environment(AppContainer.self) private var container
    @State private var editing = false
    @State private var fixingFood = false

    @Environment(\.dynamicTypeSize) private var typeSize
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: Spacing.md), count: typeSize.isAccessibilitySize ? 1 : 2) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if container.isAdmin, container.contentRemote != nil { adminBar }
                if model.preferences == nil {
                    kitchenCard
                } else if !model.forYou.isEmpty {
                    forYou
                }
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("nutrition.recipes.all").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("nutrition.recipes.count \(model.visible.count)")
                            .font(DSFont.subheadline.weight(.semibold))
                            .foregroundStyle(DSColor.textSecondary)
                            .contentTransition(.numericText(value: Double(model.visible.count)))
                    }
                    filters
                }
                .padding(.horizontal, Spacing.md)
                grid.padding(.horizontal, Spacing.md)
            }
            // The same 24 pt under the switch as on the diary.
            .padding(.top, Spacing.md).padding(.bottom, Spacing.sm)
        }
        .scrollIndicators(.hidden)
        .navigationDestination(item: $openID) { id in
            if let recipe = model.all.first(where: { $0.id == id }) {
                RecipeDetailView(recipe: recipe, nutrition: nutrition)
            }
        }
        .sheet(isPresented: $editing) {
            if let remote = container.contentRemote {
                RecipeEditorView(existing: nil, remote: remote, store: container.contentStore) { Task { await model.loadRemote() } }
            }
        }
        .sheet(isPresented: $fixingFood) {
            if let remote = container.contentRemote {
                FoodEditorView(remote: remote, store: container.contentStore, lookup: container.packagedFoods) {}
            }
        }
        .screenIdentifier("nutrition-recipes")
    }

    /// Shown to admin accounts only; the server checks the role again on every save.
    private var adminBar: some View {
        HStack(spacing: Spacing.sm) {
            SecondaryButton("admin.recipe.new", systemImage: "plus") { editing = true }
                .accessibilityIdentifier("admin-new-recipe")
            SecondaryButton("admin.food.title", systemImage: "barcode") { fixingFood = true }
                .accessibilityIdentifier("admin-fix-food")
        }
        .padding(.horizontal, Spacing.md)
    }

    // MARK: For you

    private var forYou: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("nutrition.recipes.forYou").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("nutrition.recipes.forYou.subtitle").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
            .padding(.horizontal, Spacing.md)
            ScrollView(.horizontal) {
                LazyHStack(spacing: Spacing.md) {
                    ForEach(model.forYou) { recipe in
                        Button { openID = recipe.id } label: { RecipeCard(recipe: recipe, featured: true) }
                            .buttonStyle(RecipePressStyle())
                            .containerRelativeFrame(.horizontal) { width, _ in min(width * 0.66, 280) }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, Spacing.md)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            // The shadows reach past the row.
            .scrollClipDisabled()
        }
        .accessibilityIdentifier("recipes-for-you")
    }

    private var kitchenCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("nutrition.recipes.quiz.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("nutrition.recipes.quiz.message").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
                SecondaryButton("nutrition.recipes.quiz.action", systemImage: "frying.pan") { onKitchen() }
                    .accessibilityIdentifier("recipes-kitchen")
            }
        }
        .padding(.horizontal, Spacing.md)
        .accessibilityIdentifier("recipes-quiz-card")
    }

    // MARK: Filters

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.sm) {
                // Until they are answered the questions have a card of their own.
                if model.preferences != nil { kitchenChip }
                chip("nutrition.recipes.filter.time", value: model.filter.band?.titleKey) {
                    Picker(selection: $model.filter.band) {
                        Text("nutrition.recipes.filter.any").tag(RecipeTimeBand?.none)
                        ForEach([RecipeTimeBand.quick, .medium], id: \.self) { Text($0.titleKey).tag(Optional($0)) }
                    } label: { EmptyView() }
                }
                chip("nutrition.recipes.filter.difficulty", value: model.filter.difficulty?.titleKey) {
                    Picker(selection: $model.filter.difficulty) {
                        Text("nutrition.recipes.filter.any").tag(RecipeDifficulty?.none)
                        ForEach([RecipeDifficulty.easy, .medium], id: \.self) { Text($0.titleKey).tag(Optional($0)) }
                    } label: { EmptyView() }
                }
                chip("nutrition.recipes.filter.diet", value: model.filter.diet?.recipeTitleKey) {
                    Picker(selection: $model.filter.diet) {
                        Text("nutrition.recipes.filter.any").tag(DietStyle?.none)
                        ForEach([DietStyle.vegetarian, .vegan], id: \.self) { Text($0.recipeTitleKey).tag(Optional($0)) }
                    } label: { EmptyView() }
                }
                chip("nutrition.recipes.filter.cuisine", value: model.filter.cuisine.map(cuisineTitleKey)) {
                    Picker(selection: $model.filter.cuisine) {
                        Text("nutrition.recipes.filter.any").tag(String?.none)
                        ForEach(model.cuisines, id: \.self) { Text(cuisineTitleKey($0)).tag(Optional($0)) }
                    } label: { EmptyView() }
                }
                if !model.filter.isEmpty {
                    Button("nutrition.recipes.filter.reset") { model.filter = RecipeFilter() }
                        .font(DSFont.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.accent)
                }
            }
            .dsGlassGroup()
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private var kitchenChip: some View {
        Button(action: onKitchen) {
            Label("nutrition.kitchen.title", systemImage: "frying.pan")
                .font(DSFont.subheadline.weight(.semibold))
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: 36)
                .dsGlassChip(isOn: false)
                .frame(minHeight: HitTarget.minimum)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("recipes-kitchen-edit")
    }

    private func chip<Content: View>(
        _ title: LocalizedStringKey, value: LocalizedStringKey?, @ViewBuilder content: () -> Content
    ) -> some View {
        Menu {
            content()
        } label: {
            HStack(spacing: Spacing.xs) {
                Text(value ?? title)
                Image(systemName: "chevron.down").font(DSFont.icon(.tiny, weight: .bold))
            }
            .font(DSFont.subheadline.weight(.semibold))
            .padding(.horizontal, Spacing.md)
            .frame(minHeight: 36)
            .dsGlassChip(isOn: value != nil)
            .frame(minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(title))
        .accessibilityValue(value.map { Text($0) } ?? Text(verbatim: ""))
    }

    // MARK: Grid

    @ViewBuilder private var grid: some View {
        let recipes = model.visible
        if recipes.isEmpty {
            EmptyState(systemImage: "line.3.horizontal.decrease", title: "nutrition.recipes.none.title", message: "nutrition.recipes.none.message")
        } else {
            LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.md) {
                ForEach(recipes) { recipe in
                    Button { openID = recipe.id } label: { RecipeCard(recipe: recipe) }
                        .buttonStyle(RecipePressStyle())
                }
            }
        }
    }
}

/// Cards shrink a little while pressed.
private struct RecipePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .dsAnimation(DSMotion.state, value: configuration.isPressed)
    }
}
