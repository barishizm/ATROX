import Foundation
import SwiftData

/// All training so far, in the figures a person tells others.
public struct TrainingTotals: Sendable, Equatable {
    public var workouts: Int
    public var duration: TimeInterval
    public var volumeKg: Double
    /// Workouts a month, oldest first; the last one is the month that runs.
    public var months: [Int]

    /// The bars cover a year at most, and half a year for someone who began lately.
    static let monthsAtMost = 12
    static let monthsAtLeast = 6

    static func make(_ workouts: [RecapWorkout], now: Date, calendar: Calendar) -> TrainingTotals {
        let current = calendar.dateInterval(of: .month, for: now)?.start ?? now
        func month(_ offset: Int) -> Date { calendar.date(byAdding: .month, value: offset, to: current) ?? current }
        let counts = (0..<monthsAtMost).reversed().map { back in
            let start = month(-back), end = month(1 - back)
            return workouts.count { $0.startedAt >= start && $0.startedAt < end }
        }
        let begun = Array(counts.drop { $0 == 0 })
        return TrainingTotals(
            workouts: workouts.count, duration: workouts.reduce(0) { $0 + max(0, $1.duration) },
            volumeKg: TrainingRecapBuilder.volume(workouts.flatMap(\.lifts).flatMap(\.sets)),
            months: begun.count < monthsAtLeast ? Array(counts.suffix(monthsAtLeast)) : begun
        )
    }
}

extension TrainingStats {
    public func totals(userId: UUID) -> TrainingTotals {
        let workouts = recapWorkouts(context: ModelContext(modelContainer), userId: userId, from: .distantPast, to: .distantFuture)
        return TrainingTotals.make(workouts, now: clock(), calendar: calendar)
    }
}
