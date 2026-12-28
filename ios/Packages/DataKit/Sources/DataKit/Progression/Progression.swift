import Foundation

// The reward layer: XP, ranks, the day streak and the daily goals. Everything here is derived from history the app
// already stores (finished workouts, food entries, water logs, weigh-ins), so nothing new is saved or synced and a
// deleted entry takes its XP with it. Per-day caps keep tapping "+ water" twenty times from paying off.

/// The dated facts the rewards are computed from. Collected by the app from the repositories.
public struct ActivityHistory: Sendable, Equatable {
    /// Finish time of every finished workout.
    public var workouts: [Date]
    /// `eatenAt` of every food entry.
    public var foods: [Date]
    /// Every water log: when, and how many millilitres.
    public var water: [WaterSip]
    /// Date of every weigh-in.
    public var weighIns: [Date]
    /// What had to be drunk on a day, by start of day. The goal moves with the training and the weather, so every day keeps
    /// its own: a hot day today must not take the XP of last week back.
    public var waterGoals: [Date: Double]

    public struct WaterSip: Sendable, Equatable {
        public var at: Date
        public var ml: Double
        public init(at: Date, ml: Double) {
            self.at = at
            self.ml = ml
        }
    }

    public init(workouts: [Date] = [], foods: [Date] = [], water: [WaterSip] = [], weighIns: [Date] = [], waterGoals: [Date: Double] = [:]) {
        self.workouts = workouts
        self.foods = foods
        self.water = water
        self.weighIns = weighIns
        self.waterGoals = waterGoals
    }

    public static let empty = ActivityHistory()
}

/// Where XP came from; the order is the order a breakdown lists them in.
public enum XPSource: String, Sendable, CaseIterable, Codable {
    case workout, meal, water, weighIn, perfectDay, streak
}

/// The XP each action is worth and the caps that stop farming.
public enum XPRules {
    public static let workout = 50
    public static let workoutsPerDay = 2
    public static let meal = 10
    public static let mealsPerDay = 5
    /// Paid for each 250 ml glass (pro rata, per half glass), up to the day's goal, so every glass gets an answer.
    public static let waterGlass = 2
    public static let waterGlassMl = 250.0
    /// On top of the glasses, once the day's goal is reached.
    public static let waterGoal = 20
    public static let weighIn = 15
    /// All three daily goals met on one day.
    public static let perfectDay = 40
    /// Bonus paid once per streak run when it reaches each length.
    public static let streakBonuses: [(days: Int, xp: Int)] = [(3, 30), (7, 70), (14, 140), (30, 300), (60, 500), (100, 1000)]
    /// Food entries that complete the meal goal of a day.
    public static let mealGoal = 3
}

/// One day's progress on the three daily goals.
public struct DailyGoals: Sendable, Equatable {
    public var meals: Int
    public var waterMl: Double
    public var waterGoalMl: Double
    public var workouts: Int

    public init(meals: Int, waterMl: Double, waterGoalMl: Double, workouts: Int) {
        self.meals = meals
        self.waterMl = waterMl
        self.waterGoalMl = waterGoalMl
        self.workouts = workouts
    }

    public var mealsDone: Bool { meals >= XPRules.mealGoal }
    public var waterDone: Bool { waterGoalMl > 0 && waterMl >= waterGoalMl }
    public var workoutDone: Bool { workouts > 0 }
    public var completed: Int { [mealsDone, waterDone, workoutDone].filter { $0 }.count }
    public var isPerfect: Bool { completed == 3 }

    /// 0…1 per goal, for the rings.
    public var mealFraction: Double { min(Double(meals) / Double(XPRules.mealGoal), 1) }
    public var waterFraction: Double { waterGoalMl > 0 ? min(waterMl / waterGoalMl, 1) : 0 }
    public var workoutFraction: Double { workoutDone ? 1 : 0 }

    public static let empty = DailyGoals(meals: 0, waterMl: 0, waterGoalMl: 0, workouts: 0)
}

/// XP totals, all-time and today, split by source.
public struct XPLedger: Sendable, Equatable {
    public var bySource: [XPSource: Int]
    public var todayBySource: [XPSource: Int]

    public init(bySource: [XPSource: Int] = [:], todayBySource: [XPSource: Int] = [:]) {
        self.bySource = bySource
        self.todayBySource = todayBySource
    }

    public var total: Int { bySource.values.reduce(0, +) }
    public var today: Int { todayBySource.values.reduce(0, +) }

    public static let empty = XPLedger()
}

/// The rank climbed with XP. Each rank costs a little more than the last, so the first ones come in days.
public struct XPRank: Sendable, Equatable {
    public let rank: Int
    /// XP earned inside the current rank.
    public let earned: Int
    /// XP the current rank needs in all.
    public let needed: Int

    public var fraction: Double { needed > 0 ? min(Double(earned) / Double(needed), 1) : 1 }
    public var remaining: Int { max(needed - earned, 0) }

    /// XP needed to go from `rank` to `rank + 1`.
    public static func cost(of rank: Int) -> Int { 100 + 50 * (max(rank, 1) - 1) }

    public init(xp: Int) {
        var rank = 1
        var left = max(xp, 0)
        while left >= Self.cost(of: rank) {
            left -= Self.cost(of: rank)
            rank += 1
        }
        self.rank = rank
        earned = left
        needed = Self.cost(of: rank)
    }
}

/// One day of the week under the streak.
public struct StreakWeekDay: Sendable, Equatable {
    public enum Mark: Sendable, Equatable { case active, frozen, missed }
    public let day: Date
    public let mark: Mark

    public init(day: Date, mark: Mark) {
        self.day = day
        self.mark = mark
    }

    public var active: Bool { mark == .active }
}

/// What the rewards screen shows: totals, rank, streak and today's goals.
public struct ProgressionSnapshot: Sendable, Equatable {
    public var ledger: XPLedger
    public var rank: XPRank
    /// Days in a row with anything logged, ending today (or yesterday while today is still open).
    public var streak: Int
    public var longestStreak: Int
    /// A freeze kept the streak yesterday and nothing is logged yet today.
    public var isStreakFrozen: Bool
    /// Freezes left this month.
    public var freezesLeft: Int
    /// Today already counts toward the streak.
    public var activeToday: Bool
    public var goals: DailyGoals
    /// The last seven days, oldest first.
    public var week: [StreakWeekDay]

    public static let empty = ProgressionSnapshot(
        ledger: .empty, rank: XPRank(xp: 0), streak: 0, longestStreak: 0, isStreakFrozen: false,
        freezesLeft: StreakHistory.freezesPerMonth, activeToday: false, goals: .empty, week: []
    )
}

public enum Progression {
    /// Computes everything from the history. `waterGoalMl` counts for days without a goal of their own.
    public static func snapshot(
        _ history: ActivityHistory, waterGoalMl: Double, now: Date, calendar: Calendar = .current
    ) -> ProgressionSnapshot {
        let today = calendar.startOfDay(for: now)
        func day(_ date: Date) -> Date { calendar.startOfDay(for: date) }
        func waterGoal(_ date: Date) -> Double { history.waterGoals[date] ?? waterGoalMl }
        func counts(_ dates: [Date]) -> [Date: Int] {
            dates.reduce(into: [:]) { $0[day($1), default: 0] += 1 }
        }

        let workoutsByDay = counts(history.workouts.filter { day($0) <= today })
        let foodsByDay = counts(history.foods.filter { day($0) <= today })
        let weighDays = Set(history.weighIns.map(day).filter { $0 <= today })
        let waterByDay = history.water.filter { day($0.at) <= today }
            .reduce(into: [Date: Double]()) { $0[day($1.at), default: 0] += $1.ml }

        var total: [XPSource: Int] = [:]
        var todays: [XPSource: Int] = [:]
        func add(_ source: XPSource, _ xp: Int, on date: Date) {
            guard xp > 0 else { return }
            total[source, default: 0] += xp
            if date == today { todays[source, default: 0] += xp }
        }

        for (date, count) in workoutsByDay { add(.workout, min(count, XPRules.workoutsPerDay) * XPRules.workout, on: date) }
        for (date, count) in foodsByDay { add(.meal, min(count, XPRules.mealsPerDay) * XPRules.meal, on: date) }
        for date in weighDays { add(.weighIn, XPRules.weighIn, on: date) }
        for (date, ml) in waterByDay {
            let needed = waterGoal(date)
            let counted = needed > 0 ? min(ml, needed) : ml
            // Paid per half glass, so a 125 ml tea glass counts too.
            let glassXP = Int((counted * Double(XPRules.waterGlass) / XPRules.waterGlassMl).rounded(.down))
            let goal = needed > 0 && ml >= needed ? XPRules.waterGoal : 0
            add(.water, glassXP + goal, on: date)
        }

        let goalDays = Set(workoutsByDay.keys).union(foodsByDay.keys).union(waterByDay.keys)
        for date in goalDays {
            let goals = DailyGoals(
                meals: foodsByDay[date] ?? 0, waterMl: waterByDay[date] ?? 0, waterGoalMl: waterGoal(date),
                workouts: workoutsByDay[date] ?? 0
            )
            if goals.isPerfect { add(.perfectDay, XPRules.perfectDay, on: date) }
        }

        // Any logged thing keeps the streak alive.
        let activeDays = goalDays.union(weighDays)
        // A day the food streak froze is frozen here as well: training now and then may have used this streak's own freezes
        // up, and it must never read shorter than the one on the Calories tab.
        let foodStreak = StreakHistory(trackedDays: Set(foodsByDay.keys), now: now, calendar: calendar)
        let streaks = StreakHistory(trackedDays: activeDays, alreadyFrozen: foodStreak.frozenDays, now: now, calendar: calendar)
        for run in streaks.runs {
            for bonus in XPRules.streakBonuses where run.length >= bonus.days {
                // The bonus lands on the day the run reached that length.
                add(.streak, bonus.xp, on: run.days[bonus.days - 1])
            }
        }

        let ledger = XPLedger(bySource: total, todayBySource: todays)
        let week: [StreakWeekDay] = (0..<7).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return StreakWeekDay(day: date, mark: activeDays.contains(date) ? .active : streaks.frozenDays.contains(date) ? .frozen : .missed)
        }
        return ProgressionSnapshot(
            ledger: ledger,
            rank: XPRank(xp: ledger.total),
            streak: streaks.current,
            longestStreak: streaks.longest,
            isStreakFrozen: streaks.isFrozen,
            freezesLeft: max(streaks.freezesLeft, foodStreak.current > 0 ? foodStreak.freezesLeft : 0),
            activeToday: activeDays.contains(today),
            goals: DailyGoals(
                meals: foodsByDay[today] ?? 0, waterMl: waterByDay[today] ?? 0, waterGoalMl: waterGoal(today),
                workouts: workoutsByDay[today] ?? 0
            ),
            week: week
        )
    }
}

/// What changed between two snapshots, in the terms a celebration needs.
public struct ProgressionChange: Sendable, Equatable {
    /// XP gained (never negative: a deletion is not celebrated).
    public let gainedXP: Int
    /// The source that gained the most XP today, for the toast's wording.
    public let mainSource: XPSource?
    /// The new rank when one or more ranks were crossed.
    public let newRank: Int?
    /// The streak grew today (first activity of the day, or a longer run).
    public let streakExtendedTo: Int?
    /// A daily goal turned complete; ordered meal, water, workout.
    public let goalsCompleted: [Goal]
    public let perfectDay: Bool

    public enum Goal: String, Sendable, CaseIterable { case meals, water, workout }

    public var isEmpty: Bool { gainedXP == 0 && newRank == nil && streakExtendedTo == nil && goalsCompleted.isEmpty }

    public static func between(_ old: ProgressionSnapshot, _ new: ProgressionSnapshot) -> ProgressionChange {
        let gained = max(new.ledger.total - old.ledger.total, 0)
        let main = XPSource.allCases
            .map { ($0, (new.ledger.todayBySource[$0] ?? 0) - (old.ledger.todayBySource[$0] ?? 0)) }
            .filter { $0.1 > 0 && $0.0 != .streak && $0.0 != .perfectDay }
            .max { $0.1 < $1.1 }?.0
        var goals: [Goal] = []
        if new.goals.mealsDone, !old.goals.mealsDone { goals.append(.meals) }
        if new.goals.waterDone, !old.goals.waterDone { goals.append(.water) }
        if new.goals.workoutDone, !old.goals.workoutDone { goals.append(.workout) }
        return ProgressionChange(
            gainedXP: gained,
            mainSource: main,
            newRank: new.rank.rank > old.rank.rank ? new.rank.rank : nil,
            streakExtendedTo: new.activeToday && !old.activeToday && new.streak > 0 ? new.streak : nil,
            goalsCompleted: goals,
            perfectDay: new.goals.isPerfect && !old.goals.isPerfect
        )
    }
}
