import Foundation

public enum RecipeDifficulty: String, Sendable, Codable, CaseIterable, Comparable {
    case easy, medium, hard

    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

/// How long a recipe takes to make, in the quiz's bands: up to 15, up to 45, or more active minutes.
public enum RecipeTimeBand: String, Sendable, Codable, CaseIterable, Comparable {
    case quick, medium, relaxed

    public init(activeMinutes: Int) {
        self = activeMinutes <= 15 ? .quick : activeMinutes <= 45 ? .medium : .relaxed
    }

    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

public enum RecipeCourse: String, Sendable, Codable, CaseIterable {
    case breakfast, soup, main, side, bowl
}

/// Waiting that needs no work and is not counted in the active minutes.
public enum RecipeWait: String, Sendable, Codable, CaseIterable {
    case marinate, overnight
}

/// Calories and macros of one serving; `grams` is the serving's raw ingredient weight.
public struct RecipeNutrition: Sendable, Equatable, Decodable {
    public let kcal: Int
    public let proteinG: Double
    public let carbsG: Double
    public let fatG: Double
    public let grams: Int
}

public struct RecipeIngredient: Sendable, Equatable, Decodable {
    public let id: String
    /// For the whole recipe (all servings).
    public let grams: Double
    public let name: [String: String]
    /// A kitchen measure such as "2 cloves", by language.
    public let note: [String: String]?

    /// `grams` in ounces, to the nearest quarter, never below a quarter.
    public func ounces(grams: Double) -> Double {
        max(0.25, (grams / 28.349_523_125 * 4).rounded() / 4)
    }
}

public struct RecipeText: Sendable, Equatable, Decodable {
    public let name: String
    public let summary: String
    public let steps: [String]
    public let tip: String?
}

/// A recipe from the bundled catalog (`recipes.v1.json`).
public struct Recipe: Sendable, Equatable, Identifiable, Decodable {
    public let id: String
    /// ISO country code, or "INT" for dishes without one home.
    public let cuisine: String
    public let course: RecipeCourse
    public let difficulty: RecipeDifficulty
    public let activeMinutes: Int
    public let wait: RecipeWait?
    public let servings: Int
    public let diet: DietStyle
    public let perServing: RecipeNutrition
    public let ingredients: [RecipeIngredient]
    public let translations: [String: RecipeText]
    /// File name in the `recipe-photos` bucket when an admin uploaded a photo; the bundled photo is used otherwise.
    public let photoPath: String?

    public var timeBand: RecipeTimeBand { RecipeTimeBand(activeMinutes: activeMinutes) }

    /// The text in `language` (a language code such as "tr"), else English.
    public func text(language: String) -> RecipeText {
        translations[language] ?? translations["en"] ?? translations.values.first
            ?? RecipeText(name: id, summary: "", steps: [], tip: nil)
    }

    /// An ingredient's weight when the recipe is made for `servings`.
    public func grams(of ingredient: RecipeIngredient, servings: Int) -> Double {
        ingredient.grams * Double(servings) / Double(self.servings)
    }

    /// The diary entry for eating `servings` servings.
    public func entryInput(servings: Double, language: String, meal: MealType, eatenAt: Date) -> FoodEntryInput {
        let name = text(language: language).name
        let item = FoodItemDetail(
            name: name, grams: Double(perServing.grams) * servings, calories: Double(perServing.kcal) * servings,
            proteinG: perServing.proteinG * servings, carbsG: perServing.carbsG * servings, fatG: perServing.fatG * servings
        )
        return FoodEntryInput(eatenAt: eatenAt, meal: meal, name: name, source: .manual, items: [item])
    }
}

public enum RecipeCatalog {
    private struct File: Decodable { let recipes: [Recipe] }

    /// Decodes the catalog file written by `tools/recipes/build_recipes.py`.
    public static func decodeOne(_ data: Data) throws -> Recipe {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Recipe.self, from: data)
    }

    public static func decode(_ data: Data) throws -> [Recipe] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(File.self, from: data).recipes
    }
}
