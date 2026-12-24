import DataKit
import DesignSystem
import SwiftUI

/// One ingredient on the recipe page: a tick-off circle, the name with its size or cut, and the cooking amount in its
/// kitchen unit (4 pcs, 2 cloves, 400 ml, 1.2 kg). Units that are not a weight also show their grams, for the scale.
struct RecipeIngredientRow: View {
    let recipe: Recipe
    let ingredient: RecipeIngredient
    let servings: Int
    let usesPounds: Bool
    @Binding var checked: Bool
    @Environment(\.locale) private var locale

    private var language: String { locale.recipeLanguage }
    private var scale: Double { recipe.scale(servings: servings) }
    private var measure: RecipeMeasure { ingredient.measure(scale: scale) }
    private var grams: Double { recipe.grams(of: ingredient, servings: servings) }

    var body: some View {
        Button {
            Haptics.play(.selection)
            withMotion(DSMotion.state) { checked.toggle() }
        } label: {
            HStack(alignment: .center, spacing: Spacing.md) {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(DSFont.icon(.large, weight: .regular))
                    .foregroundStyle(checked ? DSColor.accent : DSColor.textTertiary)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: ingredient.name[language] ?? ingredient.name["en"] ?? ingredient.id)
                        .font(DSFont.body.weight(.medium))
                        .foregroundStyle(checked ? DSColor.textTertiary : DSColor.textPrimary)
                        .strikethrough(checked, color: DSColor.textTertiary)
                    if let secondary { secondary.font(DSFont.footnote).foregroundStyle(DSColor.textSecondary) }
                }
                Spacer(minLength: Spacing.sm)
                amountLabel
                    .font(DSFont.numericSmall)
                    .foregroundStyle(checked ? DSColor.textTertiary : DSColor.textPrimary)
                    .padding(.horizontal, Spacing.sm + 2)
                    .padding(.vertical, Spacing.xs + 1)
                    .background(DSColor.surfaceRaised.opacity(checked ? 0.4 : 1), in: Capsule())
                    .contentTransition(.numericText())
            }
            .padding(.vertical, Spacing.sm + 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(checked ? .isSelected : [])
        .accessibilityIdentifier("recipe-ingredient-\(ingredient.id)")
    }

    /// The cooking amount; weights follow the user's unit setting.
    @ViewBuilder private var amountLabel: some View {
        if usesPounds, measure.unit.isMass {
            Text("nutrition.recipes.ounces \(ounces)")
        } else {
            Text(measure.labelKey(locale: locale))
        }
    }

    private var ounces: String {
        ingredient.ounces(grams: grams).formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }

    /// Size or cut, the household measure when the recipe is at its own serving count, and grams for non-weight units.
    private var secondary: Text? {
        var parts: [Text] = []
        if let detail = ingredient.detail?[language] ?? ingredient.detail?["en"] { parts.append(Text(verbatim: detail)) }
        // The household note is written for the recipe's own serving count.
        if servings == recipe.servings, let note = ingredient.note?[language] ?? ingredient.note?["en"] {
            parts.append(Text(verbatim: note))
        }
        if !measure.unit.isMass {
            parts.append(usesPounds ? Text("nutrition.recipes.approx.ounces \(ounces)")
                : Text("nutrition.recipes.approx.grams \(max(1, Int(grams.rounded())))"))
        }
        guard var line = parts.first else { return nil }
        for part in parts.dropFirst() { line = Text("nutrition.recipes.joined \(line) \(part)") }
        return line
    }
}

extension RecipeMeasure {
    /// The amount with its unit's label from the String Catalog, singular for one or less ("1 clove", "½ clove").
    func labelKey(locale: Locale) -> LocalizedStringKey {
        let value = amountText(locale: locale)
        let one = isSingular
        switch unit {
        case .gram: return "nutrition.recipes.unit.g \(value)"
        case .kilogram: return "nutrition.recipes.unit.kg \(value)"
        case .milliliter: return "nutrition.recipes.unit.ml \(value)"
        case .liter: return "nutrition.recipes.unit.l \(value)"
        case .centimeter: return "nutrition.recipes.unit.cm \(value)"
        case .piece: return one ? "nutrition.recipes.unit.piece.one \(value)" : "nutrition.recipes.unit.piece \(value)"
        case .clove: return one ? "nutrition.recipes.unit.clove.one \(value)" : "nutrition.recipes.unit.clove \(value)"
        case .bunch: return one ? "nutrition.recipes.unit.bunch.one \(value)" : "nutrition.recipes.unit.bunch \(value)"
        case .can: return one ? "nutrition.recipes.unit.can.one \(value)" : "nutrition.recipes.unit.can \(value)"
        case .stalk: return one ? "nutrition.recipes.unit.stalk.one \(value)" : "nutrition.recipes.unit.stalk \(value)"
        case .sheet: return one ? "nutrition.recipes.unit.sheet.one \(value)" : "nutrition.recipes.unit.sheet \(value)"
        case .leaf: return one ? "nutrition.recipes.unit.leaf.one \(value)" : "nutrition.recipes.unit.leaf \(value)"
        case .fillet: return one ? "nutrition.recipes.unit.fillet.one \(value)" : "nutrition.recipes.unit.fillet \(value)"
        case .pack: return one ? "nutrition.recipes.unit.pack.one \(value)" : "nutrition.recipes.unit.pack \(value)"
        }
    }
}

extension RecipeUnit {
    /// The unit's name for the admin editor's picker.
    var pickerKey: LocalizedStringKey { LocalizedStringKey("nutrition.recipes.unitName." + rawValue) }
}
