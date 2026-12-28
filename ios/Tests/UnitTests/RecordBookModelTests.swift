import DataKit
import Foundation
import SwiftData
import Testing

@testable import ATROX

@MainActor
@Suite struct RecordBookModelTests {
    private let user = UUID()
    private let bench = ExerciseRef.catalog("bench"), pullUp = ExerciseRef.catalog("pullup"), squat = ExerciseRef.catalog("squat")

    private func log(_ repo: SwiftDataWorkoutRepository, _ ref: ExerciseRef, daysAgo: Double, _ kg: Double, _ reps: Int) async throws {
        let start = Date(timeIntervalSinceNow: -daysAgo * 86_400)
        _ = try await repo.start(WorkoutDraft(
            startedAt: start, endedAt: start.addingTimeInterval(3600),
            exercises: [WorkoutExerciseDraft(ref: ref, sets: [SetInput(weightKg: kg, reps: reps, isCompleted: true)])]
        ), userId: user)
    }

    private func makeModel(_ container: ModelContainer, unit: ATROX.WeightUnit = .kilograms) -> RecordBookModel {
        let repo = SwiftDataWorkoutRepository(modelContainer: container)
        let records = SwiftDataPersonalRecordService(modelContainer: container)
        return RecordBookModel(context: HistoryContext(
            userId: user, workouts: repo, editor: WorkoutHistoryEditor(userId: user, workouts: repo, records: records),
            routines: SwiftDataRoutineRepository(modelContainer: container), records: records, unit: unit,
            locale: Locale(identifier: "en_US"), languageCode: "en",
            loadNames: { ["bench": "Bench Press", "pullup": "Pull-Up", "squat": "Squat"] }
        ))
    }

    @Test func aBrokenRecordIsNewAFirstEntryAndAnOldOneAreNot() async throws {
        let container = try DataStore.inMemory()
        let repo = SwiftDataWorkoutRepository(modelContainer: container)
        try await log(repo, bench, daysAgo: 20, 60, 8)
        try await log(repo, bench, daysAgo: 2, 61.25, 8)
        try await log(repo, pullUp, daysAgo: 1, 0, 12)
        try await log(repo, squat, daysAgo: 90, 100, 5)
        try await log(repo, squat, daysAgo: 60, 105, 5)
        let model = makeModel(container)
        await model.load()

        #expect(model.new.map(\.name) == ["Bench Press"])
        #expect(model.new.first?.value == "61.25 kg" && model.new.first?.detail == "× 8" && model.new.first?.gain == "+1.25 kg")
        // Latest first.
        #expect(model.others.map(\.name) == ["Pull-Up", "Squat"])
        #expect(model.others.first?.value == "12 reps" && model.others.first?.gain == nil && model.others.first?.kind == .reps)
        #expect(model.others.last?.gain == "+5 kg")

        // There is no estimate for the body's own weight.
        model.kind = .e1rm
        #expect(Set(model.rows.map(\.name)) == ["Bench Press", "Squat"])
    }

    @Test func anExerciseWithoutANameIsLeftOut() async throws {
        let container = try DataStore.inMemory()
        try await log(SwiftDataWorkoutRepository(modelContainer: container), .catalog("gone"), daysAgo: 1, 50, 5)
        let model = makeModel(container)
        await model.load()
        #expect(model.rows.isEmpty)
    }

    @Test func nobodyHasRecordsBeforeTheFirstSet() async throws {
        let model = makeModel(try DataStore.inMemory())
        await model.load()
        #expect(model.isEmpty && !model.isLoading && !model.failed)
    }
}
