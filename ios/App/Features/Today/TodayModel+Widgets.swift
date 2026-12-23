import DataKit
import DesignSystem
import Foundation
import StrengthKit

extension TodayModel {
    /// What the widgets and Shortcuts show (P096), derived from the numbers the dashboard just loaded. nil until
    /// the training facts exist.
    func widgetSnapshot(pictures: [UUID: TrainingArt] = [:], now: Date = Date(), calendar: Calendar = .current) -> WidgetSnapshot? {
        guard let facts else { return nil }
        func widgetDay(_ day: PlannedDay) -> WidgetSnapshot.PlannedDay {
            WidgetSnapshot.PlannedDay(
                routineId: day.routineId, dayId: day.dayId, routineName: day.routineName, dayName: day.dayName,
                exerciseCount: day.exerciseCount, exercises: day.exercises.prefix(4).compactMap { names[HistoryContext.id(of: $0)] },
                art: pictures[day.dayId]?.rawValue
            )
        }
        var next: WidgetSnapshot.PlannedDay?
        if case .planned(let day) = plan { next = widgetDay(day) }
        return WidgetSnapshot(
            generatedAt: now,
            score: overall.map {
                let level = ScoreLevel(score: $0.score)
                return WidgetSnapshot.Score(
                    value: min(max(Int($0.score.rounded()), 0), 100), isProvisional: $0.provisional,
                    change: facts.overallChange.map { Int($0.rounded()) },
                    levelName: level.localizedName(locale: context.locale), level: ScoreLevel.allCases.firstIndex(of: level)
                )
            },
            next: next,
            week: plannedWeek.isEmpty ? nil : plannedWeek.mapValues(widgetDay),
            days: Array(programDays.prefix(14).map(widgetDay)),
            weeklyDone: facts.workoutsThisWeek,
            weeklyGoal: facts.goal,
            streakWeeks: facts.streakWeeks,
            trainedToday: facts.trainedToday,
            weekEndsAt: WeekPeriod.containing(now, calendar: calendar).end
        )
    }
}
