import Foundation

/// The Recipes tab's filter chips. Time and difficulty mean "at most"; nil means any.
public struct RecipeFilter: Sendable, Equatable {
    public var band: RecipeTimeBand?
    public var difficulty: RecipeDifficulty?
    public var diet: DietStyle?
    public var cuisine: String?

    public init(band: RecipeTimeBand? = nil, difficulty: RecipeDifficulty? = nil, diet: DietStyle? = nil, cuisine: String? = nil) {
        self.band = band
        self.difficulty = difficulty
        self.diet = diet
        self.cuisine = cuisine
    }

    public var isEmpty: Bool { self == RecipeFilter() }
}

/// Picks recipes for the nutrition quiz's kitchen answers.
public enum RecipeRecommender {
    /// Recipes that fit the diet, skill and time answers. When fewer than `minimum` fit, the time limit is
    /// dropped first, then the skill limit; the diet is never relaxed. Within each step: breakfasts first
    /// before 11:00, then the most protein per calorie.
    public static func recommend(
        _ recipes: [Recipe], skill: CookingSkill, time: CookingTime, diet: DietStyle, hour: Int, minimum: Int = 4, limit: Int = 6
    ) -> [Recipe] {
        let eatable = recipes.filter { diet.allows($0.diet) }
        let tiers: [(Recipe) -> Bool] = [
            { $0.difficulty <= skill.maxDifficulty && $0.timeBand <= time.maxBand },
            { $0.difficulty <= skill.maxDifficulty },
            { _ in true }
        ]
        var picked: [Recipe] = []
        for tier in tiers {
            let ids = Set(picked.map(\.id))
            picked += sorted(eatable.filter { !ids.contains($0.id) && tier($0) }, hour: hour)
            if picked.count >= minimum { break }
        }
        return Array(picked.prefix(limit))
    }

    /// The recipes passing every set chip, in catalog order.
    public static func filter(_ recipes: [Recipe], filter: RecipeFilter) -> [Recipe] {
        recipes.filter { recipe in
            (filter.band.map { recipe.timeBand <= $0 } ?? true)
                && (filter.difficulty.map { recipe.difficulty <= $0 } ?? true)
                && (filter.diet.map { $0.allows(recipe.diet) } ?? true)
                && (filter.cuisine.map { recipe.cuisine == $0 } ?? true)
        }
    }

    private static func sorted(_ recipes: [Recipe], hour: Int) -> [Recipe] {
        let morning = hour < 11
        return recipes.sorted { lhs, rhs in
            if morning, (lhs.course == .breakfast) != (rhs.course == .breakfast) { return lhs.course == .breakfast }
            let left = proteinPerCalorie(lhs), right = proteinPerCalorie(rhs)
            return left != right ? left > right : lhs.id < rhs.id
        }
    }

    private static func proteinPerCalorie(_ recipe: Recipe) -> Double {
        recipe.perServing.proteinG / Double(max(recipe.perServing.kcal, 1))
    }
}
