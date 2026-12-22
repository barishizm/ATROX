import Foundation
import StrengthKit

/// Pure history numbers (P042): month totals for the calendar and an exercise's progress over time.
public enum HistoryMath {
    // MARK: Calendar

    /// Totals of the finished workouts that started in one calendar month.
    public struct MonthSummary: Sendable, Equatable {
        public let workoutCount: Int
        public let trainedDays: Set<Int>
        public let totalDuration: TimeInterval
        public let totalVolumeKg: Double
        public let totalRepetitions: Int

        public init(workoutCount: Int, trainedDays: Set<Int>, totalDuration: TimeInterval, totalVolumeKg: Double, totalRepetitions: Int = 0) {
            self.workoutCount = workoutCount
            self.trainedDays = trainedDays
            self.totalDuration = totalDuration
            self.totalVolumeKg = totalVolumeKg
            self.totalRepetitions = totalRepetitions
        }
    }

    /// `[start, end)` of the calendar month containing `date`.
    public static func monthRange(containing date: Date, calendar: Calendar = .current) -> Range<Date> {
        let interval = calendar.dateInterval(of: .month, for: date) ?? DateInterval(start: date, duration: 86_400)
        return interval.start..<interval.end
    }

    /// Month totals; workouts outside the month are ignored.
    public static func monthSummary(
        of workouts: [WorkoutSnapshot], month: Date, calendar: Calendar = .current
    ) -> MonthSummary {
        let range = monthRange(containing: month, calendar: calendar)
        let inMonth = workouts.filter { range.contains($0.startedAt) && $0.endedAt != nil }
        return MonthSummary(
            workoutCount: inMonth.count,
            trainedDays: Set(inMonth.map { calendar.component(.day, from: $0.startedAt) }),
            totalDuration: inMonth.reduce(0) { $0 + ($1.duration ?? 0) },
            totalVolumeKg: inMonth.reduce(0) { $0 + WorkoutSummary.volume(of: $1) },
            totalRepetitions: inMonth.reduce(0) { $0 + WorkoutSummary.repetitions(of: $1) }
        )
    }

    /// Day-of-month numbers (1…31) with a workout, from start dates alone (cheap for a long history).
    public static func trainedDays(
        in dates: [Date], month: Date, calendar: Calendar = .current
    ) -> Set<Int> {
        let range = monthRange(containing: month, calendar: calendar)
        return Set(dates.filter(range.contains).map { calendar.component(.day, from: $0) })
    }

    // MARK: Exercise progress

    public struct ExercisePoint: Sendable, Equatable, Identifiable {
        public var id: Date { date }
        public let date: Date
        public let workoutId: UUID
        /// Best estimated 1RM of the session in kg; nil when no set could be estimated.
        public let e1rmKg: Double?
        public let bestWeightKg: Double
        public let volumeKg: Double
        /// Most repetitions in one set, and in the whole session.
        public let bestReps: Int
        public let totalReps: Int
    }

    public struct ExerciseProgress: Sendable, Equatable {
        /// Oldest first (chart order).
        public let points: [ExercisePoint]
        public let heaviest: SetSnapshot?
        public let bestE1rmKg: Double?
        public let lastDate: Date?
        public var sessionCount: Int { points.count }
        /// Never done with a weight: repetitions are the only thing that can grow.
        public var isBodyweightOnly: Bool { !points.isEmpty && points.allSatisfy { $0.bestWeightKg == 0 } }
    }

    /// Progress from an exercise's sessions (as `WorkoutRepository.history` returns them, newest first). Warm-ups and
    /// sets without reps are ignored.
    public static func progress(of sessions: [ExerciseSession]) -> ExerciseProgress {
        var heaviest: SetSnapshot?
        var points: [ExercisePoint] = []
        for session in sessions {
            let counted = session.sets.filter { $0.input.countsForScore }
            guard !counted.isEmpty else { continue }
            let e1rm = counted.compactMap {
                E1RMModel.standard.estimate(weightKg: $0.input.weightKg, reps: $0.input.reps, rir: $0.input.rir)?.valueKg
            }.max()
            // The same weight for more repetitions is the better set; without a weight repetitions are all there is.
            for set in counted {
                guard let best = heaviest?.input else { heaviest = set; continue }
                if (set.input.weightKg, set.input.reps) > (best.weightKg, best.reps) { heaviest = set }
            }
            points.append(
                ExercisePoint(
                    date: session.date, workoutId: session.workoutId, e1rmKg: e1rm,
                    bestWeightKg: counted.map(\.input.weightKg).max() ?? 0,
                    volumeKg: counted.reduce(0) { $0 + $1.input.weightKg * Double($1.input.reps) },
                    bestReps: counted.map(\.input.reps).max() ?? 0, totalReps: counted.reduce(0) { $0 + $1.input.reps }
                )
            )
        }
        points.sort { $0.date < $1.date }
        return ExerciseProgress(
            points: points, heaviest: heaviest, bestE1rmKg: points.compactMap(\.e1rmKg).max(), lastDate: points.last?.date
        )
    }
}
