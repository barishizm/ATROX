import Foundation
import StrengthKit
import SwiftData

/// A calendar month or year to look back on.
public struct RecapPeriod: Sendable, Hashable, Identifiable {
    public enum Kind: String, Sendable { case month, year }

    public let kind: Kind
    public let start: Date
    /// Exclusive.
    public let end: Date

    public var id: String { "\(kind.rawValue)-\(Int(start.timeIntervalSince1970))" }

    public static func containing(_ date: Date, kind: Kind, calendar: Calendar = .current) -> RecapPeriod {
        let interval = calendar.dateInterval(of: kind == .year ? .year : .month, for: date) ?? DateInterval(start: date, duration: 86_400)
        return RecapPeriod(kind: kind, start: interval.start, end: interval.end)
    }

    /// Enough trained days for a story that says something.
    public var minimumDays: Int { kind == .year ? 8 : 4 }

    public func trainedDays(in days: Set<Int>, calendar: Calendar = .current) -> Int {
        let first = ScoreCalculator.dayNumber(start, calendar: calendar), last = ScoreCalculator.dayNumber(end, calendar: calendar)
        return days.count { $0 >= first && $0 < last }
    }

    /// What is worth offering today: the year from mid-December to mid-January, the month before in the first days of
    /// a new one. nil when there is not enough training in it, or it `isSeen`.
    public static func suggested(
        on now: Date, trainedDays: Set<Int>, calendar: Calendar = .current, isSeen: (RecapPeriod) -> Bool = { _ in false }
    ) -> RecapPeriod? {
        let parts = calendar.dateComponents([.month, .day], from: now)
        guard let month = parts.month, let day = parts.day else { return nil }
        var candidates: [RecapPeriod] = []
        if month == 12, day >= 15 { candidates.append(.containing(now, kind: .year, calendar: calendar)) }
        if month == 1, day <= 15, let last = calendar.date(byAdding: .month, value: -1, to: now) {
            candidates.append(.containing(last, kind: .year, calendar: calendar))
        }
        if day <= 5, let last = calendar.date(byAdding: .month, value: -1, to: now) {
            candidates.append(.containing(last, kind: .month, calendar: calendar))
        }
        return candidates.first { $0.trainedDays(in: trainedDays, calendar: calendar) >= $0.minimumDays && !isSeen($0) }
    }
}

/// One finished workout as the recap needs it.
public struct RecapWorkout: Sendable, Equatable {
    public struct Lift: Sendable, Equatable {
        /// Catalog slug or custom UUID string.
        public var exerciseId: String
        /// Completed sets without warm-ups.
        public var sets: [SetInput]

        public init(exerciseId: String, sets: [SetInput]) {
            self.exerciseId = exerciseId
            self.sets = sets
        }
    }

    public var startedAt: Date
    public var duration: TimeInterval
    public var lifts: [Lift]

    public init(startedAt: Date, duration: TimeInterval, lifts: [Lift]) {
        self.startedAt = startedAt
        self.duration = duration
        self.lifts = lifts
    }
}

/// A month or a year of training in numbers.
public struct TrainingRecap: Sendable, Equatable {
    /// A month of the year, or a Monday-to-Sunday week of the month.
    public struct Part: Sendable, Equatable, Identifiable {
        public var start: Date
        public var workouts: Int
        public var volumeKg: Double
        public var id: Date { start }
    }

    public struct Favourite: Sendable, Equatable, Identifiable {
        public var exerciseId: String
        public var sets: Int
        public var id: String { exerciseId }
    }

    /// How far a lift came: the estimated max of its first day in the period and the best one after it.
    public struct Gain: Sendable, Equatable {
        public var exerciseId: String
        public var fromKg: Double
        public var toKg: Double
        public var addedKg: Double { toKg - fromKg }
    }

    public var period: RecapPeriod
    public var workouts: Int
    public var trainedDays: Set<Int>
    public var duration: TimeInterval
    public var sets: Int
    public var repetitions: Int
    public var volumeKg: Double
    /// The longest run of weeks in a row with a workout.
    public var bestWeekRun: Int
    public var parts: [Part]
    /// At most three, most sets first.
    public var favourites: [Favourite]
    public var gain: Gain?
    /// Weighted sets per muscle.
    public var muscles: [String: Double]
    /// Lifts whose heaviest set or best estimated max of all time was done in the period.
    public var records: Int
    public var scoreFrom: Double?
    public var scoreTo: Double?

    public var isEmpty: Bool { workouts == 0 }
    /// The part with the most weight moved; without weights the one with the most workouts. nil when there is nothing to compare.
    public var bestPart: Part? {
        guard parts.count(where: { $0.workouts > 0 }) > 1 else { return nil }
        return parts.max { ($0.volumeKg, $0.workouts) < ($1.volumeKg, $1.workouts) }
    }
}

public enum TrainingRecapBuilder {
    /// Days a lift must have been trained on before its progress is called one.
    static let gainDays = 3
    /// A day this far above everything before it is a typing mistake until somebody says otherwise.
    /// Wider than the 12 % of a record: a recap looks at days weeks apart, and a beginner can add 15 % between two of them.
    static let outlierFactor = 1.25

    /// The estimated max of one set; nil when it says nothing about strength.
    public typealias Estimate = (_ exerciseId: String, _ set: SetInput) -> Double?
    public static func plainEstimate(_ exerciseId: String, _ set: SetInput) -> Double? {
        E1RMModel.standard.estimate(weightKg: set.weightKg, reps: set.reps, rir: set.rir)?.valueKg
    }

    public static func build(
        period: RecapPeriod, workouts all: [RecapWorkout], roles: [String: MuscleRoles], records: Int = 0, overall: [ScorePoint] = [],
        calendar: Calendar = .current, estimate: Estimate = plainEstimate
    ) -> TrainingRecap {
        let workouts = all.filter { $0.startedAt >= period.start && $0.startedAt < period.end }.sorted { $0.startedAt < $1.startedAt }
        let lifts = workouts.flatMap(\.lifts)
        let sets = lifts.flatMap(\.sets)
        var counts: [String: Int] = [:]
        for lift in lifts where !lift.sets.isEmpty { counts[lift.exerciseId, default: 0] += lift.sets.count }
        let favourites = counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(3)
        let entries = counts.map { VolumeEntry(day: 0, exerciseId: $0.key, sets: $0.value) }
        let score = scores(overall, in: period)
        return TrainingRecap(
            period: period, workouts: workouts.count,
            trainedDays: Set(workouts.map { ScoreCalculator.dayNumber($0.startedAt, calendar: calendar) }),
            duration: workouts.reduce(0) { $0 + max(0, $1.duration) }, sets: sets.count,
            repetitions: sets.reduce(0) { $0 + $1.reps }, volumeKg: volume(sets),
            bestWeekRun: weekRun(workouts.map(\.startedAt), calendar: calendar), parts: parts(period, workouts: workouts, calendar: calendar),
            favourites: favourites.map { .init(exerciseId: $0.key, sets: $0.value) }, gain: gain(workouts, calendar: calendar, estimate: estimate),
            muscles: MuscleVolume.sets(entries, roles: roles, days: 0...0), records: records, scoreFrom: score.from, scoreTo: score.to
        )
    }

    static func volume(_ sets: [SetInput]) -> Double { sets.reduce(0) { $0 + $1.weightKg * Double($1.reps) } }

    static func weekRun(_ dates: [Date], calendar: Calendar) -> Int {
        let weeks = Set(dates.map { WeekPeriod.containing($0, calendar: calendar).startDay }).sorted()
        var best = 0, run = 0, last: Int?
        for week in weeks {
            run = last == week - 7 ? run + 1 : 1
            best = max(best, run)
            last = week
        }
        return best
    }

    private static func parts(_ period: RecapPeriod, workouts: [RecapWorkout], calendar: Calendar) -> [TrainingRecap.Part] {
        var starts: [Date] = []
        if period.kind == .year {
            var next = period.start
            while next < period.end {
                starts.append(next)
                guard let after = calendar.date(byAdding: .month, value: 1, to: next) else { break }
                next = after
            }
        } else {
            var week = WeekPeriod.containing(period.start, calendar: calendar)
            while week.start < period.end {
                // The first week may begin in the month before.
                starts.append(max(week.start, period.start))
                week = week.shifted(weeks: 1, calendar: calendar)
            }
        }
        return starts.enumerated().map { index, start in
            let end = index + 1 < starts.count ? starts[index + 1] : period.end
            let inside = workouts.filter { $0.startedAt >= start && $0.startedAt < end }
            return .init(start: start, workouts: inside.count, volumeKg: volume(inside.flatMap(\.lifts).flatMap(\.sets)))
        }
    }

    /// The lift that came furthest in per cent. Compared day by day, so one light back-off set is no starting point.
    static func gain(_ workouts: [RecapWorkout], calendar: Calendar, estimate: Estimate = plainEstimate) -> TrainingRecap.Gain? {
        var best: [String: [Int: Double]] = [:]
        for workout in workouts {
            let day = ScoreCalculator.dayNumber(workout.startedAt, calendar: calendar)
            for lift in workout.lifts {
                let estimates = lift.sets.filter(\.countsForScore).compactMap { estimate(lift.exerciseId, $0) }
                guard let top = estimates.max(), top > 0 else { continue }
                best[lift.exerciseId, default: [:]][day] = max(best[lift.exerciseId]?[day] ?? 0, top)
            }
        }
        let gains = best.compactMap { id, days -> TrainingRecap.Gain? in
            var accepted: [Double] = []
            for value in days.sorted(by: { $0.key < $1.key }).map(\.value) where value <= (accepted.max() ?? value) * outlierFactor {
                accepted.append(value)
            }
            guard accepted.count >= gainDays, let first = accepted.first, let top = accepted.max(), top > first * 1.01 else { return nil }
            return .init(exerciseId: id, fromKg: first, toKg: top)
        }
        return gains.max { ($0.toKg / $0.fromKg, $1.exerciseId) < ($1.toKg / $1.fromKg, $0.exerciseId) }
    }

    /// The score the period began with (the last one before it, else the first inside) and the one it ended with.
    private static func scores(_ points: [ScorePoint], in period: RecapPeriod) -> (from: Double?, to: Double?) {
        let sorted = points.sorted { $0.date < $1.date }
        let inside = sorted.filter { $0.date >= period.start && $0.date < period.end }
        guard let last = inside.last else { return (nil, nil) }
        let base = sorted.last { $0.date < period.start } ?? (inside.count > 1 ? inside.first : nil)
        return (base?.score, last.score)
    }
}

extension TrainingStats {
    /// Finished workouts of a stretch of time with their completed sets, warm-ups left out.
    func recapWorkouts(context: ModelContext, userId: UUID, from: Date, to: Date) -> [RecapWorkout] {
        let told = WorkoutSource.onboarding.rawValue
        let rows = (try? context.fetch(FetchDescriptor<Workout>(
            predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil && $0.endedAt != nil && $0.startedAt >= from && $0.startedAt < to
                && $0.sourceRaw != told }
        ))) ?? []
        guard !rows.isEmpty else { return [] }
        // A year is thousands of sets: joined here, not with an identifier list that long in the query.
        let ids = Set(rows.map(\.id))
        let exercises = ((try? context.fetch(FetchDescriptor<WorkoutExercise>(
            predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil }
        ))) ?? []).filter { ids.contains($0.workoutId) }
        let exerciseIds = Set(exercises.map(\.id))
        let sets = ((try? context.fetch(FetchDescriptor<SetEntry>(
            predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil && $0.isCompleted }
        ))) ?? []).filter { exerciseIds.contains($0.workoutExerciseId) && $0.setType != .warmup }
        let setsByExercise = Dictionary(grouping: sets, by: \.workoutExerciseId)
        let byWorkout = Dictionary(grouping: exercises, by: \.workoutId)
        return rows.map { row in
            RecapWorkout(
                startedAt: row.startedAt, duration: row.endedAt.map { $0.timeIntervalSince(row.startedAt) } ?? 0,
                lifts: (byWorkout[row.id] ?? []).compactMap { exercise in
                    guard let id = exercise.exerciseId ?? exercise.customExerciseId?.uuidString else { return nil }
                    return .init(exerciseId: id, sets: (setsByExercise[exercise.id] ?? []).map {
                        SetInput(weightKg: $0.weightKg, reps: $0.reps, rir: $0.rir, setType: $0.setType, isCompleted: true)
                    })
                }
            )
        }
    }

    public func recap(
        userId: UUID, period: RecapPeriod, population: ReferencePopulation, estimate: @Sendable (String, SetInput) -> Double?
    ) -> TrainingRecap {
        let context = ModelContext(modelContainer)
        let from = period.start, to = period.end
        let workouts = recapWorkouts(context: context, userId: userId, from: from, to: to)
        // Only standing records are kept, one row per kind: counted by lift, whatever kinds it holds.
        let records = Set(((try? context.fetch(FetchDescriptor<PersonalRecord>(
            predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil && $0.date >= from && $0.date < to }
        ))) ?? []).filter { $0.kind == .weight || $0.kind == .e1rm }.compactMap { $0.exerciseId ?? $0.customExerciseId?.uuidString }).count
        let overall = snapshotSeries(context: context, userId: userId, scope: .overall, population: population, days: 36_500)["overall"] ?? []
        return TrainingRecapBuilder.build(
            period: period, workouts: workouts, roles: muscleRoles(context: context), records: records, overall: overall, calendar: calendar,
            estimate: estimate
        )
    }
}
