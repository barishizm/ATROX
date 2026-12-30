import DataKit
import DesignSystem
import SwiftUI

/// A recipe as its photograph, like the meals of the diary: the time on top, name, calories and protein per serving on the dark lower
/// part. `featured` is the wider "For you" card, which also says when it is eaten and how hard it is.
struct RecipeCard: View {
    let recipe: Recipe
    var featured = false
    @Environment(\.locale) private var locale

    private var name: String { recipe.text(language: locale.recipeLanguage).name }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        RecipePhoto(recipe: recipe, name: name, cornerRadius: Radius.lg)
            .aspectRatio(4 / 5, contentMode: .fit)
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.3), .init(color: .black.opacity(0.55), location: 0.62), .init(color: .black.opacity(0.9), location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .clipShape(shape)
            }
            .overlay(alignment: .topLeading) { timeBadge.padding(Spacing.sm) }
            .overlay(alignment: .bottomLeading) { words.padding(featured ? Spacing.md : Spacing.sm + 4) }
            .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 1))
            .contentShape(shape)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("recipe-card-\(recipe.id)")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if featured {
                HStack(spacing: Spacing.xs) {
                    Text(recipe.course.titleKey)
                    Text(verbatim: "·")
                    Text(recipe.difficulty.titleKey)
                }
                .font(DSFont.footnote)
                .foregroundStyle(.white.opacity(0.75))
            }
            Text(verbatim: name)
                .font(DSFont.headline)
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            stats
        }
    }

    /// Cooking time on a dark pill, readable on any photo.
    private var timeBadge: some View {
        Label("nutrition.recipes.minutes \(recipe.activeMinutes)", systemImage: "clock.fill")
            .font(DSFont.footnote.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(1).fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
    }

    private var stats: some View {
        HStack(spacing: Spacing.sm) {
            Label("nutrition.recipes.kcal \(recipe.perServing.kcal)", systemImage: "flame.fill")
                .labelStyle(TintedIconLabelStyle(tint: .white.opacity(0.7)))
            let protein = Int(recipe.perServing.proteinG.rounded())
            ViewThatFits(in: .horizontal) {
                Label("nutrition.recipes.protein \(protein)", systemImage: "bolt.fill")
                // On a small phone, as in the diary: "P 14".
                Label {
                    HStack(spacing: Spacing.xxs) { Text("nutrition.macro.short.protein"); Text(verbatim: "\(protein)") }
                } icon: {
                    Image(systemName: "bolt.fill")
                }
                    .accessibilityLabel("nutrition.recipes.protein \(protein)")
            }
            .labelStyle(TintedIconLabelStyle(tint: .white.opacity(0.7)))
        }
        .font(DSFont.footnote.weight(.semibold))
        .foregroundStyle(.white.opacity(0.85))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

/// A label whose icon has its own colour and sits close to the text.
private struct TintedIconLabelStyle: LabelStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.foregroundStyle(tint).imageScale(.small)
            configuration.title
        }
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
