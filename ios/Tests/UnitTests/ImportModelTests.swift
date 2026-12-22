import DataKit
import Foundation
import SwiftData
import Testing

@testable import ATROX

@MainActor
@Suite struct ImportModelTests {
    private let userId = UUID()
    private let items = [
        ExerciseListItem(id: "barbell-bench-press-medium-grip", nameEn: "Barbell Bench Press", nameTr: "Barbell Bench Press", equipment: "barbell"),
        ExerciseListItem(id: "dumbbell-shoulder-press", nameEn: "Dumbbell Shoulder Press", nameTr: "Dumbbell Omuz Press", equipment: "dumbbell"),
        ExerciseListItem(id: "leg-press", nameEn: "Leg Press", nameTr: "Leg Press", equipment: "machine", loadConvention: "per_side"),
    ]

    private func file(_ rows: [String]) throws -> URL {
        let header = "Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,Notes,Workout Notes,RPE"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).csv")
        try ([header] + rows).joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func make() throws -> (ImportModel, SwiftDataWorkoutRepository, UserDefaults) {
        let store = try DataStore.inMemory()
        let defaults = try #require(UserDefaults(suiteName: "import-\(UUID().uuidString)"))
        let importer = WorkoutImporter(modelContainer: store, records: SwiftDataPersonalRecordService(modelContainer: store))
        let model = ImportModel(
            userId: userId, importer: importer, items: items, unit: .pounds, languageCode: "en", defaults: defaults, onChanged: {}
        )
        return (model, SwiftDataWorkoutRepository(modelContainer: store), defaults)
    }

    private let rows = [
        "2025-01-15 10:30:00,Upper,1h,Bench Press (Barbell),1,100,5,0,0,,,", "2025-01-15 10:30:00,Upper,1h,MURPH,1,0,20,0,0,,,",
    ]

    @Test func whatIsNotClearHasToBeSettledFirst() async throws {
        let (model, workouts, _) = try make()
        await model.read(try file(rows))
        #expect(model.phase == .review && model.needsUnit)
        #expect(model.matched.map(\.name) == ["Bench Press (Barbell)"] && model.toCheck.map(\.name) == ["MURPH"])
        #expect(model.unsettled == 1 && !model.canAdd)
        model.choose(.leaveOut, for: "MURPH")
        #expect(model.canAdd)
        await model.add()
        guard case .done(let receipt) = model.phase else { Issue.record("not done: \(model.phase)"); return }
        #expect(receipt.workoutIds.count == 1)
        let stored = try #require(try await workouts.finishedWorkouts(userId: userId, before: nil, limit: 5).first)
        #expect(stored.exercises.count == 1)
        #expect(abs(stored.exercises[0].sets[0].input.weightKg - 45.359) < 0.001, "pounds, as answered")
    }

    /// Here a leg press counts one side; the file has both, which is how most people write it down.
    @Test(arguments: [(true, 50.0), (false, 100.0)])
    func aLegPressIsShownForALookAndHalved(both: Bool, kilograms: Double) async throws {
        let (model, workouts, _) = try make()
        model.unit = .kilograms
        await model.read(try file(["2025-01-15 10:30:00,Legs,1h,Leg Press (Machine),1,100,8,0,0,,,"]))
        let row = try #require(model.toCheck.first)
        #expect(model.countsOneSide(row) && row.isBothSides && model.canAdd)
        model.setBothSides(both, for: row.name)
        await model.add()
        let stored = try #require(try await workouts.finishedWorkouts(userId: userId, before: nil, limit: 1).first)
        #expect(stored.exercises[0].sets[0].input.weightKg == kilograms)
    }

    /// A file this app wrote: its leg press is one side already.
    @Test func theAppsOwnExportIsNotHalved() async throws {
        let (model, workouts, _) = try make()
        let start = Date(timeIntervalSinceNow: -86_400)
        let mine = try await workouts.start(WorkoutDraft(name: "Legs", startedAt: start, endedAt: start.addingTimeInterval(3000), exercises: [
            WorkoutExerciseDraft(ref: .catalog("leg-press"), sets: [SetInput(weightKg: 100, reps: 8, isCompleted: true)]),
        ]), userId: UUID())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).csv")
        try WorkoutCSV.text([mine], names: [.catalog("leg-press"): "Leg Press"]).write(to: url, atomically: true, encoding: .utf8)
        await model.read(url)
        #expect(model.history?.source == .atrox && !model.needsUnit && model.toCheck.isEmpty)
        await model.add()
        let stored = try #require(try await workouts.finishedWorkouts(userId: userId, before: nil, limit: 1).first)
        #expect(stored.exercises[0].sets[0].input.weightKg == 100)
    }

    /// The count is what will be added, and an import without anything new leaves the last one's way back alone.
    @Test func aWorkoutWithNothingLeftIsNotCounted() async throws {
        let (model, _, _) = try make()
        await model.read(try file([rows[0]]))
        await model.add()
        let first = try #require(model.lastReceipt)
        model.startOver()
        await model.read(try file([rows[0], "2025-02-15 10:30:00,Upper,1h,MURPH,1,0,20,0,0,,,"]))
        model.choose(.leaveOut, for: "MURPH")
        #expect(model.alreadyHere == 1 && model.newWorkouts == 0 && !model.canAdd)
        #expect(model.lastReceipt == first)
    }

    @Test func theLastImportCanBeTakenBackLater() async throws {
        let (model, workouts, defaults) = try make()
        await model.read(try file([rows[0]]))
        await model.add()
        #expect(defaults.data(forKey: "import.last.\(userId.uuidString)") != nil)
        await model.undoLast()
        #expect(model.phase == .pick && model.lastReceipt == nil)
        #expect(try await workouts.finishedDates(userId: userId).isEmpty)
    }

    @Test func anotherFileSaysSo() async throws {
        let (model, _, _) = try make()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).csv")
        try "name,email\na,b".write(to: url, atomically: true, encoding: .utf8)
        await model.read(url)
        #expect(model.phase == .failed(.unknownFormat))
        model.startOver()
        #expect(model.phase == .pick)
    }
}
