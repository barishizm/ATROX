import DataKit
import Foundation
import Testing

@Suite struct ProgressionTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    var now: Date { Date(timeIntervalSince1970: 1_765_000_000) }  // a fixed moment, midday-ish UTC

    func daysAgo(_ days: Int, hour: Int = 12) -> Date {
        let start = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .hour, value: hour, to: calendar.date(byAdding: .day, value: -days, to: start)!)!
    }

    @Test func emptyHistoryIsRankOneWithNothing() {
        let snapshot = Progression.snapshot(.empty, waterGoalMl: 2000, now: now, calendar: calendar)
        #expect(snapshot.ledger.total == 0)
        #expect(snapshot.rank.rank == 1)
        #expect(snapshot.streak == 0)
        #expect(snapshot.activeToday == false)
        #expect(snapshot.week.count == 7)
    }

    @Test func mealsAreCappedPerDay() {
        let foods = (0..<9).map { _ in daysAgo(0) }
        let snapshot = Progression.snapshot(ActivityHistory(foods: foods), waterGoalMl: 2000, now: now, calendar: calendar)
        #expect(snapshot.ledger.bySource[.meal] == XPRules.mealsPerDay * XPRules.meal)
        #expect(snapshot.ledger.today == XPRules.mealsPerDay * XPRules.meal)
        #expect(snapshot.goals.mealsDone)
    }

    @Test func workoutsAndWeighInsAreCappedPerDay() {
        let history = ActivityHistory(
            workouts: [daysAgo(1), daysAgo(1, hour: 14), daysAgo(1, hour: 18)],
            weighIns: [daysAgo(2), daysAgo(2, hour: 20)]
        )
        let snapshot = Progression.snapshot(history, waterGoalMl: 2000, now: now, calendar: calendar)
        #expect(snapshot.ledger.bySource[.workout] == XPRules.workoutsPerDay * XPRules.workout)
        #expect(snapshot.ledger.bySource[.weighIn] == XPRules.weighIn)
        #expect(snapshot.ledger.today == 0)
    }

    @Test func everyDayIsMeasuredAgainstItsOwnWaterGoal() {
        let start = { (days: Int) in calendar.startOfDay(for: daysAgo(days)) }
        let history = ActivityHistory(
            water: [.init(at: daysAgo(0), ml: 2000), .init(at: daysAgo(1), ml: 2000), .init(at: daysAgo(2), ml: 2000)],
            waterGoals: [start(0): 3000, start(1): 2000]
        )
        let snapshot = Progression.snapshot(history, waterGoalMl: 1750, now: now, calendar: calendar)
        // Today asks for more, yesterday was met, and the day without a goal of its own has the old one.
        #expect(snapshot.goals.waterGoalMl == 3000)
        #expect(snapshot.ledger.bySource[.water] == (8 + 8 + 7) * XPRules.waterGlass + 2 * XPRules.waterGoal)
    }

    @Test func waterPaysPerGlassUpToTheGoalPlusAGoalBonus() {
        let tea = ActivityHistory(water: [.init(at: daysAgo(0), ml: 125)])
        #expect(Progression.snapshot(tea, waterGoalMl: 2000, now: now, calendar: calendar).ledger.bySource[.water] == XPRules.waterGlass / 2)
        let sip = ActivityHistory(water: [.init(at: daysAgo(0), ml: 100)])
        #expect(Progression.snapshot(sip, waterGoalMl: 2000, now: now, calendar: calendar).ledger.bySource[.water] == nil)
        let short = ActivityHistory(water: [.init(at: daysAgo(0), ml: 1500)])
        #expect(Progression.snapshot(short, waterGoalMl: 2000, now: now, calendar: calendar).ledger.bySource[.water] == 6 * XPRules.waterGlass)
        let met = ActivityHistory(water: [.init(at: daysAgo(0), ml: 1500), .init(at: daysAgo(0, hour: 16), ml: 500)])
        let snapshot = Progression.snapshot(met, waterGoalMl: 2000, now: now, calendar: calendar)
        #expect(snapshot.ledger.bySource[.water] == 8 * XPRules.waterGlass + XPRules.waterGoal)
        #expect(snapshot.goals.waterDone)
        // Past the goal the glasses stop paying.
        let flood = Progression.snapshot(ActivityHistory(water: [.init(at: daysAgo(0), ml: 5000)]), waterGoalMl: 2000, now: now, calendar: calendar)
        #expect(flood.ledger.bySource[.water] == 8 * XPRules.waterGlass + XPRules.waterGoal)
    }

    @Test func perfectDayNeedsAllThreeGoals() {
        var history = ActivityHistory(
            workouts: [daysAgo(0)], foods: [daysAgo(0), daysAgo(0), daysAgo(0)],
            water: [.init(at: daysAgo(0), ml: 2000)]
        )
        #expect(Progression.snapshot(history, waterGoalMl: 2000, now: now, calendar: calendar).ledger.bySource[.perfectDay] == XPRules.perfectDay)
        history.workouts = []
        #expect(Progression.snapshot(history, waterGoalMl: 2000, now: now, calendar: calendar).ledger.bySource[.perfectDay] == nil)
    }

    @Test func streakCountsAnyActivityAndPaysBonuses() {
        // Food, workout, water and a weigh-in on four consecutive days ending yesterday: today is still open.
        let history = ActivityHistory(
            workouts: [daysAgo(3)], foods: [daysAgo(2)], water: [.init(at: daysAgo(1), ml: 250)], weighIns: [daysAgo(4)]
        )
        let snapshot = Progression.snapshot(history, waterGoalMl: 2000, now: now, calendar: calendar)
        #expect(snapshot.streak == 4)
        #expect(snapshot.activeToday == false)
        #expect(snapshot.ledger.bySource[.streak] == 30)
        #expect(snapshot.week.suffix(5).map(\.active) == [true, true, true, true, false])
    }

    @Test func aFreezeHoldsTheStreakAndTheBonusWaitsForTheLoggedDay() {
        // Two days, a missed one, then today: the third logged day pays the bonus, today.
        let foods = [daysAgo(3), daysAgo(2)]
        let frozen = Progression.snapshot(ActivityHistory(foods: foods), waterGoalMl: 2000, now: now, calendar: calendar)
        #expect(frozen.isStreakFrozen && frozen.streak == 2 && frozen.freezesLeft == 3)
        #expect(frozen.ledger.bySource[.streak] == nil)
        #expect(frozen.week.suffix(4).map(\.mark) == [.active, .active, .frozen, .missed])
        let going = Progression.snapshot(ActivityHistory(foods: foods + [daysAgo(0)]), waterGoalMl: 2000, now: now, calendar: calendar)
        #expect(!going.isStreakFrozen && going.streak == 3)
        #expect(going.ledger.todayBySource[.streak] == 30)
        #expect(ProgressionChange.between(frozen, going).streakExtendedTo == 3)
    }

    @Test func foodAloneDoesNotHaveTheFreezesTwice() {
        let late = calendar.date(byAdding: .day, value: 20, to: now)!
        func snapshot(lastFood days: Int) -> ProgressionSnapshot {
            let foods = [days + 1, days].map { calendar.date(byAdding: .day, value: -$0, to: late)! }
            return Progression.snapshot(ActivityHistory(foods: foods), waterGoalMl: 2000, now: late, calendar: calendar)
        }
        #expect(snapshot(lastFood: 5).streak == 2 && snapshot(lastFood: 5).freezesLeft == 0)
        #expect(snapshot(lastFood: 6).streak == 0, "the fifth missed day of a month ends it")
    }

    @Test func theStreakIsNeverShorterThanTheOneOfFood() {
        let late = calendar.date(byAdding: .day, value: 20, to: now)!
        func daysBefore(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: late)! }
        // Training every other day spends all four, then a week of food with one missed day in it.
        let history = ActivityHistory(
            workouts: [16, 14, 12, 10, 8].map(daysBefore), foods: [7, 6, 5, 3, 2].map(daysBefore), weighIns: [daysBefore(0)]
        )
        let snapshot = Progression.snapshot(history, waterGoalMl: 2000, now: late, calendar: calendar)
        let food = StreakHistory(trackedDays: Set(history.foods.map(calendar.startOfDay)), now: late, calendar: calendar)
        #expect(food.current == 5 && food.isFrozen)
        #expect(snapshot.streak == 11)
        #expect(snapshot.week.map(\.mark) == [.active, .active, .frozen, .active, .active, .frozen, .active])
    }

    @Test func rankCostsGrow() {
        #expect(XPRank(xp: 0).rank == 1)
        #expect(XPRank(xp: 99).rank == 1)
        #expect(XPRank(xp: 100).rank == 2)
        #expect(XPRank(xp: 100).earned == 0)
        #expect(XPRank(xp: 100).needed == 150)
        #expect(XPRank(xp: 250).rank == 3)
        #expect(XPRank(xp: 260).earned == 10)
        #expect(abs(XPRank(xp: 175).fraction - 0.5) < 1e-9)
    }

    @Test func changeReportsGainSourceRankAndStreak() {
        let before = Progression.snapshot(
            ActivityHistory(foods: (0..<9).map { _ in daysAgo(1) }), waterGoalMl: 2000, now: now, calendar: calendar
        )
        let after = Progression.snapshot(
            ActivityHistory(workouts: [daysAgo(0)], foods: (0..<9).map { _ in daysAgo(1) }),
            waterGoalMl: 2000, now: now, calendar: calendar
        )
        let change = ProgressionChange.between(before, after)
        #expect(change.gainedXP == XPRules.workout)
        #expect(change.mainSource == .workout)
        #expect(change.newRank == 2)
        #expect(change.streakExtendedTo == 2)
        #expect(change.goalsCompleted == [.workout])
        #expect(change.perfectDay == false)
    }

    @Test func deletionIsNotCelebrated() {
        let before = Progression.snapshot(ActivityHistory(foods: [daysAgo(0)]), waterGoalMl: 2000, now: now, calendar: calendar)
        let after = Progression.snapshot(.empty, waterGoalMl: 2000, now: now, calendar: calendar)
        let change = ProgressionChange.between(before, after)
        #expect(change.isEmpty)
    }

    @Test func futureEntriesAreIgnored() {
        let future = calendar.date(byAdding: .day, value: 2, to: now)!
        let snapshot = Progression.snapshot(ActivityHistory(workouts: [future]), waterGoalMl: 2000, now: now, calendar: calendar)
        #expect(snapshot.ledger.total == 0)
    }
}
