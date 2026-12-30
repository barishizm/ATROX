import DataKit
import Foundation
import Testing

@testable import ATROX

/// Logging in one touch and taking it back.
@MainActor
@Suite struct NutritionQuickTests {
    private let user = UUID()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func make(age: Int = 30) async throws -> NutritionModel {
        let store = try DataStore.inMemory()
        let profile = NutritionProfile(sex: .male, ageYears: age, heightCm: 180, weightKg: 80, goal: .generalHealth, weeklyFrequency: 3)
        let model = NutritionModel(
            userId: user, repository: SwiftDataNutritionRepository(modelContainer: store),
            diary: SwiftDataDiaryRepository(modelContainer: store), now: { [now] in now }
        ) { profile }
        await model.load()
        return model
    }

    private func food(_ name: String, daysAgo: Double = 0, meal: MealType = .breakfast, kcal: Double = 100) -> FoodEntryInput {
        FoodEntryInput(eatenAt: now.addingTimeInterval(-daysAgo * 86_400), meal: meal, name: name, calories: kcal, source: .manual)
    }

    @Test func theLastDayOfAMealIsOfferedUntilTheMealHasFood() async throws {
        let model = try await make()
        #expect(await model.previousMeal(.breakfast) == nil)
        for old in [food("Oats", daysAgo: 4), food("Eggs", daysAgo: 2), food("Bread", daysAgo: 2), food("Soup", daysAgo: 1, meal: .lunch)] {
            #expect(await model.add(old) != nil)
        }
        let previous = try #require(await model.previousMeal(.breakfast))
        #expect(Set(previous.foods.map(\.name)) == ["Eggs", "Bread"], "one day, one meal")
        #expect(await model.log(previous.foods.map { $0.again(meal: .breakfast, eatenAt: model.moment()) }, named: "Meal"))
        #expect(model.entries(for: .breakfast).count == 2)
        #expect(await model.previousMeal(.breakfast) == nil, "not offered on top of itself")
        await model.takeBack()
        #expect(model.entries(for: .breakfast).isEmpty && model.undo == nil)
        #expect(await model.previousMeal(.breakfast) != nil)
    }

    /// The meal's own page offers what is usually in it, but not what is on the plate already, however it was written.
    @Test func whatIsOnThePlateIsNoLongerOffered() async throws {
        let model = try await make()
        for old in [food("Eggs", daysAgo: 3), food("Eggs", daysAgo: 2), food("Bread", daysAgo: 2)] { #expect(await model.add(old) != nil) }
        #expect(await model.add(food("EGGS")) != nil)
        let logged = await model.loggedFoods(for: .breakfast)
        #expect(MealSuggestions.missing(from: model.entries(for: .breakfast).map(\.input), of: logged).map(\.name) == ["Bread"])
        #expect(MealSuggestions.missing(from: [], of: logged).count == 2)
    }

    @Test func aDeletedFoodComesBackAsItWas() async throws {
        let model = try await make()
        #expect(await model.add(food("Eggs", kcal: 155)) != nil)
        let entry = try #require(model.entries(for: .breakfast).first)
        #expect(await model.remove(entry))
        #expect(model.entries(for: .breakfast).isEmpty && model.undo?.isAddition == false)
        await model.takeBack()
        #expect(model.entries(for: .breakfast).map(\.input) == [entry.input])
        await model.takeBack()
        #expect(model.entries(for: .breakfast).count == 1, "taken back once")
    }

    @Test(arguments: [
        ("350", 350), (" 350 ", 350), ("350 kcal", 350), ("350kcal", 350), ("350 kalori", 350), ("0", nil), ("5001", nil), ("7up", nil),
        ("2 eggs", nil), ("", nil), ("muz", nil), ("99999999999999999999", nil)
    ] as [(String, Int?)])
    func aTypedNumberIsCalories(text: String, calories: Int?) {
        #expect(TypedCalories.parse(text) == calories)
    }

    @Test func aPortionStartsAtTheServingAndScalesExactly() {
        let banana = PortionScale(grams: 118)
        #expect(banana.factor(banana.start) == 1 && banana.factor(banana.tick(factor: 2)) == 2)
        #expect(banana.label(banana.start, locale: Locale(identifier: "en")) == "118 g")
        #expect(abs(banana.factor(40) - 200 / 118) < 0.0001)
        let oil = PortionScale(grams: 14)
        #expect(oil.step == 1 && oil.ticks.contains(oil.tick(factor: 0.5)))
        let meal = PortionScale(grams: nil)
        #expect(meal.factor(meal.start) == 1 && meal.factor(meal.start + 1) == 1.25 && meal.factor(1) == 0.25)
    }

    @Test func fastingIsNotOfferedUnder18() async throws {
        let minor = try await make(age: 17)
        #expect(minor.blocks == [.calories, .water])
        let adult = try await make(age: 18)
        #expect(adult.blocks == DiaryBlock.allCases)
    }

    @Test func theDialOfTheDayHasMidnightAtTheTop() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        func share(_ hours: Double) -> Double { calendar.shareOfDay(at: Date(timeIntervalSince1970: hours * 3_600)) }
        #expect(share(0) == 0 && share(12) == 0.5 && share(18) == 0.75)
        #expect(abs(share(20.5) - 20.5 / 24) < 0.0001)
        #expect(FastPlan.all.map(\.label) == ["12:12", "14:10", "16:8", "18:6", "20:4"])
    }
}
