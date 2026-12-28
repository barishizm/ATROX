@testable import DataKit
import Foundation
import Testing

@Suite("Nutrition planner")
struct NutritionPlannerTests {
    @Test func mealBudgetsAddUpToTheTarget() {
        let budget = MealBudget.calories(total: 2703)
        #expect(budget[.breakfast] == 811)
        #expect(budget[.lunch] == 1081)
        #expect(budget[.dinner] == 676)
        #expect(budget[.snack] == 135)
        #expect(budget.values.reduce(0, +) == 2703)
    }
}

@Suite struct StreakHistoryTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 15 January 2027.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
    }
    private func history(_ offsets: [Int]) -> StreakHistory {
        StreakHistory(trackedDays: Set(offsets.map(day)), now: now, calendar: calendar)
    }

    @Test func consecutiveDaysEndingTodayCount() {
        let history = history([0, -1, -2])
        #expect(history.current == 3)
        #expect(history.freezesLeft == 4)
        #expect(!history.isFrozen)
    }

    @Test func openTodayKeepsTheRunCurrentAndIsNotBroken() {
        let history = history([-2, -1])
        #expect(history.runs.count == 1 && history.runs[0].isCurrent && history.current == 2)
        #expect(history.state(of: day(0)) == .open)
        #expect(!history.isFrozen)
    }

    @Test func aMissedDayFreezesTheStreak() {
        let history = history([-4, -3, -2])
        #expect(history.current == 3)
        #expect(history.isFrozen)
        #expect(history.freezesLeft == 3)
        #expect(history.state(of: day(-1)) == .frozen(joinsPrevious: true, joinsNext: false))
    }

    @Test func theNextLogGoesOnFromWhereItStood() {
        let history = history([-4, -3, -2, 0])
        #expect(history.current == 4)
        #expect(!history.isFrozen)
        #expect(history.freezesLeft == 3)
        #expect(history.state(of: day(-1)) == .frozen(joinsPrevious: true, joinsNext: true))
        #expect(history.state(of: day(0)) == .logged(joinsPrevious: true, joinsNext: false))
    }

    @Test func theFifthMissedDayOfAMonthBreaksIt() {
        // Four missed days are held, the fifth is not.
        let held = history([-6, -5])
        #expect(held.current == 2 && held.isFrozen && held.freezesLeft == 0)
        let broken = history([-7, -6])
        #expect(broken.current == 0 && !broken.isFrozen && broken.freezesLeft == 0)
        #expect(broken.state(of: day(-2)) == .frozen(joinsPrevious: true, joinsNext: false))
        #expect(broken.state(of: day(-1)) == .broken)
        #expect(broken.longest == 2)
    }

    @Test func aRunAfterABreakStartsAtOne() {
        let history = history([-9, -8, -7, 0])
        #expect(history.runs.map(\.length) == [3, 1])
        #expect(history.runs.map(\.isCurrent) == [false, true])
        #expect(history.state(of: day(-2)) == .broken)
        #expect(history.state(of: day(-1)) == .missed)
        #expect(history.state(of: day(1)) == .future)
    }

    @Test func everyMonthHasItsOwnFreezes() {
        // Logged on 27 December and 5 January: 28-31 December use up that month, 1-4 January the next.
        let history = history([-19, -10, -9, -8, -7, -6, -5, -4, -3, -2, -1, 0])
        #expect(history.runs.count == 1)
        #expect(history.current == 12)
        #expect(history.frozenDays.count == 8)
        #expect(history.freezesLeft == 0)
    }

    @Test func aDayLoggedAfterwardsGivesItsFreezeBack() {
        #expect(history([-3, -2, 0]).freezesLeft == 3)
        #expect(history([-3, -2, -1, 0]).freezesLeft == 4)
    }

    @Test func noHistoryHasNoRuns() {
        let history = history([])
        #expect(history.runs.isEmpty && history.current == 0 && !history.isFrozen && history.freezesLeft == 4)
    }
}
