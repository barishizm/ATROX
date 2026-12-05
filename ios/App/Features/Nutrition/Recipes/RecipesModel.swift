import DataKit
import Foundation
import Observation

/// The Recipes tab: the bundled catalog, the quiz-based "For you" row and the filter chips.
@MainActor
@Observable
final class RecipesModel {
    private(set) var all: [Recipe]
    /// Cuisines in catalog order, for the cuisine chip.
    private(set) var cuisines: [String]
    private let bundled: [Recipe]
    private let content: ContentStore?
    private var lastRefresh: (NutritionPreferences?, Date, Calendar)?
    private(set) var forYou: [Recipe] = []
    /// Nil when the kitchen questions were skipped; the tab then offers the quiz instead of "For you".
    private(set) var preferences: NutritionPreferences?
    var filter = RecipeFilter()

    init(bundle: Bundle = .main, content: ContentStore? = nil) {
        self.content = content
        let recipes = bundle.url(forResource: "recipes.v1", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? RecipeCatalog.decode($0) } ?? []
        bundled = recipes
        all = recipes
        cuisines = Self.cuisines(of: recipes)
    }

    private static func cuisines(of recipes: [Recipe]) -> [String] {
        var seen = Set<String>()
        return recipes.map(\.cuisine).filter { seen.insert($0).inserted }
    }

    /// Lays the server's recipe changes over the bundled catalog: the cache first (instant, offline), then a refresh.
    func loadRemote() async {
        guard let content else { return }
        apply(await content.merged(bundled: bundled))
        if await content.refresh() { apply(await content.merged(bundled: bundled)) }
    }

    private func apply(_ recipes: [Recipe]) {
        guard recipes != all else { return }
        all = recipes
        cuisines = Self.cuisines(of: recipes)
        if let (preferences, now, calendar) = lastRefresh { refresh(preferences: preferences, now: now, calendar: calendar) }
    }

    var visible: [Recipe] { RecipeRecommender.filter(all, filter: filter) }

    func refresh(preferences: NutritionPreferences?, now: Date, calendar: Calendar) {
        self.preferences = preferences
        lastRefresh = (preferences, now, calendar)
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
