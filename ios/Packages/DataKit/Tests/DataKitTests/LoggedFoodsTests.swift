import Foundation
import Testing

@testable import DataKit

@Suite struct LoggedFoodsTests {
    private let day: TimeInterval = 86_400
    private let t0 = Date(timeIntervalSince1970: 1_790_000_000)

    private func entry(_ name: String, _ meal: MealType, daysAgo: Double, kcal: Double = 100) -> FoodEntryInput {
        let item = FoodItemDetail(name: name, grams: 50, calories: kcal, proteinG: 5, carbsG: 10, fatG: 2)
        return FoodEntryInput(eatenAt: t0.addingTimeInterval(-daysAgo * day), meal: meal, name: name, source: .manual, items: [item])
    }

    @Test func foodsOfThisMealComeFirstThenTheMostLogged() {
        let entries = [
            entry("Rice", .dinner, daysAgo: 1), entry("Rice", .dinner, daysAgo: 2), entry("Rice", .lunch, daysAgo: 3),
            entry("Oats", .breakfast, daysAgo: 9), entry("Eggs", .breakfast, daysAgo: 8), entry("Eggs", .breakfast, daysAgo: 7),
            entry("Soup", .dinner, daysAgo: 0)
        ]
        #expect(LoggedFoods.again(from: entries, for: .breakfast).map(\.name) == ["Eggs", "Oats", "Rice", "Soup"])
    }

    @Test func oneRowPerFoodWithItsLatestNumbers() {
        let entries = [
            entry("Köfte", .lunch, daysAgo: 5, kcal: 300), entry("köfte ", .lunch, daysAgo: 1, kcal: 420), entry("Kofte", .dinner, daysAgo: 9, kcal: 1)
        ]
        let foods = LoggedFoods.again(from: entries, for: .lunch)
        #expect(foods.count == 1)
        #expect(foods.first?.calories == 420)
        #expect(LoggedFoods.again(from: [], for: .lunch).isEmpty)
        #expect(LoggedFoods.again(from: [entry("  ", .lunch, daysAgo: 0)], for: .lunch).isEmpty)
    }

    @Test func loggingAgainKeepsTheNumbersAndMakesNewItems() throws {
        let old = entry("Oats", .breakfast, daysAgo: 3)
        let now = old.again(meal: .snack, eatenAt: t0)
        #expect(now.meal == .snack && now.eatenAt == t0)
        #expect(now.calories == old.calories && now.proteinG == old.proteinG && now.grams == old.grams)
        #expect(try #require(now.items.first).id != (try #require(old.items.first)).id)
    }

    @Test func theStoreGivesTheFoodsOfTheLastWeeksWithoutPhotos() async throws {
        let repository = SwiftDataNutritionRepository(modelContainer: try DataStore.inMemory(), clock: { Date() })
        let user = UUID()
        var photo = entry("Soup", .lunch, daysAgo: 1)
        photo.thumbnail = Data([1, 2, 3])
        try await repository.add(photo, userId: user)
        try await repository.add(entry("Old", .lunch, daysAgo: 90), userId: user)
        try await repository.add(entry("Hers", .lunch, daysAgo: 1), userId: UUID())
        let foods = try await repository.loggedFoods(userId: user, since: t0.addingTimeInterval(-LoggedFoods.window), for: .lunch)
        #expect(foods.map(\.name) == ["Soup"] && foods.first?.thumbnail == nil)
        #expect(try await repository.entries(userId: user, from: t0.addingTimeInterval(-2 * day), to: t0).first?.input.thumbnail != nil)
    }
}
