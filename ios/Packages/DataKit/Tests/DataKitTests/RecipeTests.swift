@testable import DataKit
import Foundation
import Testing

/// Three recipes in the bundled catalog's format (`tools/recipes/build_recipes.py` output).
let recipeFixtureJSON = """
{
  "format": "atrox.recipes", "version": 1,
  "recipes": [
    {
      "active_minutes": 15, "course": "breakfast", "cuisine": "TR", "diet": "vegetarian", "difficulty": "easy",
      "id": "menemen", "servings": 2, "wait": null,
      "per_serving": {"kcal": 226, "protein_g": 14.4, "carbs_g": 9.3, "fat_g": 14.9, "grams": 315},
      "ingredients": [
        {"id": "egg", "grams": 200, "name": {"tr": "Yumurta", "en": "Eggs"}, "note": {"tr": "4 adet", "en": "4 large"}},
        {"id": "garlic", "grams": 5, "name": {"tr": "Sarımsak", "en": "Garlic"}, "note": null}
      ],
      "translations": {
        "tr": {"name": "Menemen", "summary": "Klasik kahvaltı.", "steps": ["Doğra.", "Pişir."], "tip": null},
        "en": {"name": "Turkish Scrambled Eggs", "summary": "A classic breakfast.", "steps": ["Chop.", "Cook."], "tip": "Add yogurt."}
      }
    },
    {
      "active_minutes": 16, "course": "main", "cuisine": "TH", "diet": "anything", "difficulty": "medium",
      "id": "pad_krapow", "servings": 2, "wait": "marinate",
      "per_serving": {"kcal": 616, "protein_g": 53.0, "carbs_g": 63.3, "fat_g": 15.0, "grams": 375},
      "ingredients": [{"id": "chicken_breast", "grams": 350, "name": {"tr": "Tavuk", "en": "Chicken"}, "note": null}],
      "translations": {
        "tr": {"name": "Pad Krapow", "summary": "Tay.", "steps": ["Pişir."], "tip": null},
        "en": {"name": "Pad Krapow", "summary": "Thai.", "steps": ["Cook."], "tip": null}
      }
    },
    {
      "active_minutes": 120, "course": "main", "cuisine": "TR", "diet": "vegan", "difficulty": "hard",
      "id": "falafel", "servings": 3, "wait": "overnight",
      "per_serving": {"kcal": 620, "protein_g": 25.9, "carbs_g": 95.6, "fat_g": 18.4, "grams": 325},
      "ingredients": [{"id": "chickpea_dry", "grams": 250, "name": {"tr": "Nohut", "en": "Chickpeas"}, "note": null}],
      "translations": {
        "tr": {"name": "Falafel", "summary": "Fırında.", "steps": ["Islat."], "tip": null},
        "en": {"name": "Falafel", "summary": "Baked.", "steps": ["Soak."], "tip": null}
      }
    }
  ]
}
"""

func fixtureRecipes() throws -> [Recipe] { try RecipeCatalog.decode(Data(recipeFixtureJSON.utf8)) }

struct RecipeTests {
    @Test func testDecodesFixture() throws {
        let recipes = try fixtureRecipes()
        #expect(recipes.count == 3)
        #expect(recipes[0].id == "menemen")
        #expect(recipes[0].perServing.kcal == 226)
        #expect(recipes[0].activeMinutes == 15)
        #expect(recipes[1].wait == .marinate)
        #expect(recipes[2].diet == .vegan)
        #expect(recipes[0].ingredients[0].note?["tr"] == "4 adet")
    }

    @Test func testBundledCatalogDecodes() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../App/Resources/recipes.v1.json").standardized
        let recipes = try RecipeCatalog.decode(Data(contentsOf: url))
        #expect(recipes.count == 25)
        #expect(recipes.allSatisfy { $0.translations["tr"] != nil && $0.translations["en"] != nil })
    }

    @Test func testTextFollowsRequestedLanguage() throws {
        let menemen = try fixtureRecipes()[0]
        #expect(menemen.text(language: "en").name == "Turkish Scrambled Eggs")
        #expect(menemen.text(language: "tr").name == "Menemen")
    }

    @Test func testUnknownLanguageFallsBackToEnglish() throws {
        #expect(try fixtureRecipes()[0].text(language: "de").name == "Turkish Scrambled Eggs")
    }

    @Test func testTimeBandEdges() {
        #expect(RecipeTimeBand(activeMinutes: 15) == .quick)
        #expect(RecipeTimeBand(activeMinutes: 16) == .medium)
        #expect(RecipeTimeBand(activeMinutes: 45) == .medium)
        #expect(RecipeTimeBand(activeMinutes: 46) == .relaxed)
    }

    @Test func testGramsScaleWithServings() throws {
        let menemen = try fixtureRecipes()[0]
        #expect(menemen.grams(of: menemen.ingredients[0], servings: 3) == 300)
    }

    @Test func testEntryInputScalesWithServings() throws {
        let menemen = try fixtureRecipes()[0]
        let date = Date(timeIntervalSince1970: 1_000_000)
        let input = menemen.entryInput(servings: 2, language: "tr", meal: .breakfast, eatenAt: date)
        #expect(input.source == .manual)
        #expect(input.name == "Menemen")
        #expect(input.meal == .breakfast)
        #expect(input.items.count == 1)
        #expect(input.items[0].calories == 452)
        #expect(abs(input.items[0].proteinG - 28.8) < 1e-9)
        #expect(abs(input.items[0].carbsG - 18.6) < 1e-9)
        #expect(abs(input.items[0].fatG - 29.8) < 1e-9)
        #expect(input.items[0].grams == 630)
    }

    @Test func testOuncesNeverRoundToZero() throws {
        let garlic = try fixtureRecipes()[0].ingredients[1]
        #expect(garlic.ounces(grams: 5) == 0.25)
        #expect(garlic.ounces(grams: 200) == 7)
    }

    @Test func testOldPreferencesJSONStillDecodes() throws {
        struct Saved: Codable { var cooking: CookingSkill; var time: CookingTime; var diet: DietStyle }
        let saved = try JSONDecoder().decode(Saved.self, from: Data(#"{"cooking":"beginner","time":"quick","diet":"vegan"}"#.utf8))
        #expect(saved.cooking == .beginner)
        #expect(saved.time == .quick)
        #expect(saved.diet == .vegan)
    }

    @Test func testDietAllows() {
        #expect(DietStyle.vegan.allows(.vegan))
        #expect(!DietStyle.vegan.allows(.vegetarian))
        #expect(DietStyle.vegetarian.allows(.vegan))
        #expect(!DietStyle.vegetarian.allows(.anything))
        #expect(DietStyle.allCases.allSatisfy { DietStyle.anything.allows($0) })
    }

    @Test func testQuizAnswersMapToLimits() {
        #expect(CookingSkill.beginner.maxDifficulty == .easy)
        #expect(CookingSkill.expert.maxDifficulty == .hard)
        #expect(CookingTime.medium.maxBand == .medium)
    }
}
