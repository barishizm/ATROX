import Foundation
import Testing

@testable import DataKit
@testable import StrengthKit

@MainActor
@Suite struct LiftGoalTests {
    private func store(_ user: UUID = UUID(), _ defaults: UserDefaults? = nil) -> LiftGoalStore {
        LiftGoalStore(userId: user, defaults: defaults ?? UserDefaults(suiteName: "goals-\(UUID().uuidString)") ?? .standard)
    }

    @Test func aGoalIsKeptPerUserAndMovesItsTargetWithoutLosingItsStart() throws {
        let defaults = try #require(UserDefaults(suiteName: "goals-\(UUID().uuidString)"))
        let user = UUID()
        let first = store(user, defaults)
        first.set(exerciseId: "bench", targetKg: 100, currentKg: 80)
        first.set(exerciseId: "bench", targetKg: 110, currentKg: 90)
        #expect(store(user, defaults).goals == first.goals)
        #expect(first.open.count == 1)
        #expect(first.goal(for: "bench")?.startKg == 80)
        #expect(first.goal(for: "bench")?.targetKg == 110)
        #expect(store(UUID(), defaults).goals.isEmpty)
    }

    @Test func threeGoalsAtMost() {
        let store = store()
        for id in ["a", "b", "c", "d"] { store.set(exerciseId: id, targetKg: 50, currentKg: 40) }
        #expect(store.open.map(\.exerciseId) == ["a", "b", "c"])
        #expect(store.canAdd("a"))
        #expect(!store.canAdd("d"))
    }

    @Test func aReachedGoalIsReportedOnceAndMakesRoom() {
        let store = store()
        store.set(exerciseId: "a", targetKg: 50, currentKg: 40)
        store.set(exerciseId: "b", targetKg: 50, currentKg: 40)
        #expect(store.settle(estimates: ["a": 49.9, "b": 50]).map(\.exerciseId) == ["b"])
        #expect(store.settle(estimates: ["b": 60]).isEmpty)
        #expect(store.open.map(\.exerciseId) == ["a"])
        store.set(exerciseId: "b", targetKg: 60, currentKg: 50)
        #expect(store.goals.count == 2)
        #expect(store.goal(for: "b")?.startKg == 50)
    }

    @Test func theWayIsMeasuredFromTheStart() {
        let goal = LiftGoal(exerciseId: "a", targetKg: 100, startKg: 80, createdAt: .now)
        #expect(goal.fraction(at: 90) == 0.5)
        #expect(goal.fraction(at: 70) == 0)
        #expect(goal.fraction(at: 120) == 1)
    }

    @Test func theDateIsReadOffTheForecast() {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        func progress(_ bands: [(Double, Double)]) -> ExerciseProgress {
            ExerciseProgress(
                exerciseId: "a", points: [ProgressPoint(day: 0, date: day, e1rmKg: 80, isRecord: false)],
                trend: .init(status: .ok, sessionCount: 1, spanDays: 0), trendLine: [],
                forecast: bands.map {
                    ForecastBand(weeks: $0.0, date: day.addingTimeInterval($0.0 * 604_800), e1rmKg: $0.1, low: $0.1, high: $0.1)
                },
                plateauZones: [], plateau: .progressing, score: .init(status: .ok), today: 0
            )
        }
        let rising = progress([(4, 82), (8, 84), (12, 86)])
        #expect(GoalOutlook.make(target: 83, current: 80, progress: rising, now: day) == .around(day.addingTimeInterval(6 * 604_800)))
        #expect(GoalOutlook.make(target: 100, current: 80, progress: rising, now: day) == .beyondForecast)
        #expect(GoalOutlook.make(target: 80, current: 80, progress: rising, now: day) == .reached)
        #expect(GoalOutlook.make(target: 83, current: 80, progress: progress([(4, 80), (8, 79)])) == .unknown)
        #expect(GoalOutlook.make(target: 83, current: 80, progress: nil) == .unknown)
        let later = day.addingTimeInterval(20 * 604_800)
        #expect(GoalOutlook.make(target: 83, current: 80, progress: rising, now: later) == .unknown, "that day has passed")
    }
}
