@testable import DataKit
import Foundation
import SwiftData
import Testing

/// What the server would refuse, and what happens to a row it did refuse.
@Suite("Refused rows")
struct RefusedRowTests {
    private let clock = TestClock()

    // MARK: Text limits

    @Test func textIsCutAsPostgresCountsIt() {
        let family = "👨‍👩‍👧‍👦"
        #expect(family.unicodeScalars.count == 7)
        #expect("abc".clipped(to: 3) == "abc")
        #expect("abcd".clipped(to: 3) == "abc")
        #expect((family + family).clipped(to: 13) == family, "never through the middle of a character")
        #expect(family.clipped(to: 6).isEmpty)
        #expect("a\0b".clipped(to: 10) == "ab", "Postgres stores no NUL")
    }

    @Test func rowsKeepToTheLimitsOfTheServer() throws {
        let long = String(repeating: "x", count: 5000)
        let workout = Workout(userId: testUser, name: long, startedAt: clock.now, notes: long, now: clock.now).makeDTO()
        #expect(workout.name?.count == TextLimit.name && workout.notes?.count == TextLimit.workoutNotes)
        let routine = Routine(userId: testUser, name: long, now: clock.now).makeDTO()
        #expect(routine.name.count == TextLimit.name)
        let log = DiaryLog(userId: testUser, input: DiaryLogInput(kind: .note, at: clock.now), now: clock.now)
        log.label = long
        log.text = long
        #expect(log.makeDTO().label.count == TextLimit.diaryLabel && log.makeDTO().text.count == TextLimit.diaryText)
    }

    @Test func aProductWithAnEndlessNameIsLoggedUnderItsStart() async throws {
        let food = SwiftDataNutritionRepository(modelContainer: try DataStore.inMemory())
        let entry = try await food.add(FoodEntryInput(
            eatenAt: clock.now, meal: .snack, name: String(repeating: "é", count: 300), calories: 100, source: .manual
        ), userId: testUser)
        #expect(entry.input.name.count == TextLimit.food)
        await #expect(throws: DataError.self) {
            try await food.add(FoodEntryInput(eatenAt: clock.now, meal: .snack, name: "  ", calories: 100, source: .manual), userId: testUser)
        }
    }

    // MARK: Refused rows

    @Test func theRowsOfARefusedWorkoutWaitForIt() async throws {
        let server = InMemoryRemoteStore(userId: testUser, clock: clock.closure)
        let device = try SyncDevice(server: server, clock: clock)
        let workout = try await device.workouts.start(
            WorkoutDraft(startedAt: clock.now.addingTimeInterval(-60), endedAt: clock.now, exercises: [
                WorkoutExerciseDraft(ref: .catalog("bench"), sets: [SetInput(weightKg: 60, reps: 5, isCompleted: true)]),
            ]), userId: testUser
        )
        await server.reject(id: workout.id)
        let refused = try await device.engine.push()
        #expect(refused.failed == 1, "only the workout itself was refused")
        #expect(await server.rowCount(.sets) == 0)

        await server.accept(id: workout.id)
        try device.edit(Workout.self, id: workout.id) { _ in }
        let report = try await device.engine.push()
        #expect(report.failed == 0)
        #expect(await server.rowCount(.workouts) == 1)
        #expect(await server.rowCount(.sets) == 1)
    }

    @Test func aRowChangedDuringARefusalIsSentAgain() async throws {
        let container = try DataStore.inMemory()
        let context = ModelContext(container)
        let row = measurement(80, on: clock.now, now: clock.now)
        context.insert(row)
        try context.save()
        let sent = OutgoingRow(id: row.id, localUpdatedAt: row.updatedAt, json: [:])
        clock.advance(by: 5)
        row.weightKg = 81
        row.markPending(at: clock.now)
        try context.save()
        let store = SyncLocalStore(modelContainer: container)
        #expect(try await store.markFailed(.bodyMeasurements, row: sent) == false)
        let id = row.id
        let kept = try #require(try ModelContext(container).fetch(BodyMeasurement.syncDescriptor(.id(id))).first)
        #expect(kept.syncState == .pending)
    }

    // MARK: Days

    @Test func daysTravelInTheCalendarOfTheServer() throws {
        let day = try #require(SyncTime.parseDay("1995-03-02"))
        #expect(SyncTime.day(day) == "1995-03-02")
        #expect(SyncTime.dayCalendar.identifier == .gregorian)
        let year = Calendar(identifier: .buddhist).component(.year, from: day)
        #expect(year == 2538, "what a phone set to Thailand shows, and must not send")
    }

    // MARK: Profile

    @Test func theProfileTheServerKnowsWinsOverASecondOne() async throws {
        let container = try DataStore.inMemory()
        let context = ModelContext(container)
        let known = UserProfile(userId: testUser, input: DataFixtures.profileInput(now: clock.now), now: clock.now)
        known.syncState = .synced
        clock.advance(by: 60)
        let second = UserProfile(userId: testUser, input: DataFixtures.profileInput(now: clock.now), now: clock.now)
        context.insert(known)
        context.insert(second)
        try context.save()
        let id = known.id
        let found = try await SwiftDataProfileRepository(modelContainer: container).profile(userId: testUser)
        #expect(found?.id == id)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<UserProfile>()) == 1)
    }
}
