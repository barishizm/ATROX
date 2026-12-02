import DataKit
import Foundation
import Observation

/// The Recipes tab: the bundled catalog, the quiz-based "For you" row and the filter chips.
@MainActor
@Observable
final class RecipesModel {
    let all: [Recipe]
    /// Cuisines in catalog order, for the cuisine chip.
    let cuisines: [String]
    private(set) var forYou: [Recipe] = []
    /// Nil when the kitchen questions were skipped; the tab then offers the quiz instead of "For you".
    private(set) var preferences: NutritionPreferences?
    var filter = RecipeFilter()

    init(bundle: Bundle = .main) {
        let recipes = bundle.url(forResource: "recipes.v1", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? RecipeCatalog.decode($0) } ?? []
        all = recipes
        var seen = Set<String>()
        cuisines = recipes.map(\.cuisine).filter { seen.insert($0).inserted }
    }

    var visible: [Recipe] { RecipeRecommender.filter(all, filter: filter) }

    func refresh(preferences: NutritionPreferences?, now: Date, calendar: Calendar) {
        self.preferences = preferences
        guard let preferences else {
            forYou = []
            return
        }
        forYou = RecipeRecommender.recommend(
            all, skill: preferences.cooking, time: preferences.time, diet: preferences.diet,
            hour: calendar.component(.hour, from: now)
        )
    }
}

extension Recipe {
    /// Flag emoji for the cuisine's country code; a globe for "INT".
    var cuisineFlag: String {
        guard cuisine.count == 2 else { return "🌍" }
        return String(String.UnicodeScalarView(cuisine.unicodeScalars.compactMap { Unicode.Scalar(127_397 + $0.value) }))
    }
}

extension Locale {
    /// The language code recipe text is picked by ("tr", "en").
    var recipeLanguage: String { language.languageCode?.identifier ?? "en" }
}
