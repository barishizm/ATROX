import DataKit
import DesignSystem
import SwiftUI

/// A recipe tile: photo, name, time, difficulty and protein per serving.
struct RecipeCard: View {
    let recipe: Recipe
    @Environment(\.locale) private var locale

    var body: some View {
        let name = recipe.text(language: locale.recipeLanguage).name
        VStack(alignment: .leading, spacing: Spacing.sm) {
            RecipePhoto(recipe: recipe, name: name)
                .aspectRatio(4 / 3, contentMode: .fit)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: name)
                    .font(DSFont.headline)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                HStack(spacing: Spacing.xs) {
                    Text("nutrition.recipes.minutes \(recipe.activeMinutes)")
                    Text(verbatim: "·")
                    Text(recipe.difficulty.titleKey)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .font(DSFont.caption)
                .foregroundStyle(DSColor.textSecondary)
                Text("nutrition.recipes.protein \(Int(recipe.perServing.proteinG.rounded()))")
                    .font(DSFont.caption.weight(.semibold))
                    .foregroundStyle(DSColor.accent)
            }
            .padding(.horizontal, Spacing.xs)
        }
        .padding(Spacing.sm)
        .dsGlassFill(cornerRadius: Radius.lg)
        .contentShape(RoundedRectangle(cornerRadius: Radius.lg))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recipe-card-\(recipe.id)")
    }
}

extension RecipeDifficulty {
    var titleKey: LocalizedStringKey { catalogKey("nutrition.recipes.difficulty.", rawValue) }
}

extension RecipeTimeBand {
    var titleKey: LocalizedStringKey { catalogKey("nutrition.recipes.time.", rawValue) }
}

extension DietStyle {
    var recipeTitleKey: LocalizedStringKey { catalogKey("nutrition.recipes.diet.", rawValue) }
}

extension RecipeCourse {
    var titleKey: LocalizedStringKey { catalogKey("nutrition.recipes.course.", rawValue) }
}

/// A String Catalog key built at run time. `LocalizedStringKey("…\(x)")` would turn `x` into a `%@` argument instead.
private func catalogKey(_ prefix: String, _ suffix: String) -> LocalizedStringKey { LocalizedStringKey(prefix + suffix) }

/// Cuisine name key, e.g. `nutrition.recipes.cuisine.TR`.
func cuisineTitleKey(_ code: String) -> LocalizedStringKey { catalogKey("nutrition.recipes.cuisine.", code) }
