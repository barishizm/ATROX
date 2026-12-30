@testable import DataKit
import Foundation
import Testing

@Suite struct ActiveDaysTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// Wednesday, 30 December 2026, noon.
    private let now = Date(timeIntervalSince1970: 1_798_632_000)
    private var today: Int { ScoreCalculator.dayNumber(now, calendar: calendar) }

    private func days(workouts: [Int: Int] = [:], food: [Double] = []) -> ActiveDays {
        ActiveDays(workouts: workouts, food: food.map { now.addingTimeInterval($0 * 86_400) }, now: now, calendar: calendar)
    }

    @Test func aYearOfWeeksFromMondayEndsToday() throws {
        let year = days()
        #expect(year.cells.first?.weekday == 0 && year.weeks == 53)
        let last = try #require(year.cells.last)
        #expect(last.day == today && last.weekday == 2, "nothing is said about the rest of the week")
        #expect(year.firstWeek == nil)
    }

    @Test func aDayCountsOnceAndOnlyWithinTheYear() {
        let year = days(workouts: [today: 1, today - 2: 2, today - 400: 1], food: [0, 0.2, -1, 1, -400])
        #expect(year.workoutDays == 2, "two workouts on Monday are one day")
        #expect(year.food == [today, today - 1], "tomorrow and the year before are left out")
        #expect(year.firstWeek == 52)
        #expect(year.cells.filter(year.isActive).map(\.day) == [today - 2, today - 1, today])
    }

    @Test func foodAloneBeginsTheHistory() {
        #expect(days(food: [-40]).firstWeek == 46, "20 November")
    }

    @Test func aMonthIsNamedWhereItBeginsAndNamesKeepApart() {
        let year = days()
        #expect(year.months(from: 0, calendar: calendar).count == 12, "the first week holds 1 January: December has no room")
        // 5 October; November and December begin in the weeks 43 and 48.
        #expect(year.months(from: 40, calendar: calendar).map(\.week) == [40, 43, 48])
        #expect(year.months(from: 41, calendar: calendar).map(\.week) == [43, 48])
    }
}
