@testable import DataKit
import Foundation
import Testing

private func make(
    _ id: String, _ difficulty: RecipeDifficulty = .easy, minutes: Int = 15, diet: DietStyle = .anything,
    course: RecipeCourse = .main, kcal: Int = 500, protein: Double = 30, cuisine: String = "TR"
) -> Recipe {
    Recipe(
        id: id, cuisine: cuisine, course: course, difficulty: difficulty, activeMinutes: minutes, wait: nil, servings: 2, diet: diet,
        perServing: RecipeNutrition(kcal: kcal, proteinG: protein, carbsG: 50, fatG: 10, grams: 300),
        ingredients: [], translations: [:], photoPath: nil
    )
}

struct RecipeRecommenderTests {
    @Test func testExactMatchesOnly() {
        let recipes = (1...5).map { make("easy\($0)") } + [make("hard", .hard), make("long", minutes: 60)]
        let ids = RecipeRecommender.recommend(recipes, skill: .beginner, time: .quick, diet: .anything, hour: 14).map(\.id)
        #expect(Set(ids) == Set((1...5).map { "easy\($0)" }))
    }

    @Test func testRelaxesTimeBeforeSkill() {
        let recipes = [make("fit"), make("long", minutes: 60), make("hard", .hard)]
        let ids = RecipeRecommender.recommend(recipes, skill: .beginner, time: .quick, diet: .anything, hour: 14, minimum: 2).map(\.id)
        #expect(ids == ["fit", "long"])
    }

    @Test func testRelaxesSkillAfterTime() {
        let recipes = [make("fit"), make("hard", .hard, minutes: 60)]
        let ids = RecipeRecommender.recommend(recipes, skill: .beginner, time: .quick, diet: .anything, hour: 14, minimum: 2).map(\.id)
        #expect(ids == ["fit", "hard"])
    }

    @Test func testNeverRelaxesDiet() {
        let recipes = [make("vegan", diet: .vegan), make("meat1"), make("meat2"), make("veg", diet: .vegetarian)]
        let result = RecipeRecommender.recommend(recipes, skill: .expert, time: .relaxed, diet: .vegan, hour: 14)
        #expect(result.map(\.id) == ["vegan"])
    }

    @Test func testBreakfastFirstBeforeEleven() {
        let recipes = [make("main", protein: 40), make("breakfast", course: .breakfast, protein: 10)]
        let morning = RecipeRecommender.recommend(recipes, skill: .expert, time: .relaxed, diet: .anything, hour: 8)
        let afternoon = RecipeRecommender.recommend(recipes, skill: .expert, time: .relaxed, diet: .anything, hour: 14)
        #expect(morning.map(\.id) == ["breakfast", "main"])
        #expect(afternoon.map(\.id) == ["main", "breakfast"])
    }

    @Test func testOrdersByProteinPerCalorie() {
        let recipes = [make("low", kcal: 500, protein: 10), make("high", kcal: 500, protein: 40)]
        #expect(RecipeRecommender.recommend(recipes, skill: .expert, time: .relaxed, diet: .anything, hour: 14).map(\.id) == ["high", "low"])
    }

    @Test func testLimit() {
        let recipes = (1...10).map { make("r\($0)") }
        #expect(RecipeRecommender.recommend(recipes, skill: .expert, time: .relaxed, diet: .anything, hour: 14).count == 6)
    }

    @Test func testFilterIsAtMost() {
        let recipes = [make("quick"), make("medium", minutes: 30), make("long", minutes: 60), make("hard", .hard)]
        let byBand = RecipeRecommender.filter(recipes, filter: RecipeFilter(band: .medium))
        #expect(byBand.map(\.id) == ["quick", "medium", "hard"])
        let byDifficulty = RecipeRecommender.filter(recipes, filter: RecipeFilter(difficulty: .medium))
        #expect(byDifficulty.map(\.id) == ["quick", "medium", "long"])
    }

    @Test func testFilterByDietAndCuisine() {
        let recipes = [make("a", diet: .vegan, cuisine: "TR"), make("b", diet: .vegan, cuisine: "IN"), make("c", cuisine: "TR")]
        #expect(RecipeRecommender.filter(recipes, filter: RecipeFilter(diet: .vegan, cuisine: "TR")).map(\.id) == ["a"])
        #expect(RecipeRecommender.filter(recipes, filter: RecipeFilter()).count == 3)
    }
}
