@testable import DataKit
import Foundation
import StrengthKit
import Testing

@Suite struct RecordBookTests {
    private let bench = ExerciseRef.catalog("barbell_bench_press")

    private func set(day: Int, order: Int = 0, _ kg: Double, _ reps: Int) -> RecordSet {
        RecordSet(id: UUID(), date: Date(timeIntervalSince1970: Double(day) * 86_400), order: order, weightKg: kg, reps: reps)
    }

    @Test func aFirstEntryIsTheBestButBeatNothing() throws {
        let record = try #require(RecordBook.record(of: bench, sets: [set(day: 1, 60, 8)]))
        #expect(record.best.weightKg == 60 && record.best.reps == 8 && record.best.gain == nil)
        #expect(record.e1rm?.gain == nil)
    }

    @Test func aHeavierSetSaysHowMuchWasAdded() throws {
        let heavier = set(day: 8, 62.5, 6)
        let record = try #require(RecordBook.record(of: bench, sets: [heavier, set(day: 1, 60, 8)]))
        #expect(record.best.weightKg == 62.5 && record.best.reps == 6)
        #expect(record.best.date == heavier.date)
        #expect(record.best.gain == .weight(kg: 2.5))
    }

    @Test func moreRepetitionsAtTheBestWeightTakeItsPlace() throws {
        let again = set(day: 15, 62.5, 8)
        let record = try #require(RecordBook.record(of: bench, sets: [set(day: 1, 60, 8), set(day: 8, 62.5, 6), again]))
        #expect(record.best.reps == 8 && record.best.date == again.date)
        #expect(record.best.gain == .reps(2))
    }

    @Test func onOneDayTheNewWeightIsTheNews() throws {
        let sets = [set(day: 1, 60, 8), set(day: 8, order: 0, 62.5, 5), set(day: 8, order: 1, 62.5, 6)]
        let record = try #require(RecordBook.record(of: bench, sets: sets))
        #expect(record.best.reps == 6)
        #expect(record.best.gain == .weight(kg: 2.5))
    }

    @Test func withoutAWeightTheLongestSetCounts() throws {
        let record = try #require(RecordBook.record(of: .catalog("pull_up"), sets: [set(day: 1, 0, 8), set(day: 3, 0, 11), set(day: 5, 0, 9)]))
        #expect(record.best.weightKg == 0 && record.best.reps == 11)
        #expect(record.best.gain == .reps(3))
        #expect(record.e1rm == nil)
    }

    @Test func nothingLoggedIsNoRecord() {
        #expect(RecordBook.record(of: bench, sets: []) == nil)
    }

    /// The book reads the history: a deleted workout is gone from it, warm-ups never were in it, and nothing is stored.
    @MainActor
    @Test func theBookFollowsTheHistory() async throws {
        let container = try DataStore.inMemory()
        let clock = TestClock()
        let workouts = SwiftDataWorkoutRepository(modelContainer: container, clock: clock.closure)
        let service = SwiftDataPersonalRecordService(modelContainer: container, clock: clock.closure)
        #expect(try await service.book(userId: testUser).isEmpty)

        func train(_ kg: Double, _ reps: Int, warmup: Bool = false) async throws -> UUID {
            let session = WorkoutSession(userId: testUser, workouts: workouts, records: service, clock: clock.closure)
            try await session.startEmpty()
            let exercise = try await session.addExercise(bench)
            let set = try #require(session.exercise(exercise)?.sets.first?.id)
            try await session.setWeight(set, kg: kg)
            try await session.setReps(set, reps: reps)
            if warmup { try await session.setType(set, to: .warmup) }
            _ = try await session.completeSet(set)
            let id = try #require(session.workout?.id)
            try await session.finish()
            clock.advance(by: 86_400)
            return id
        }
        _ = try await train(100, 5)
        let heavier = try await train(105, 5)
        _ = try await train(140, 5, warmup: true)
        let book = try await service.book(userId: testUser)
        #expect(book.map(\.ref) == [bench])
        #expect(book.first?.best.weightKg == 105)
        #expect(book.first?.best.gain == .weight(kg: 5))

        try await workouts.delete(id: heavier)
        #expect(try await service.book(userId: testUser).first?.best.weightKg == 100)
        #expect(try await service.book(userId: UUID()).isEmpty)
    }
}
