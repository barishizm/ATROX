import DataKit
import Foundation
import Testing

@testable import ATROX

private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.withLock { current } }
    func advance(_ seconds: TimeInterval) { lock.withLock { current = current.addingTimeInterval(seconds) } }
}

@MainActor
@Suite struct FinishPromptTests {
    private let bench = ExerciseRef.catalog("bench")

    private func makeModel(clock: Clock) async throws -> ActiveWorkoutModel {
        let repo = SwiftDataWorkoutRepository(modelContainer: try DataStore.inMemory())
        let session = WorkoutSession(userId: UUID(), workouts: repo, clock: { clock.now })
        try await session.startEmpty()
        _ = try await session.addExercise(bench)
        let model = ActiveWorkoutModel(session: session, unit: .kilograms, itemsProvider: { [] })
        await model.load()
        return model
    }

    /// Completes every set the exercise starts with.
    private func completeFirstSet(_ model: ActiveWorkoutModel) async throws {
        for setId in try #require(model.session.workout?.exercises.first?.sets.map(\.id)) {
            try await model.session.setReps(setId, reps: 5)
            try await model.session.setWeight(setId, kg: 60)
            try await model.session.completeSet(setId)
        }
    }

    @Test func emptyWorkoutOnlyOffersDiscard() async throws {
        let clock = Clock()
        let model = try await makeModel(clock: clock)
        clock.advance(3600)
        #expect(model.finishPrompt() == .empty)
    }

    @Test func shortWorkoutAsksBeforeSaving() async throws {
        let clock = Clock()
        let model = try await makeModel(clock: clock)
        try await completeFirstSet(model)
        clock.advance(60)
        #expect(model.finishPrompt() == .short(open: 0))
    }

    @Test func openSetsAreOfferedForDeletion() async throws {
        let clock = Clock()
        let model = try await makeModel(clock: clock)
        try await completeFirstSet(model)
        let exerciseId = try #require(model.session.workout?.exercises.first?.id)
        try await model.session.addSet(to: exerciseId)
        clock.advance(1800)
        #expect(model.finishPrompt() == .openSets(1))
    }

    @Test func completedLongWorkoutJustConfirms() async throws {
        let clock = Clock()
        let model = try await makeModel(clock: clock)
        try await completeFirstSet(model)
        clock.advance(1800)
        #expect(model.finishPrompt() == .confirm)
    }

    /// A jump far above everything before it counts only once the person said "yes", and only for the values they saw.
    @Test func aConfirmedJumpIsARecordOnlyWithTheValuesItWasConfirmedWith() async throws {
        let clock = Clock()
        let container = try DataStore.inMemory()
        let repo = SwiftDataWorkoutRepository(modelContainer: container)
        let records = SwiftDataPersonalRecordService(modelContainer: container)
        let user = UUID()
        try await repo.start(WorkoutDraft(startedAt: clock.now.addingTimeInterval(-90_000), endedAt: clock.now.addingTimeInterval(-86_400), exercises: [
            WorkoutExerciseDraft(ref: bench, sets: [SetInput(weightKg: 60, reps: 5, isCompleted: true)]),
        ]), userId: user)
        try await records.exerciseChanged(ref: bench, userId: user)
        let session = WorkoutSession(userId: user, workouts: repo, records: records, clock: { clock.now })
        try await session.startEmpty()
        _ = try await session.addExercise(bench)
        let model = ActiveWorkoutModel(session: session, unit: .kilograms, itemsProvider: { [] })
        await model.load()
        let setId = try #require(session.workout?.exercises.first?.sets.first?.id)
        try await session.setReps(setId, reps: 5)
        try await session.setWeight(setId, kg: 100)
        try await session.completeSet(setId)
        let workout = try #require(session.workout)
        func strength() async -> PersonalRecordHit? { await model.summaryRecords(for: workout).first { $0.kind == .e1rm } }
        #expect(await strength()?.needsConfirmation == true)
        let input = try #require(workout.exercises.first?.sets.first?.input)
        model.confirmedSets[setId] = input
        #expect(await strength()?.needsConfirmation == false)
        var other = input
        other.weightKg = 140
        model.confirmedSets[setId] = other
        #expect(await strength()?.needsConfirmation == true)
    }
}

@MainActor
@Suite struct WorkoutSummaryModelTests {
    private let user = UUID()
    private let bench = ExerciseRef.catalog("bench")

    private func finishedWorkout(repo: SwiftDataWorkoutRepository, start: Date, kg: Double, reps: Int = 10) async throws -> WorkoutSnapshot {
        let started = try await repo.start(
            WorkoutDraft(startedAt: start, exercises: [
                WorkoutExerciseDraft(ref: bench, sets: [SetInput(weightKg: kg, reps: reps, isCompleted: true)]),
            ]),
            userId: user
        )
        return try await repo.finish(id: started.id, at: start.addingTimeInterval(1800))
    }

    private func makeModel(
        unit: ATROX.WeightUnit = .kilograms, previousKg: Double? = nil, records: [PersonalRecordHit]? = nil
    ) async throws -> (WorkoutSummaryModel, SwiftDataWorkoutRepository) {
        let repo = SwiftDataWorkoutRepository(modelContainer: try DataStore.inMemory())
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        var previous: WorkoutSnapshot?
        if let previousKg { previous = try await finishedWorkout(repo: repo, start: day, kg: previousKg) }
        let workout = try await finishedWorkout(repo: repo, start: day.addingTimeInterval(86_400), kg: 100)
        let summary = WorkoutSummary(
            workout: workout, previous: previous, muscles: [bench: ExerciseMuscles(primary: ["chest"], secondary: ["triceps"])],
            records: records ?? [PersonalRecordHit(ref: bench, kind: .weight, value: 100, setId: UUID())]
        )
        let model = WorkoutSummaryModel(
            workout: workout, summary: summary, unit: unit, names: [bench: "Bench Press"], repository: repo,
            decimalSeparator: ","
        )
        return (model, repo)
    }

    @Test func showsVolumeDurationAndRecords() async throws {
        let (model, _) = try await makeModel()
        #expect(model.volumeText == "1.000")
        #expect(model.durationText == "30:00")
        #expect(model.recordRows.map(\.exercise) == ["Bench Press"])
        #expect(model.recordRows.first?.valueText == "100 kg")
    }

    /// The weight and the estimated 1RM of one set: two rows, not the first one twice.
    @Test func oneSetCanBreakTwoRecords() async throws {
        let set = UUID()
        let (model, _) = try await makeModel(records: [
            PersonalRecordHit(ref: bench, kind: .weight, value: 100, setId: set), PersonalRecordHit(ref: bench, kind: .e1rm, value: 120, setId: set),
        ])
        #expect(Set(model.recordRows.map(\.id)).count == 2)
        #expect(Set(model.recordRows.map(\.valueText)) == ["100 kg", "120 kg"])
    }

    @Test func volumeFollowsTheDisplayUnit() async throws {
        let (model, _) = try await makeModel(unit: .pounds)
        #expect(model.volumeText == "2.205")
        #expect(model.recordRows.first?.valueText.hasSuffix("lb") == true)
    }

    @Test func theTotalAndItsCardAreWholeNumbers() async throws {
        let (model, _) = try await makeModel()
        #expect(model.totalText(model.total) == "1.000 kg")
        model.name = "  "
        let card = model.shareContent(locale: Locale(identifier: "en"))
        #expect(card.headline == "1.000 kg")
        #expect(card.title == "Workout complete")
        #expect(card.stats.last?.label == "share.stat.records")
        #expect(card.styles == ShareCardStyle.allCases)
    }

    @Test func theLiftedTotalIsComparedOnlyWhenItIsClose() {
        #expect(LiftedWeight(kilograms: 3_866)?.thing == .piano)
        #expect(LiftedWeight(kilograms: 3_866)?.count == 8)
        #expect(LiftedWeight(kilograms: 12_100)?.thing == .bus)
        #expect(LiftedWeight(kilograms: 60) == nil)
        #expect(LiftedWeight(kilograms: 0) == nil)
        for kilograms in stride(from: 100.0, through: 120_000, by: 130) {
            guard let same = LiftedWeight(kilograms: kilograms) else { continue }
            #expect(abs(Double(same.count) * same.thing.kilograms - kilograms) <= kilograms * 0.1 + 0.001)
            #expect((1...9).contains(same.count))
        }
    }

    @Test func aWorkoutWithoutWeightIsComparedInRepetitions() async throws {
        let repo = SwiftDataWorkoutRepository(modelContainer: try DataStore.inMemory())
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let before = try await finishedWorkout(repo: repo, start: day, kg: 0, reps: 9)
        let workout = try await finishedWorkout(repo: repo, start: day.addingTimeInterval(86_400), kg: 0, reps: 12)
        for (language, text) in [("en", "+3 reps"), ("tr", "+3 tekrar")] {
            let model = WorkoutSummaryModel(
                workout: workout, summary: WorkoutSummary(workout: workout, previous: before), unit: .kilograms, names: [:], repository: repo,
                decimalSeparator: ",", language: language
            )
            #expect(model.summary.repetitions == 12)
            #expect(model.volumeChange == .init(text: text, direction: .up))
        }
    }

    @Test func volumeChangeIsShownAgainstThePreviousWorkout() async throws {
        let (first, _) = try await makeModel()
        #expect(first.volumeChange == nil)
        let (second, _) = try await makeModel(previousKg: 80)
        let change = try #require(second.volumeChange)
        #expect(change.direction == .up)
        #expect(change.text == "+200 kg (+25%)")
    }

    @Test func muscleIntensitiesAreNormalisedToOne() async throws {
        let (model, _) = try await makeModel()
        let values = model.muscleIntensities.values.sorted()
        #expect(values == [0.5, 1])
    }

    @Test func saveStoresNameNoteAndFeeling() async throws {
        let (model, repo) = try await makeModel()
        model.name = "  Push day "
        model.notes = "Felt strong"
        model.rating = 4
        #expect(await model.save())
        let stored = try #require(try await repo.workout(id: model.workout.id))
        #expect(stored.name == "Push day")
        #expect(stored.notes == "Felt strong")
        #expect(stored.rating == 4)
        model.name = "   "
        model.rating = nil
        #expect(await model.save())
        let cleared = try #require(try await repo.workout(id: model.workout.id))
        #expect(cleared.name == nil && cleared.rating == nil)
    }
}

@Suite struct FakeHealthWorkoutTests {
    @Test func fakeHealthWritesOncePerWorkoutAndDeletes() async {
        let health = FakeHealthService()
        let id = UUID()
        let first = await health.saveWorkout(id: id, start: .now, end: .now.addingTimeInterval(60))
        let second = await health.saveWorkout(id: id, start: .now, end: .now.addingTimeInterval(60))
        #expect(first != nil && first == second)
        #expect(await health.workouts.count == 1)
        #expect(await health.deleteWorkout(uuid: first!))
        #expect(await health.workouts.isEmpty)
    }

    @Test func unavailableHealthWritesNothing() async {
        let health = UnavailableHealthService()
        #expect(await health.saveWorkout(id: UUID(), start: .now, end: .now) == nil)
    }

    @Test func fakeHealthWithoutPermissionWritesNothing() async {
        let health = FakeHealthService(authorizationGranted: false)
        #expect(await health.saveWorkout(id: UUID(), start: .now, end: .now) == nil)
    }
}

/// "Next" on the summary: the weekly plan first, then the order of the program.
@Suite struct AfterWorkoutTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    /// Wednesday, 23 December 2026.
    private let today = Date(timeIntervalSince1970: 1_798_027_200)

    private func program() async throws -> RoutineSnapshot {
        let store = SwiftDataRoutineRepository(modelContainer: try DataStore.inMemory())
        let user = UUID()
        let routine = try await store.create(name: "Split", notes: nil, userId: user)
        for name in ["Push", "Pull", "Rest"] {
            let day = try await store.addDay(routineId: routine.id, name: name)
            let target = RoutineExerciseInput(targetSets: 3, targetRepsMin: 5, targetRepsMax: 8, targetRir: 2, supersetGroup: nil, restSeconds: 120)
            if name != "Rest" { try await store.addExercise(dayId: day.id, ref: .catalog("bench"), input: target) }
        }
        return try #require(try await store.all(userId: user).first)
    }

    private func day(_ name: String, of routine: RoutineSnapshot) throws -> UUID {
        try #require(routine.days.first { $0.name == name }).id
    }

    @Test func theWeeklyPlanSaysWhen() async throws {
        let routine = try await program()
        let (push, pull) = (try day("Push", of: routine), try day("Pull", of: routine))
        // Wednesday was Push; Pull is on Friday. Without Friday the week wraps round to Push.
        let next = AfterWorkout.next(routines: [routine], week: [4: push, 6: pull], done: push, today: today, calendar: calendar)
        #expect(next?.name == "Pull" && next?.exerciseCount == 1)
        #expect(next?.date.map { calendar.component(.weekday, from: $0) } == 6)
        let wrapped = AfterWorkout.next(routines: [routine], week: [4: push], done: push, today: today, calendar: calendar)
        #expect(wrapped?.name == "Push" && wrapped?.date == calendar.date(byAdding: .day, value: 7, to: today))
    }

    /// Wednesday's workout that ends after midnight: Thursday's is still ahead. Finished on Saturday, Friday's is over.
    @Test func afterMidnightTheNewDaysWorkoutIsNext() async throws {
        let routine = try await program()
        let (push, pull) = (try day("Push", of: routine), try day("Pull", of: routine))
        let after = try #require(calendar.date(byAdding: .day, value: 1, to: today))
        let next = AfterWorkout.next(routines: [routine], week: [4: push, 5: pull], done: push, today: today, now: after, calendar: calendar)
        #expect(next?.name == "Pull" && next?.date == after)
        let late = try #require(calendar.date(byAdding: .day, value: 3, to: today))
        let over = AfterWorkout.next(routines: [routine], week: [4: push, 6: pull], done: push, today: today, now: late, calendar: calendar)
        #expect(over?.name == "Push")
    }

    @Test func aDayWithoutExercisesIsNotAWorkout() async throws {
        let routine = try await program()
        let (push, rest) = (try day("Push", of: routine), try day("Rest", of: routine))
        let next = AfterWorkout.next(routines: [routine], week: [5: rest, 2: push], done: push, today: today, calendar: calendar)
        #expect(next?.name == "Push")
    }

    @Test func withoutAPlanTheProgramGoesOnAndWithoutAProgramNothingIsShown() async throws {
        let routine = try await program()
        let next = AfterWorkout.next(routines: [routine], week: [:], done: try day("Push", of: routine), today: today, calendar: calendar)
        #expect(next?.name == "Pull" && next?.date == nil)
        #expect(AfterWorkout.next(routines: [], week: [:], done: nil, today: today, calendar: calendar) == nil)
        #expect(AfterWorkout().isEmpty)
    }

    @Test func proteinLeftIsNeverNegative() {
        let protein = AfterWorkout.Protein(eaten: 140, target: 120)
        #expect(protein.left == 0 && protein.progress == 1)
        #expect(AfterWorkout.Protein(eaten: 90, target: 120).left == 30)
    }
}
