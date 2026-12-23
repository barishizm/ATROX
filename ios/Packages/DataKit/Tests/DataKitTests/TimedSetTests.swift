@testable import DataKit
import Foundation
import SwiftData
import Testing

/// Sets that are held instead of repeated (plank): how they are stored, planned and kept out of the numbers.
@MainActor
@Suite("Timed sets")
struct TimedSetTests {
    private let clock = TestClock()
    private let plank = ExerciseRef.catalog("plank")

    private func makeSession(_ container: ModelContainer) -> WorkoutSession {
        let session = WorkoutSession(
            userId: testUser, workouts: SwiftDataWorkoutRepository(modelContainer: container, clock: clock.closure),
            records: SwiftDataPersonalRecordService(modelContainer: container, clock: clock.closure), clock: clock.closure
        )
        session.progression = ProgressionContext(isTimed: { $0 == .catalog("plank") })
        return session
    }

    @Test func aTimeStandsAloneAndWithinAnHour() throws {
        #expect(try SetInput(durationSeconds: 45).validated().isTimed)
        #expect(throws: DataError.self) { try SetInput(durationSeconds: 0).validated() }
        #expect(throws: DataError.self) { try SetInput(durationSeconds: 3601).validated() }
        #expect(throws: DataError.self) { try SetInput(reps: 5, durationSeconds: 45).validated() }
        #expect(!SetInput(isCompleted: true, durationSeconds: 45).countsForScore)
        #expect(SetInput(durationSeconds: 45).hasWork && SetInput(reps: 1).hasWork && !SetInput().hasWork)
    }

    @Test func aHoldIsPlannedAsLongAsLastTime() {
        let last = [SetInput(isCompleted: true, durationSeconds: 60), SetInput(isCompleted: true, durationSeconds: 40)]
        #expect(WorkoutPrefill.holds(target: nil, last: last).map(\.durationSeconds) == [60, 40])
        #expect(WorkoutPrefill.holds(target: RoutineExerciseInput(targetSets: 3), last: last).map(\.durationSeconds) == [60, 40, 40])
        // Seconds typed as repetitions before times existed are not trusted.
        let typed = WorkoutPrefill.holds(target: nil, last: [SetInput(reps: 60, isCompleted: true)])
        #expect(typed.map(\.durationSeconds) == [30, 30, 30] && typed.allSatisfy { $0.reps == 0 && !$0.isCompleted })
        #expect(WorkoutPrefill.nextSet(after: last) == SetInput(durationSeconds: 40))
    }

    @Test func holdsAreLoggedAndRepeatedWithoutTouchingTheNumbers() async throws {
        let container = try DataStore.inMemory()
        let session = makeSession(container)
        try await session.startEmpty()
        let row = try await session.addExercise(plank)
        let ids = try #require(session.exercise(row)?.sets.map(\.id))
        try #require(ids.count == 3)
        try await session.setDuration(ids[0], seconds: 75)
        #expect(try await session.completeSet(ids[0]).isEmpty, "no record")
        // Done for the first time: the sets after it take its time over.
        #expect(session.exercise(row)?.sets.map(\.input.durationSeconds) == [75, 75, 75])
        guard case .finished(let workout) = try await session.finish() else { Issue.record("discarded"); return }
        #expect(workout.exercises.first?.sets.map(\.input.durationSeconds) == [75])
        #expect(workout.scoringSets.isEmpty)
        let summary = WorkoutSummary(workout: workout)
        #expect(summary.setCount == 1 && summary.repetitions == 0 && summary.totalVolumeKg == 0)

        clock.advance(by: 86_400)
        let again = makeSession(container)
        try await again.startRepeating(workout)
        #expect(again.workout?.exercises.first?.sets.map(\.input) == [SetInput(durationSeconds: 75)])
    }

    /// The column comes with schema_41. Until it is there nothing about it is sent.
    @Test func theTimeIsSentOnlyToAServerThatHasTheColumn() throws {
        let entry = SetEntry(userId: testUser, workoutExerciseId: UUID(), position: 0, input: SetInput(durationSeconds: 45), now: clock.now)
        #expect(entry.makeDTO().durationSeconds == 45 && entry.makeDTO().reps == 0)
        #expect(SetDTO.missingColumns.contains("duration_seconds") == !ServerSchema.hasSetDuration)
        var row = entry.makeDTO()
        row.durationSeconds = nil
        if !ServerSchema.hasSetDuration {
            entry.apply(row)
            #expect(entry.durationSeconds == 45, "a row without the column does not empty it")
        }
    }

    @Test func otherLogsKeepTheirTimesOnceTheServerTakesThem() {
        func read(_ reps: Double?, _ seconds: Double?, _ takesTimes: Bool) -> SetInput? {
            ImportParser.set(weight: nil, unit: .kilograms, reps: reps, seconds: seconds, rpe: nil, type: .working, takesTimes: takesTimes)
        }
        #expect(read(nil, 45, true)?.durationSeconds == 45)
        #expect(read(0, 45, false) == nil)
        #expect(read(8, 45, true)?.durationSeconds == nil && read(8, 45, true)?.reps == 8)
        #expect(read(nil, 0, true) == nil)
    }
}
