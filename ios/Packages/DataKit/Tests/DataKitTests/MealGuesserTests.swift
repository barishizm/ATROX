import Foundation
import Testing

@testable import DataKit

@Suite struct MealGuesserTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .gmt
        return calendar
    }()

    /// `daysAgo` before 26 December 2026.
    private static func at(_ hour: Int, _ minute: Int = 0, daysAgo: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 26 - daysAgo, hour: hour, minute: minute)) ?? .distantPast
    }

    private func guesser(_ eaten: [(MealType, Date)] = []) -> MealGuesser {
        MealGuesser(eaten: eaten.map { MealGuesser.Eaten(at: $0.1, meal: $0.0) }, calendar: Self.calendar)
    }

    @Test(arguments: [
        (8, 0, MealType.breakfast), (10, 30, .breakfast), (12, 30, .lunch), (14, 30, .lunch), (16, 0, .snack), (19, 0, .dinner),
        (21, 30, .dinner), (23, 30, .snack), (3, 0, .snack)
    ])
    func theFirstDayGoesByTheUsualHours(hour: Int, minute: Int, meal: MealType) {
        #expect(guesser().meal(at: Self.at(hour, minute), calories: 300) == meal)
    }

    @Test func threeDaysOfOwnHoursOutweighTheUsualOnes() {
        // Works nights: gets up at five in the afternoon.
        let nights = (1...3).map { (MealType.breakfast, Self.at(17, daysAgo: $0)) }
        #expect(guesser(nights).meal(at: Self.at(17, 10), calories: 400) == .breakfast)
        #expect(guesser().meal(at: Self.at(17, 10), calories: 400) == .dinner)
        // Suhoor at half past four.
        let suhoor = (1...3).map { (MealType.breakfast, Self.at(4, 30, daysAgo: $0)) }
        #expect(guesser(suhoor).meal(at: Self.at(4, 25), calories: 500) == .breakfast)
    }

    @Test func manyFoodsOfOneMealAreOneVote() {
        let once = (0..<8).map { (MealType.snack, Self.at(13, $0, daysAgo: 2)) }
        #expect(guesser(once).meal(at: Self.at(13), calories: 500) == .lunch)
    }

    @Test func whatIsOnTheTableStaysTogetherAndAMealIsNotHadTwice() {
        let lunch = [(MealType.lunch, Self.at(15, 30))]
        #expect(guesser(lunch).meal(at: Self.at(15, 50), calories: 90) == .lunch)
        let dinner = [(MealType.dinner, Self.at(18, 30))]
        #expect(guesser(dinner).meal(at: Self.at(20, 45), calories: 120) == .snack)
    }

    /// Someone who fills in the whole day in the evening: breakfast was just written down, this is still dinner.
    @Test func aMealWrittenDownLateDoesNotPullTheNextOneAlong() {
        #expect(guesser([(.breakfast, Self.at(20, 0))]).meal(at: Self.at(20, 2), calories: 600) == .dinner)
    }

    @Test func littleFoodIsASnackAndALotIsNot() {
        #expect(guesser().meal(at: Self.at(16, 30), calories: 90) == .snack)
        #expect(guesser().meal(at: Self.at(16, 0), calories: 700) == .dinner)
        #expect(guesser().meal(at: Self.at(8, 15), calories: 80) == .breakfast)
    }

    @Test func aPastDayFillsTheFirstOpenMealAndSaysNothingAboutHabits() {
        let noon = Self.at(12, daysAgo: 1)
        #expect(guesser().meal(at: noon, knowsTime: false) == .breakfast)
        #expect(guesser([(.breakfast, noon), (.lunch, noon)]).meal(at: noon, knowsTime: false) == .dinner)
        #expect(guesser([(.breakfast, noon), (.lunch, noon), (.dinner, noon)]).meal(at: noon, knowsTime: false) == .snack)
        let filledIn = (1...6).map { (MealType.dinner, Self.at(12, daysAgo: $0)) }
        #expect(guesser(filledIn).meal(at: Self.at(12, 10), calories: 500) == .lunch)
    }

    @Test(arguments: [
        ("Kahvaltıda 2 yumurta", MealType.breakfast), ("ÖĞLEN tavuk pilav", .lunch), ("akşam yemeği: mercimek", .dinner), ("iftarda çorba", .dinner),
        ("ara öğün olarak muz", .snack), ("eggs for breakfast", .breakfast), ("Had pasta at lunch", .lunch), ("yoghurt as a snack", .snack)
    ])
    func aNamedMealWins(text: String, meal: MealType) {
        #expect(guesser().meal(at: Self.at(23), calories: 300, words: text) == meal)
    }

    @Test(arguments: [
        "Kahvaltılık gevrek", "akşamdan kalan pilav", "akşam yemeğinden kalan pilav", "English breakfast tea", "sabah yumurta, akşam çorba", "2 muz"
    ])
    func otherWordsNameNoMeal(text: String) {
        #expect(MealGuesser.named(text) == nil)
    }
}
