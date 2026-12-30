import Foundation
import StrengthKit
import SwiftData

/// Reads for the weekly summary (P070).
extension TrainingStats {
    /// The summary of the Monday-to-Sunday week containing `date`.
    public func weeklySummary(
        userId: UUID, weekContaining date: Date, population: ReferencePopulation, goal: Int? = nil
    ) -> WeeklySummary {
        let period = WeekPeriod.containing(date, calendar: calendar)
        return summaries(from: period, count: 1, userId: userId, population: population, goal: goal)[0]
    }

    /// The weeks to browse, newest first: the week of `now` and `count - 1` before it.
    public func weeklySummaries(userId: UUID, population: ReferencePopulation, count: Int, goal: Int? = nil) -> [WeeklySummary] {
        guard count > 0 else { return [] }
        let current = WeekPeriod.containing(clock(), calendar: calendar)
        return summaries(from: current, count: count, userId: userId, population: population, goal: goal)
    }

    /// `newest` and the weeks before it. However many they are, the training is read once.
    private func summaries(
        from newest: WeekPeriod, count: Int, userId: UUID, population: ReferencePopulation, goal: Int?
    ) -> [WeeklySummary] {
        let context = ModelContext(modelContainer)
        let oldest = newest.shifted(weeks: 1 - count, calendar: calendar)
        let allTime = 36_500
        var input = WeeklySummaryInput(
            period: newest, workouts: finishedWorkouts(context: context, userId: userId).map(\.startedAt),
            entries: volumeEntries(context: context, userId: userId, sinceDay: oldest.startDay - 7),
            roles: muscleRoles(context: context), records: records(context: context, userId: userId, from: oldest.start, to: newest.end),
            goal: goal ?? profileGoal(context: context, userId: userId),
            overall: snapshotSeries(context: context, userId: userId, scope: .overall, population: population, days: allTime)["overall"] ?? [],
            exercises: snapshotSeries(context: context, userId: userId, scope: .exercise, population: population, days: allTime)
        )
        return (0..<count).map { offset in
            input.period = newest.shifted(weeks: -offset, calendar: calendar)
            return WeeklySummaryBuilder.build(input, calendar: calendar)
        }
    }

    /// The records of a stretch of time with the sets that hold them.
    private func records(context: ModelContext, userId: UUID, from: Date, to: Date) -> [RecordHighlight] {
        let rows = (try? context.fetch(FetchDescriptor<PersonalRecord>(
            predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil && $0.exerciseId != nil && $0.date >= from && $0.date < to }
        ))) ?? []
        let ids = rows.compactMap(\.setId)
        let sets = ids.isEmpty ? [] : (try? context.fetch(FetchDescriptor<SetEntry>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
        let lifts = Dictionary(sets.map { ($0.id, RecordHighlight.Lift(weightKg: $0.weightKg, reps: $0.reps)) }) { first, _ in first }
        return rows.compactMap { row in
            row.exerciseId.map {
                RecordHighlight(exerciseId: $0, kind: row.kind, value: row.value, date: row.date, lift: row.setId.flatMap { lifts[$0] })
            }
        }
    }
}
