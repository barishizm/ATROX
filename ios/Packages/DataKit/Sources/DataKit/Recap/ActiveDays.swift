import Foundation

/// The last year, day by day: where there was a workout and where food was logged.
public struct ActiveDays: Sendable, Equatable {
    /// Every day up to today, from the Monday of the week a year ago; see `FrequencyCalendar`.
    public let cells: [CalendarCell]
    /// The numbers of the days with food.
    public let food: Set<Int>

    /// - Parameter workouts: finished workouts by day number, as far back as there are any.
    public init(workouts: [Int: Int], food: [Date], now: Date, calendar: Calendar = .current) {
        let today = ScoreCalculator.dayNumber(now, calendar: calendar)
        let cells = FrequencyCalendar.cells(workouts: workouts, today: today, months: 12, calendar: calendar)
        let shown = (cells.first?.day ?? today)...today
        self.cells = cells
        self.food = Set(food.map { ScoreCalculator.dayNumber($0, calendar: calendar) }.filter(shown.contains))
    }

    public var workoutDays: Int { cells.count { $0.workouts > 0 } }
    public var foodDays: Int { food.count }
    /// Weeks from Monday to Sunday; the last one ends today.
    public var weeks: Int { cells.last.map { $0.week + 1 } ?? 0 }
    /// The week of the first active day; nil for someone who has not begun.
    public var firstWeek: Int? { cells.first(where: isActive)?.week }

    public func isActive(_ cell: CalendarCell) -> Bool { cell.workouts > 0 || food.contains(cell.day) }

    /// Where the name of a month belongs when the weeks from `first` on are shown: above the week with its first day, and above
    /// the first week for the month that runs there, unless the next name would stand on it.
    public func months(from first: Int, calendar: Calendar = .current) -> [CalendarCell] {
        let begun = cells.filter { $0.week >= first && calendar.component(.day, from: $0.date) == 1 }
        guard let start = cells.first(where: { $0.week == first }), (begun.first?.week ?? .max) - first > 2 else { return begun }
        return [start] + begun
    }
}
