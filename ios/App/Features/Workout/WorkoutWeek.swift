import DataKit
import Foundation

/// The seven days of the current week as the Workout tab's strip shows them: which program day is planned on each,
/// which days were trained, and which one is today.
struct WorkoutWeek: Equatable {
    struct Planned: Equatable {
        let routineId: UUID
        let dayId: UUID
        /// The day's own name ("Push"); for a one-day program the program's name.
        let name: String
    }

    struct Day: Equatable, Identifiable {
        let date: Date
        /// Calendar weekday, 1 = Sunday … 7 = Saturday (the key of `RoutinePlanStore.dayByWeekday`).
        let weekday: Int
        let isToday: Bool
        let trained: Bool
        let planned: Planned?
        var id: Int { weekday }
    }

    let days: [Day]

    var today: Day? { days.first(where: \.isToday) }

    /// Planned days in this week.
    var plannedCount: Int { days.filter { $0.planned != nil }.count }

    /// Days of this week that have a finished workout.
    var trainedCount: Int { days.filter(\.trained).count }

    /// The first planned day after `weekday`, wrapping round the week.
    func nextPlanned(after weekday: Int) -> Day? {
        guard let index = days.firstIndex(where: { $0.weekday == weekday }) else { return nil }
        for step in 1..<days.count {
            let day = days[(index + step) % days.count]
            if day.planned != nil { return day }
        }
        return nil
    }

    /// - Parameters:
    ///   - trainedDays: day numbers (`ScoreCalculator.dayNumber`) with at least one finished workout.
    static func make(
        today: Date, calendar: Calendar, routines: [RoutineSnapshot], dayByWeekday: [Int: UUID], trainedDays: Set<Int>
    ) -> WorkoutWeek {
        // Monday to Sunday everywhere: the same week the goal, the streak and the Sunday summary count.
        let start = WeekPeriod.containing(today, calendar: calendar).start
        let days = (0..<7).compactMap { offset -> Day? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let weekday = calendar.component(.weekday, from: date)
            return Day(
                date: date, weekday: weekday, isToday: calendar.isDate(date, inSameDayAs: today),
                trained: trainedDays.contains(ScoreCalculator.dayNumber(date, calendar: calendar)),
                planned: dayByWeekday[weekday].flatMap { planned(dayId: $0, in: routines) }
            )
        }
        return WorkoutWeek(days: days)
    }

    static func planned(dayId: UUID, in routines: [RoutineSnapshot]) -> Planned? {
        for routine in routines {
            if let day = routine.days.first(where: { $0.id == dayId }) {
                return Planned(routineId: routine.id, dayId: day.id, name: day.name.isEmpty ? routine.name : day.name)
            }
        }
        return nil
    }
}
