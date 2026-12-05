@testable import DataKit
import Foundation
import Testing

struct RecipeMeasureTests {
    private func ingredient(_ json: String) throws -> RecipeIngredient {
        try JSONDecoder.snake.decode(RecipeIngredient.self, from: Data(json.utf8))
    }

    @Test func testDecodesAmountUnitAndDetail() throws {
        let item = try ingredient("""
        {"id": "egg", "grams": 200, "amount": 4, "unit": "piece", "name": {"en": "Eggs"},
         "detail": {"en": "large", "tr": "büyük"}, "note": null}
        """)
        #expect(item.amount == 4)
        #expect(item.unit == .piece)
        #expect(item.detail?["tr"] == "büyük")
    }

    @Test func testUnknownUnitFallsBackToGrams() throws {
        let item = try ingredient("""
        {"id": "x", "grams": 120, "amount": 3, "unit": "smidgen", "name": {"en": "X"}}
        """)
        #expect(item.unit == nil)
        #expect(item.measure(scale: 1) == RecipeMeasure(amount: 120, unit: .gram))
    }

    @Test func testMissingUnitUsesGrams() throws {
        let item = try ingredient(#"{"id": "x", "grams": 250, "name": {"en": "X"}}"#)
        #expect(item.measure(scale: 0.5) == RecipeMeasure(amount: 125, unit: .gram))
    }

    @Test func testWeightUnitsReadGramsNotAStaleAmount() throws {
        let item = try ingredient(#"{"id": "x", "grams": 250, "amount": 200, "unit": "g", "name": {"en": "X"}}"#)
        #expect(item.measure(scale: 1) == RecipeMeasure(amount: 250, unit: .gram))
        let kilo = try ingredient(#"{"id": "x", "grams": 1500, "amount": 1, "unit": "kg", "name": {"en": "X"}}"#)
        #expect(kilo.measure(scale: 1) == RecipeMeasure(amount: 1.5, unit: .kilogram))
    }

    @Test func testCountsScaleToQuarters() throws {
        let item = try ingredient(#"{"id": "egg", "grams": 200, "amount": 3, "unit": "piece", "name": {"en": "E"}}"#)
        #expect(item.measure(scale: 0.5).amount == 1.5)
        #expect(item.measure(scale: 1.0 / 3).amount == 1)
        #expect(item.measure(scale: 0.05).amount == 0.25)
    }

    @Test func testClovesRoundToHalves() throws {
        let item = try ingredient(#"{"id": "g", "grams": 10, "amount": 3, "unit": "clove", "name": {"en": "G"}}"#)
        #expect(item.measure(scale: 0.25).amount == 1)
        #expect(item.measure(scale: 0.1).amount == 0.5)
    }

    @Test func testLargeMassAndVolumePromote() {
        #expect(RecipeMeasure(amount: 1400, unit: .gram).normalized == RecipeMeasure(amount: 1.4, unit: .kilogram))
        #expect(RecipeMeasure(amount: 1250, unit: .milliliter).normalized == RecipeMeasure(amount: 1.25, unit: .liter))
        #expect(RecipeMeasure(amount: 999, unit: .gram).normalized == RecipeMeasure(amount: 999, unit: .gram))
    }

    @Test func testMassRounding() {
        #expect(RecipeMeasure.rounded(amount: 0.3, unit: .gram) == 1)
        #expect(RecipeMeasure.rounded(amount: 37.4, unit: .gram) == 37)
        #expect(RecipeMeasure.rounded(amount: 173, unit: .gram) == 175)
        #expect(RecipeMeasure.rounded(amount: 12.5, unit: .milliliter) == 13)
    }

    @Test func testAmountTextUsesFractionGlyphs() {
        #expect(RecipeMeasure(amount: 0.5, unit: .piece).amountText() == "½")
        #expect(RecipeMeasure(amount: 1.25, unit: .can).amountText() == "1¼")
        #expect(RecipeMeasure(amount: 2.75, unit: .bunch).amountText() == "2¾")
        #expect(RecipeMeasure(amount: 4, unit: .piece).amountText() == "4")
        #expect(RecipeMeasure(amount: 1.4, unit: .kilogram).amountText() == "1.4")
        #expect(RecipeMeasure(amount: 1.25, unit: .liter).amountText() == "1.25")
        #expect(RecipeMeasure(amount: 1.4, unit: .kilogram).amountText(locale: Locale(identifier: "tr_TR")) == "1,4")
    }

    @Test func testSingularForOneOrLess() {
        #expect(RecipeMeasure(amount: 1, unit: .clove).isSingular)
        #expect(RecipeMeasure(amount: 0.5, unit: .clove).isSingular)
        #expect(!RecipeMeasure(amount: 1.5, unit: .clove).isSingular)
    }

    @Test func testMassUnitsAreFlagged() {
        #expect(RecipeUnit.gram.isMass && RecipeUnit.kilogram.isMass)
        #expect(!RecipeUnit.milliliter.isMass && !RecipeUnit.piece.isMass)
    }

    @Test func testRecipeScaleUsesServings() throws {
        let recipe = try fixtureRecipes()[0]
        #expect(recipe.scale(servings: 4) == 2)
        #expect(recipe.scale(servings: 1) == 0.5)
    }
}

extension JSONDecoder {
    static var snake: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }
}
