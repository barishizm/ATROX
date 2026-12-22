@testable import DataKit
import Foundation
import SwiftData
import Testing

/// Taking back a removal in the running workout: the row returns as it was, where it was.
@Suite("Workout undo")
struct WorkoutUndoTests {
    private let bench = ExerciseRef.catalog("bench"), squat = ExerciseRef.catalog("squat"), row = ExerciseRef.catalog("row")

    @MainActor
    private func makeSession(_ clock: TestClock) async throws -> (WorkoutSession, SwiftDataPersonalRecordService) {
        let container = try DataStore.inMemory()
        let records = SwiftDataPersonalRecordService(modelContainer: container, clock: clock.closure)
        let session = WorkoutSession(
            userId: testUser, workouts: SwiftDataWorkoutRepository(modelContainer: container, clock: clock.closure),
            records: records, clock: clock.closure
        )
        try await session.startEmpty()
        return (session, records)
    }

    @MainActor
    @Test func aSetReturnsToItsPlaceWithItsValuesAndItsRecord() async throws {
        let clock = TestClock()
        let (session, records) = try await makeSession(clock)
        let id = try await session.addExercise(bench)
        let sets = try #require(session.exercise(id)).sets.map(\.id)
        for (set, kg) in zip(sets, [100.0, 90, 80]) {
            clock.advance(by: 1)
            try await session.setWeight(set, kg: kg)
            try await session.setReps(set, reps: 5)
            _ = try await session.completeSet(set)
        }
        let before = try #require(session.workout)
        clock.advance(by: 1)
        try await session.removeSet(sets[0])
        #expect(try await records.current(userId: testUser, ref: bench).first { $0.metric == .weight }?.value == 90)
        clock.advance(by: 1)
        try await session.restoreSet(sets[0])
        #expect(session.workout?.exercises[0].sets.map(\.id) == sets)
        #expect(session.workout?.exercises[0].sets.map(\.input) == before.exercises[0].sets.map(\.input))
        #expect(session.workout?.positionsAreContiguous == true)
        #expect(try await records.current(userId: testUser, ref: bench).first { $0.metric == .weight }?.value == 100)
    }

    @MainActor
    @Test func anExerciseReturnsWithTheSetsItHadWhenItWasRemoved() async throws {
        let clock = TestClock()
        let (session, _) = try await makeSession(clock)
        let first = try await session.addExercise(bench)
        let second = try await session.addExercise(squat)
        _ = try await session.addExercise(row)
        let gone = try #require(session.exercise(second)?.sets.first?.id)
        clock.advance(by: 1)
        try await session.removeSet(gone)
        let kept = try #require(session.exercise(second)).sets.map(\.id)
        clock.advance(by: 1)
        try await session.removeExercise(second)
        #expect(session.workout?.exercises.map(\.ref) == [bench, row])
        clock.advance(by: 1)
        try await session.restoreExercise(second)
        #expect(session.workout?.exercises.map(\.ref) == [bench, squat, row])
        #expect(session.exercise(second)?.sets.map(\.id) == kept, "a set removed earlier stays removed")
        #expect(session.workout?.positionsAreContiguous == true)
        #expect(session.exercise(first)?.position == 0)
    }

    @MainActor
    @Test func undoingAReplacementBringsTheOldExerciseBackAlone() async throws {
        let clock = TestClock()
        let (session, _) = try await makeSession(clock)
        let old = try await session.addExercise(bench)
        _ = try await session.addExercise(row)
        let done = try #require(session.exercise(old)?.sets.first?.id)
        try await session.setReps(done, reps: 5)
        _ = try await session.completeSet(done)
        clock.advance(by: 1)
        let new = try await session.replaceExercise(old, with: squat)
        clock.advance(by: 1)
        try await session.restoreExercise(old, replacement: new)
        #expect(session.workout?.exercises.map(\.ref) == [bench, row])
        #expect(session.set(done)?.input.isCompleted == true)
    }
}
