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

/// Days as a set, the form the streak is worked out from.
public enum NutritionStreak {
    /// The start-of-day of every date.
    public static func trackedDays(_ dates: [Date], calendar: Calendar = .current) -> Set<Date> {
        Set(dates.map { calendar.startOfDay(for: $0) })
    }
}

/// One run of logged days. A frozen day in between holds the run together but is not counted.
public struct StreakRun: Equatable, Sendable {
    /// The logged days, oldest first; never empty.
    public let days: [Date]
    /// The run still counts today: nothing after it is lost yet.
    public let isCurrent: Bool

    public var start: Date { days[0] }
    public var end: Date { days[days.count - 1] }
    public var length: Int { days.count }
}

/// What one calendar day shows in the streak history. The two flags say how a day joins its neighbours in the run.
public enum StreakDayState: Equatable, Sendable {
    case logged(joinsPrevious: Bool, joinsNext: Bool)
    /// Nothing logged, but a freeze kept the streak.
    case frozen(joinsPrevious: Bool, joinsNext: Bool)
    /// The first missed day without a freeze left: the streak broke here.
    case broken
    case missed
    /// Today with nothing logged yet: the streak is still alive.
    case open
    case future
}

/// The day streak and its freezes: every run, the days a freeze saved, and a state per day.
///
/// A missed day does not end a streak while its calendar month has a freeze left; it uses one up, and the next logged day
/// counts on from where the run stood. Freezes are not collected: every month starts with the same number. It is all read
/// from the logged days, so it is the same on every device and a day logged afterwards gives its freeze back.
public struct StreakHistory: Equatable, Sendable {
    public static let freezesPerMonth = 4

    /// Oldest first.
    public let runs: [StreakRun]
    public let frozenDays: Set<Date>
    /// Freezes left in the month of today.
    public let freezesLeft: Int
    /// The streak stands on a freeze: the last day that ended was missed, and today has nothing logged yet.
    public let isFrozen: Bool

    private let trackedDays: Set<Date>
    private let today: Date
    private let calendar: Calendar

    /// - Parameter alreadyFrozen: days another streak has frozen. They cost this one a freeze as well, but hold it even when it has none left.
    public init(trackedDays: Set<Date>, alreadyFrozen: Set<Date> = [], now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let days = Set(trackedDays.map { calendar.startOfDay(for: $0) }.filter { $0 <= today })
        var runs: [StreakRun] = []
        var frozen: Set<Date> = []
        var used: [Date: Int] = [:]

        func month(_ day: Date) -> Date { calendar.dateInterval(of: .month, for: day)?.start ?? day }
        func next(_ day: Date) -> Date { Self.day(1, after: day, calendar) }
        /// Freezes the days after `last` until `end`, as far as the freezes go; whether they reached it.
        func bridge(from last: Date, to end: Date) -> Bool {
            var day = next(last)
            while day < end {
                if used[month(day), default: 0] < Self.freezesPerMonth {
                    used[month(day), default: 0] += 1
                } else if !alreadyFrozen.contains(day) {
                    return false
                }
                frozen.insert(day)
                day = next(day)
            }
            return true
        }

        var run: [Date] = []
        for day in days.sorted() {
            if let last = run.last, !bridge(from: last, to: day) {
                runs.append(StreakRun(days: run, isCurrent: false))
                run = []
            }
            run.append(day)
        }
        if let last = run.last { runs.append(StreakRun(days: run, isCurrent: bridge(from: last, to: today))) }

        self.runs = runs
        frozenDays = frozen
        freezesLeft = Self.freezesPerMonth - used[month(today), default: 0]
        isFrozen = runs.last?.isCurrent == true && !days.contains(today) && frozen.contains(Self.day(-1, after: today, calendar))
        self.trackedDays = days
        self.today = today
        self.calendar = calendar
    }

    /// Logged days of the run that still counts today; 0 without one.
    public var current: Int { runs.last(where: \.isCurrent)?.length ?? 0 }
    public var longest: Int { runs.map(\.length).max() ?? 0 }
    public var loggedToday: Bool { trackedDays.contains(today) }

    public func state(of date: Date) -> StreakDayState {
        let day = calendar.startOfDay(for: date)
        if day > today { return .future }
        let before = holds(Self.day(-1, after: day, calendar))
        let after = holds(Self.day(1, after: day, calendar))
        if trackedDays.contains(day) { return .logged(joinsPrevious: before, joinsNext: after) }
        if frozenDays.contains(day) { return .frozen(joinsPrevious: before, joinsNext: after) }
        if day == today { return .open }
        return before ? .broken : .missed
    }

    private func holds(_ day: Date) -> Bool { trackedDays.contains(day) || frozenDays.contains(day) }

    private static func day(_ offset: Int, after day: Date, _ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: offset, to: day).map { calendar.startOfDay(for: $0) }
            ?? day.addingTimeInterval(Double(offset) * 86_400)
    }
}
