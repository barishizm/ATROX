import Foundation
import Observation

/// "Bench 100 kg": an estimated one-rep max the user wants to reach on one scored exercise.
public struct LiftGoal: Codable, Sendable, Equatable, Identifiable {
    /// The scored exercise (`ScoreCalculator.scoringId`); one goal per exercise.
    public let exerciseId: String
    public var targetKg: Double
    /// The estimate when the goal was set: where the way begins.
    public var startKg: Double
    public var createdAt: Date
    public var reachedAt: Date?
    public var id: String { exerciseId }

    public init(exerciseId: String, targetKg: Double, startKg: Double, createdAt: Date, reachedAt: Date? = nil) {
        self.exerciseId = exerciseId
        self.targetKg = targetKg
        self.startKg = startKg
        self.createdAt = createdAt
        self.reachedAt = reachedAt
    }

    /// 0…1 of the way from the start to the target. An estimate below the start is the start, not less than nothing.
    public func fraction(at currentKg: Double) -> Double {
        guard targetKg > startKg else { return currentKg >= targetKg ? 1 : 0 }
        return min(max((currentKg - startKg) / (targetKg - startKg), 0), 1)
    }
}

/// When a goal comes within reach if the lift keeps moving the way it has.
public enum GoalOutlook: Sendable, Equatable {
    case reached
    case around(Date)
    /// The lift rises, but the target lies behind the last week that is forecast.
    case beyondForecast
    /// Too few sessions, or no rise to go by.
    case unknown

    public static func make(target: Double, current: Double, progress: ExerciseProgress?, now: Date = Date()) -> GoalOutlook {
        if current >= target { return .reached }
        guard let progress, let last = progress.points.last, let final = progress.forecast.last, final.e1rmKg > last.e1rmKg else { return .unknown }
        var from = (date: last.date, kg: last.e1rmKg)
        for band in progress.forecast {
            if band.e1rmKg >= target {
                let share = band.e1rmKg > from.kg ? min(max((target - from.kg) / (band.e1rmKg - from.kg), 0), 1) : 1
                let date = from.date.addingTimeInterval(band.date.timeIntervalSince(from.date) * share)
                // The last session may be weeks old: a date that has passed without the target is no forecast.
                return date >= now ? .around(date) : .unknown
            }
            from = (band.date, band.e1rmKg)
        }
        return .beyondForecast
    }
}

/// The goals of one user, kept on the device like the weekly plan (`RoutinePlanStore`).
@MainActor
@Observable
public final class LiftGoalStore {
    /// More than three things to chase is no goal.
    public static let limit = 3

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key: String
    /// Open goals first, in the order they were set; reached ones after them, newest first.
    public private(set) var goals: [LiftGoal]

    public init(userId: UUID, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        key = "goals.lift.v1.\(userId.uuidString)"
        goals = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([LiftGoal].self, from: $0) } ?? []
    }

    public var open: [LiftGoal] { goals.filter { $0.reachedAt == nil } }
    public var reached: [LiftGoal] { goals.filter { $0.reachedAt != nil } }
    public func goal(for exerciseId: String) -> LiftGoal? { open.first { $0.exerciseId == exerciseId } }
    public func canAdd(_ exerciseId: String) -> Bool { goal(for: exerciseId) != nil || open.count < Self.limit }

    /// Sets a goal, or moves the target of the one that exists. A moved target keeps where it started.
    public func set(exerciseId: String, targetKg: Double, currentKg: Double, now: Date = Date()) {
        guard targetKg.isFinite, targetKg > 0, canAdd(exerciseId) else { return }
        if let index = goals.firstIndex(where: { $0.exerciseId == exerciseId && $0.reachedAt == nil }) {
            goals[index].targetKg = targetKg
        } else {
            goals.removeAll { $0.exerciseId == exerciseId }  // a reached goal makes room for the next one
            goals.insert(LiftGoal(exerciseId: exerciseId, targetKg: targetKg, startKg: currentKg, createdAt: now), at: open.count)
        }
        save()
    }

    public func remove(_ exerciseId: String) {
        goals.removeAll { $0.exerciseId == exerciseId }
        save()
    }

    /// Marks the goals the current estimates have reached and returns them, each only once.
    @discardableResult
    public func settle(estimates: [String: Double], now: Date = Date()) -> [LiftGoal] {
        var done: [LiftGoal] = []
        for index in goals.indices where goals[index].reachedAt == nil {
            guard let current = estimates[goals[index].exerciseId], current >= goals[index].targetKg else { continue }
            goals[index].reachedAt = now
            done.append(goals[index])
        }
        if !done.isEmpty {
            goals = open + reached.sorted { ($0.reachedAt ?? now) > ($1.reachedAt ?? now) }
            save()
        }
        return done
    }

    private func save() { defaults.set(try? JSONEncoder().encode(goals), forKey: key) }
}
