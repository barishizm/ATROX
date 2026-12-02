import Foundation

/// How the day's calorie target is split over the meals.
public enum MealBudget {
    /// Share of the daily calories per meal: breakfast 30 %, lunch 40 %, dinner 25 %, snacks 5 %.
    public static func share(of meal: MealType) -> Double {
        switch meal {
        case .breakfast: 0.30
        case .lunch: 0.40
        case .dinner: 0.25
        case .snack: 0.05
        }
    }

    /// Calories per meal for a daily target; the parts always add up to `total`.
    public static func calories(total: Int) -> [MealType: Int] {
        var result: [MealType: Int] = [:]
        var assigned = 0
        for meal in MealType.allCases where meal != .snack {
            let value = Int((Double(total) * share(of: meal)).rounded())
            result[meal] = value
            assigned += value
        }
        result[.snack] = max(total - assigned, 0)
        return result
    }
}

/// Day streak of food logging: consecutive days with at least one entry.
public enum NutritionStreak {
    /// How many days in a row ending today (or yesterday while today is still open) have food logged.
    public static func current(trackedDays: Set<Date>, now: Date, calendar: Calendar = .current) -> Int {
        var day = calendar.startOfDay(for: now)
        if !trackedDays.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        var streak = 0
        while trackedDays.contains(day) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return streak
    }

    /// The start-of-day of every date.
    public static func trackedDays(_ dates: [Date], calendar: Calendar = .current) -> Set<Date> {
        Set(dates.map { calendar.startOfDay(for: $0) })
    }
}

/// One unbroken run of logged days.
public struct StreakRun: Equatable, Sendable {
    public let start: Date
    public let end: Date
    public let length: Int
    /// The run still counts today: it ends today, or yesterday while today is open.
    public let isCurrent: Bool
}

/// What one calendar day shows in the streak history.
public enum StreakDayState: Equatable, Sendable {
    /// Food logged; `position` says how the day joins its neighbours in the run.
    case logged(joinsPrevious: Bool, joinsNext: Bool)
    /// The first missed day after a run: the streak broke here.
    case broken
    case missed
    /// Today with nothing logged yet: the streak is still alive.
    case open
    case future
}

/// The history behind the streak: every run, the longest one, and a state per day.
public enum StreakHistory {
    /// Runs of consecutive logged days, oldest first.
    public static func runs(trackedDays: Set<Date>, now: Date, calendar: Calendar = .current) -> [StreakRun] {
        let today = calendar.startOfDay(for: now)
        let days = trackedDays.map { calendar.startOfDay(for: $0) }.filter { $0 <= today }.sorted()
        guard var start = days.first else { return [] }
        var previous = start
        var length = 1
        var result: [StreakRun] = []
        func close(end: Date) {
            let next = calendar.date(byAdding: .day, value: 1, to: end) ?? end
            result.append(StreakRun(start: start, end: end, length: length, isCurrent: end == today || next == today))
        }
        for day in days.dropFirst() {
            if calendar.date(byAdding: .day, value: 1, to: previous) == day {
                length += 1
            } else {
                close(end: previous)
                start = day
                length = 1
            }
            previous = day
        }
        close(end: previous)
        return result
    }

    public static func longest(_ runs: [StreakRun]) -> Int { runs.map(\.length).max() ?? 0 }

    public static func state(of day: Date, trackedDays: Set<Date>, now: Date, calendar: Calendar = .current) -> StreakDayState {
        let day = calendar.startOfDay(for: day)
        let today = calendar.startOfDay(for: now)
        if day > today { return .future }
        let before = calendar.date(byAdding: .day, value: -1, to: day).map { trackedDays.contains($0) } ?? false
        let after = calendar.date(byAdding: .day, value: 1, to: day).map { trackedDays.contains($0) && $0 <= today } ?? false
        if trackedDays.contains(day) { return .logged(joinsPrevious: before, joinsNext: after) }
        if day == today { return .open }
        return before ? .broken : .missed
    }
}
