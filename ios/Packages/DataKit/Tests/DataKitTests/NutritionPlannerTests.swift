@testable import DataKit
import Foundation
import Testing

@Suite("Nutrition planner")
struct NutritionPlannerTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func day(_ offset: Int, from now: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
    }

    @Test func mealBudgetsAddUpToTheTarget() {
        let budget = MealBudget.calories(total: 2703)
        #expect(budget[.breakfast] == 811)
        #expect(budget[.lunch] == 1081)
        #expect(budget[.dinner] == 676)
        #expect(budget[.snack] == 135)
        #expect(budget.values.reduce(0, +) == 2703)
    }

    @Test func streakCountsConsecutiveDaysEndingToday() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let tracked: Set<Date> = [day(0, from: now), day(-1, from: now), day(-2, from: now), day(-4, from: now)]
        #expect(NutritionStreak.current(trackedDays: tracked, now: now, calendar: calendar) == 3)
    }

    @Test func openTodayDoesNotBreakTheStreak() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let tracked: Set<Date> = [day(-1, from: now), day(-2, from: now)]
        #expect(NutritionStreak.current(trackedDays: tracked, now: now, calendar: calendar) == 2)
    }

    @Test func aMissedDayResetsTheStreak() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(NutritionStreak.current(trackedDays: [day(-2, from: now)], now: now, calendar: calendar) == 0)
        #expect(NutritionStreak.current(trackedDays: [], now: now, calendar: calendar) == 0)
    }
}

@Suite struct StreakHistoryTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ offset: Int) -> Date {
        calendar.startOfDay(for: calendar.date(byAdding: .day, value: offset, to: now)!)
    }

    @Test func fourDaysBreakThenANewRun() {
        // Days -9...-6 logged, -5 missed (broken), -4 missed, -3...0 logged again.
        let tracked: Set<Date> = Set([-9, -8, -7, -6, -3, -2, -1, 0].map(day))
        let runs = StreakHistory.runs(trackedDays: tracked, now: now, calendar: calendar)
        #expect(runs.map(\.length) == [4, 4])
        #expect(runs.map(\.isCurrent) == [false, true])
        #expect(StreakHistory.longest(runs) == 4)
        #expect(StreakHistory.state(of: day(-5), trackedDays: tracked, now: now, calendar: calendar) == .broken)
        #expect(StreakHistory.state(of: day(-4), trackedDays: tracked, now: now, calendar: calendar) == .missed)
        #expect(StreakHistory.state(of: day(-8), trackedDays: tracked, now: now, calendar: calendar) == .logged(joinsPrevious: true, joinsNext: true))
        #expect(StreakHistory.state(of: day(1), trackedDays: tracked, now: now, calendar: calendar) == .future)
    }

    @Test func openTodayKeepsTheRunCurrentAndIsNotBroken() {
        let tracked: Set<Date> = [day(-2), day(-1)]
        let runs = StreakHistory.runs(trackedDays: tracked, now: now, calendar: calendar)
        #expect(runs.count == 1 && runs[0].isCurrent && runs[0].length == 2)
        #expect(StreakHistory.state(of: day(0), trackedDays: tracked, now: now, calendar: calendar) == .open)
    }

    @Test func noHistoryHasNoRuns() {
        #expect(StreakHistory.runs(trackedDays: [], now: now, calendar: calendar).isEmpty)
    }
}
