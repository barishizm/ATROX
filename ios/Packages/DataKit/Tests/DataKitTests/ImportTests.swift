@testable import DataKit
import Foundation
import Testing

/// Reading the exports of other apps (docs/RESEARCH.md, "Export formats").
@Suite("Import: parsing")
struct ImportParserTests {
    private let utc = TimeZone(identifier: "UTC")!
    private func parse(_ text: String) throws -> ImportedHistory { try ImportParser.parse(Data(text.utf8), timeZone: utc) }

    private func hevyHeader(weight: String = "weight_kg", distance: String = "distance_km") -> String {
        ["title", "start_time", "end_time", "description", "exercise_title", "superset_id", "exercise_notes", "set_index", "set_type",
         weight, "reps", distance, "duration_seconds", "rpe"].map { "\"\($0)\"" }.joined(separator: ",") + "\n"
    }

    @Test func hevyRowsBecomeWorkoutsWithTypesAndSupersets() throws {
        let history = try parse(hevyHeader() + #"""
        "Push, heavy","22 Dec 2025, 08:00","22 Dec 2025, 09:10","felt ""good""","Bench Press (Barbell)",,"",0,"warmup",40,10,,0,
        "Push, heavy","22 Dec 2025, 08:00","22 Dec 2025, 09:10","felt ""good""","Bench Press (Barbell)",,"",1,"normal",80,8,,0,8
        "Push, heavy","22 Dec 2025, 08:00","22 Dec 2025, 09:10","felt ""good""","Bench Press (Barbell)",,"",2,"failure",80,6,,0,9.5
        "Push, heavy","22 Dec 2025, 08:00","22 Dec 2025, 09:10","felt ""good""","Lateral Raise (Dumbbell)",0,"",0,"normal",10,12,,0,
        "Push, heavy","22 Dec 2025, 08:00","22 Dec 2025, 09:10","felt ""good""","Face Pull",0,"slow",0,"dropset",20,15,,0,
        "Pull","24 Dec 2025, 08:00","24 Dec 2025, 08:50","","Plank",,"",0,"normal",,,,60,
        "Pull","24 Dec 2025, 08:00","24 Dec 2025, 08:50","","Pull Up",,"",0,"normal",,9,,0,
        """#)
        #expect(history.source == .hevy && !history.needsUnit)
        #expect(history.workouts.map(\.name) == ["Push, heavy", "Pull"])
        #expect(history.skippedRows == 0)
        let push = history.workouts[0]
        #expect(push.notes == #"felt "good""#)
        #expect(push.end.timeIntervalSince(push.start) == 70 * 60)
        #expect(push.exercises.map(\.name) == ["Bench Press (Barbell)", "Lateral Raise (Dumbbell)", "Face Pull"])
        #expect(push.exercises.map(\.supersetGroup) == [nil, 1, 1])
        #expect(push.exercises[0].sets.map(\.setType) == [.warmup, .working, .failure])
        #expect(push.exercises[0].sets[1].rir == 2 && push.exercises[0].sets[2].rir == nil && push.exercises[0].sets[2].rpe == 9.5)
        #expect(push.exercises[2].notes == "slow" && push.exercises[2].sets[0].setType == .drop)
        #expect(history.workouts[1].exercises.map(\.name) == ["Plank", "Pull Up"])
        #expect(history.workouts[1].exercises[0].sets.map(\.durationSeconds) == [60], "the plank is a time")
        let sets = push.exercises.flatMap(\.sets)
        #expect(sets.allSatisfy { $0.isCompleted })
    }

    @Test func hevyPoundsAreConverted() throws {
        let history = try parse(hevyHeader(weight: "weight_lbs", distance: "distance_miles")
            + #"Legs,"15 Jul 2026, 09:52","15 Jul 2026, 10:40",,Squat (Barbell),,,0,normal,225,5,,,"#)
        #expect(history.workouts[0].exercises[0].sets[0].weightKg == 102.058)
    }

    @Test(arguments: ["22 Ara 2025, 08:00", "22 Dez. 2025, 08:00", "22 dic 2025, 08:00", "2025-12-22 08:00:00"])
    func hevyDatesInTheLanguageOfThePhone(date: String) throws {
        let history = try parse(hevyHeader() + "\"A\",\"\(date)\",\"\(date)\",\"\",\"Squat (Barbell)\",,\"\",0,\"normal\",100,5,,0,")
        #expect(history.workouts[0].start == Date(timeIntervalSince1970: 1_766_390_400))
    }

    @Test func strongWithCommasNeedsAUnit() throws {
        let history = try parse("""
        Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,Notes,Workout Notes,RPE
        2023-01-15 10:30:00,Upper,1h 5m,Bench Press (Barbell),W,95.0,10,0,0,,,
        2023-01-15 10:30:00,Upper,1h 5m,Bench Press (Barbell),1,185.0,5,0,0,,,8
        2023-01-15 10:30:00,Upper,1h 5m,Bench Press (Barbell),Rest Timer,0,0,0,120,,,
        2023-01-15 10:30:00,Upper,1h 5m,Bench Press (Barbell),F,185.0,4,0,0,,,
        2023-01-15 10:30:00,Upper,1h 5m,Running,1,0,0,5.0,1500,,,
        """)
        #expect(history.source == .strong && history.needsUnit)
        #expect(history.skippedRows == 0)
        #expect(history.workouts[0].exercises[1].sets.map(\.durationSeconds) == [1500], "the run is a time")
        #expect(history.workouts[0].end.timeIntervalSince(history.workouts[0].start) == 65 * 60)
        #expect(history.workouts[0].exercises[0].sets.map(\.setType) == [.warmup, .working, .failure])
        let pounds = history.withWeights(in: .pounds)
        #expect(!pounds.needsUnit && pounds.workouts[0].exercises[0].sets[1].weightKg == 83.915)
        #expect(history.withWeights(in: .kilograms).workouts[0].exercises[0].sets[1].weightKg == 185)
    }

    @Test func strongWithSemicolonsKnowsItsUnit() throws {
        let history = try parse("\u{FEFF}" + #"""
        "Workout #";"Date";"Workout Name";"Duration (sec)";"Exercise Name";"Set Order";"Weight (kg)";"Reps";"RPE";"Seconds";"Notes";"Workout Notes"
        "1";"2026-07-27 06:52:00";"Alt";"3600";"Squat (Barbell)";"1";"102,5";"5";"";"0";"";"iyi; güçlü"
        """#.replacingOccurrences(of: "\n", with: "\r\n"))
        #expect(!history.needsUnit)
        #expect(history.workouts[0].exercises[0].sets[0].weightKg == 102.5)
        #expect(history.workouts[0].notes == "iyi; güçlü")
        #expect(history.workouts[0].end.timeIntervalSince(history.workouts[0].start) == 3600)
    }

    @Test func otherFilesAreRefused() {
        #expect(throws: ImportError.unknownFormat) { try parse("a,b,c\n1,2,3") }
        #expect(throws: ImportError.unknownFormat) { try parse("") }
        #expect(throws: ImportError.empty) { try parse(hevyHeader()) }
    }
}

@Suite("Workout CSV")
struct WorkoutCSVTests {
    /// What goes out comes back in the same.
    @Test func theExportReadsBackAsItWas() async throws {
        let repo = SwiftDataWorkoutRepository(modelContainer: try DataStore.inMemory())
        let start = Date(timeIntervalSince1970: 1_766_390_400)
        let sets = [
            SetInput(weightKg: 40, reps: 10, setType: .warmup, isCompleted: true), SetInput(weightKg: 82.5, reps: 5, rir: 2, isCompleted: true),
            SetInput(weightKg: 31.25, reps: 4, setType: .failure, isCompleted: true), SetInput(weightKg: 99, reps: 9),
        ]
        let workout = try await repo.start(WorkoutDraft(
            name: "Üst, ağır", startedAt: start, endedAt: start.addingTimeInterval(4500), notes: "said \"easy\"",
            exercises: [WorkoutExerciseDraft(ref: .catalog("bench"), notes: "=1+1", sets: sets)]
        ), userId: testUser)
        let utc = TimeZone(identifier: "UTC")!
        let text = WorkoutCSV.text([workout], names: [.catalog("bench"): "Bench Press"], timeZone: utc)
        let back = try ImportParser.parse(Data(text.utf8), timeZone: utc)
        #expect(!back.needsUnit, "its own file says kilograms, whatever unit the reader uses")
        let first = try #require(back.workouts.first)
        #expect(first.name == "Üst, ağır" && first.start == start && first.end == start.addingTimeInterval(4500))
        #expect(first.notes == "said \"easy\"" && first.exercises[0].name == "Bench Press")
        #expect(first.exercises[0].sets.map(\.weightKg) == [40, 82.5, 31.25], "the set that was not done stays out")
        #expect(first.exercises[0].sets.map(\.setType) == [.warmup, .working, .failure] && first.exercises[0].sets[1].rir == 2)
        #expect(first.exercises[0].notes == "'=1+1", "never a formula")
    }
}

@Suite("Import: matching names")
struct ExerciseMatcherTests {
    private func matcher() throws -> ExerciseMatcher {
        ExerciseMatcher(items: try CatalogPackage.decode(Data(contentsOf: realCatalogURL)).exercises.map { record in
            ExerciseListItem(
                id: record.id, nameEn: record.translations["en"]?.name ?? record.id, nameTr: record.translations["tr"]?.name ?? record.id,
                aliases: record.translations.values.flatMap(\.aliases),
                primaryMuscles: record.primaryMuscles, equipment: record.equipment, isCore: record.isCore
            )
        })
    }

    /// A file this app wrote before the names were cleaned up comes back to the same exercises.
    @Test(arguments: [
        ("Barbell Bench Press - Medium Grip", "barbell-bench-press-medium-grip"), ("Wide-Grip Lat Pulldown", "wide-grip-lat-pulldown"),
        ("Standing Military Press", "standing-military-press"), ("Dumbbell Bicep Curl", "dumbbell-bicep-curl"), ("Barfiks", "pullups"),
    ])
    func namesFromBeforeARenameStillFit(name: String, id: String) throws {
        #expect(try matcher().match(name) == .certain(id))
    }

    @Test(arguments: [
        ("Bench Press (Barbell)", "barbell-bench-press-medium-grip"), ("Squat (Barbell)", "barbell-full-squat"),
        ("Deadlift (Barbell)", "barbell-deadlift"), ("Lat Pulldown (Cable)", "wide-grip-lat-pulldown"),
        ("Lateral Raise (Dumbbell)", "side-lateral-raise"), ("Pull Up", "pullups"),
        ("Pull Up (Weighted)", "pullups"), ("Leg Press (Machine)", "leg-press"),
        ("Triceps Rope Pushdown", "triceps-pushdown-rope-attachment"), ("Bicep Curl (Dumbbell)", "dumbbell-bicep-curl"),
        ("Overhead Press (Barbell)", "standing-military-press"), ("Skullcrusher (Barbell)", "ez-bar-skullcrusher"),
        ("Seated Shoulder Press (Machine)", "machine-shoulder-military-press"), ("Crunch (Weighted)", "crunches"),
        ("Pull Up (Assisted)", "band-assisted-pull-up"), ("Barbell Curl", "barbell-curl"),
        ("T Bar Row", "t-bar-row-with-handle"), ("Barbell Deadlift", "barbell-deadlift"),
    ])
    func namesBothAppsUse(name: String, id: String) throws {
        #expect(try matcher().match(name) == .certain(id))
    }

    @Test func whatWasWorkedOutIsOnlyLikely() throws {
        let matcher = try matcher()
        guard case .likely = matcher.match("Shrug (Smith Machine)") else { Issue.record("should be a guess"); return }
    }

    /// 40 kg of help on a dip is not a dip at body weight.
    @Test func helpNeverBecomesThePlainExercise() throws {
        let matcher = try matcher()
        #expect(matcher.match("Chest Dip (Assisted)") == .none(muscle: "triceps"))
        #expect(matcher.match("Triceps Dip (Assisted)") == .none(muscle: "triceps"))
    }

    /// Close, but another movement or another tool: shown for a look.
    @Test(arguments: ["Kettlebell Swing", "Back Extension (Machine)", "Lateral Raise (Cable)"])
    func aCloseExerciseIsNotCertain(name: String) throws {
        if case .certain(let id) = try matcher().match(name) { Issue.record("\(name) → \(id)") }
    }

    @Test func aPlainNameMeansThePlainMovement() throws {
        let matcher = try matcher()
        #expect(matcher.match("Clean (Barbell)") == .certain("clean"))
        #expect(matcher.match("Walking Lunge") == .certain("bodyweight-walking-lunge"))
    }

    @Test func unknownNamesPointToAMuscleOrNothing() throws {
        let matcher = try matcher()
        #expect(matcher.match("Belt Squat March X200") == .none(muscle: "quadriceps"))
        #expect(matcher.match("MURPH") == .none(muscle: nil))
    }

    /// Every id in the table exists; a renamed catalogue exercise would silently stop matching.
    @Test func theTableOnlyNamesCatalogueExercises() throws {
        let known = Set(try CatalogPackage.decode(Data(contentsOf: realCatalogURL)).exercises.map(\.id))
        #expect(ExerciseMatcher.tableIds.subtracting(known) == [])
        #expect(ExerciseMatcher.tableIds.count > 90)
    }
}

@Suite("Import: storing")
struct WorkoutImporterTests {
    private let day: TimeInterval = 86_400

    private func history(_ count: Int, exercise: String = "Bench Press (Barbell)", weight: Double = 80) -> ImportedHistory {
        let first = Date(timeIntervalSinceNow: -Double(count + 1) * 7 * day)
        let workouts = (0..<count).map { index -> ImportedHistory.Workout in
            let start = first.addingTimeInterval(Double(index) * 7 * day)
            let sets = [5, 5].map { SetInput(weightKg: weight + Double(index), reps: $0, isCompleted: true) }
            return .init(name: "Push", start: start, end: start.addingTimeInterval(3600), notes: nil, exercises: [
                .init(name: exercise, supersetGroup: nil, notes: nil, sets: sets), .init(name: "Belt Thing", supersetGroup: nil, notes: nil, sets: sets),
            ])
        }
        return ImportedHistory(source: .hevy, workouts: workouts, needsUnit: false, skippedRows: 0)
    }

    private func make() throws -> (SwiftDataWorkoutRepository, SwiftDataPersonalRecordService, WorkoutImporter, SwiftDataCustomExerciseRepository) {
        let container = try DataStore.inMemory()
        let records = SwiftDataPersonalRecordService(modelContainer: container)
        return (
            SwiftDataWorkoutRepository(modelContainer: container), records, WorkoutImporter(modelContainer: container, records: records),
            SwiftDataCustomExerciseRepository(modelContainer: container)
        )
    }

    private let choices: [String: ImportChoice] = ["Bench Press (Barbell)": .catalog("bench"), "Belt Thing": .own(muscle: "quadriceps")]

    @Test func workoutsRecordsAndOwnExercisesArriveOnce() async throws {
        let (workouts, records, importer, own) = try make()
        let file = history(4)
        let receipt = try await importer.run(file, choices: choices, userId: testUser)
        #expect(receipt.workoutIds.count == 4 && receipt.alreadyHere == 0 && receipt.customExerciseIds.count == 1)
        let stored = try await workouts.finishedWorkouts(userId: testUser, before: nil, limit: 10)
        #expect(stored.count == 4 && stored.allSatisfy { $0.source == .imported && $0.exercises.count == 2 })
        #expect(stored.first?.exercises[0].sets.map(\.input.weightKg) == [83, 83])
        #expect(try await records.current(userId: testUser, ref: .catalog("bench")).first { $0.metric == .weight }?.value == 83)
        #expect(try await own.all(userId: testUser).map(\.input.name) == ["Belt Thing"])

        #expect(try await importer.alreadyHere(file, userId: testUser).count == 4)
        let again = try await importer.run(file, choices: choices, userId: testUser)
        #expect(again.workoutIds.isEmpty && again.alreadyHere == 4 && again.customExerciseIds.isEmpty)
        #expect(try await own.all(userId: testUser).count == 1)
    }

    /// The files have no time zone: read again two hours further west, every start is two hours later.
    @Test(arguments: [2.0, -9.5, 13.75])
    func theSameFileReadInAnotherTimeZoneIsNotNew(hours: Double) async throws {
        let (workouts, _, importer, _) = try make()
        let file = history(6)
        _ = try await importer.run(file, choices: choices, userId: testUser)
        var moved = file
        for index in moved.workouts.indices {
            // Summer time makes some of them an hour off the rest.
            let shift = (hours + (index < 2 ? 1 : 0)) * 3600
            moved.workouts[index].start += shift
            moved.workouts[index].end += shift
        }
        #expect(try await importer.alreadyHere(moved, userId: testUser).count == 6)
        #expect(try await importer.run(moved, choices: choices, userId: testUser).workoutIds.isEmpty)
        #expect(try await workouts.finishedDates(userId: testUser).count == 6)
    }

    /// At home, then abroad with newer workouts, then abroad again: the last file matches partly to the minute.
    @Test func aThirdImportStillRecognisesTheFirst() async throws {
        let (workouts, _, importer, _) = try make()
        let file = history(8)
        var home = file
        home.workouts = Array(file.workouts[..<5])
        _ = try await importer.run(home, choices: choices, userId: testUser)
        var abroad = file
        for index in abroad.workouts.indices { abroad.workouts[index].start += 7200; abroad.workouts[index].end += 7200 }
        #expect(try await importer.run(abroad, choices: choices, userId: testUser).workoutIds.count == 3)
        #expect(try await importer.run(abroad, choices: choices, userId: testUser).workoutIds.isEmpty)
        #expect(try await workouts.finishedDates(userId: testUser).count == 8)
    }

    /// The same routine a day later is another workout, however alike the two are.
    @Test func theNextDayIsNotTheSameWorkout() async throws {
        let (_, _, importer, _) = try make()
        _ = try await importer.run(history(1), choices: choices, userId: testUser)
        var next = history(1)
        next.workouts[0].start += day
        next.workouts[0].end += day
        #expect(try await importer.alreadyHere(next, userId: testUser).isEmpty)
    }

    @Test func otherWorkoutsNearbyAreNew() async throws {
        let (_, _, importer, _) = try make()
        _ = try await importer.run(history(3), choices: choices, userId: testUser)
        var other = history(3)
        for index in other.workouts.indices {
            other.workouts[index].start += 7200
            other.workouts[index].end += 7200 + Double(index + 1) * 60
        }
        #expect(try await importer.alreadyHere(other, userId: testUser).isEmpty, "same names, other lengths")
    }

    /// A leg press logged with both sides together; this app counts one side.
    @Test func weightsOfBothSidesAreHalved() async throws {
        let (workouts, _, importer, _) = try make()
        _ = try await importer.run(
            history(1, exercise: "Leg Press (Machine)", weight: 200), choices: ["Leg Press (Machine)": .catalog("leg-press")],
            halved: ["Leg Press (Machine)"], userId: testUser
        )
        let row = try #require(try await workouts.finishedWorkouts(userId: testUser, before: nil, limit: 1).first?.exercises.first)
        #expect(row.sets.map(\.input.weightKg) == [100, 100])
    }

    /// The workouts are stored when the records are worked out: a failure there is not a failed import.
    @Test func aRecordFailureDoesNotLoseTheReceipt() async throws {
        struct Broken: PersonalRecordDetecting {
            func records(for set: SetSnapshot, ref: ExerciseRef, userId: UUID, workoutId: UUID) async throws -> [PersonalRecordHit] { [] }
            func exerciseChanged(ref: ExerciseRef, userId: UUID) async throws { throw DataError.invalidValue("test") }
        }
        let importer = WorkoutImporter(modelContainer: try DataStore.inMemory(), records: Broken())
        #expect(try await importer.run(history(2), choices: choices, userId: testUser).workoutIds.count == 2)
    }

    @Test func undoTakesTheImportBackAndNothingElse() async throws {
        let (workouts, records, importer, own) = try make()
        let mine = Date(timeIntervalSinceNow: -3600)
        try await workouts.start(WorkoutDraft(startedAt: mine, endedAt: Date(), exercises: [
            WorkoutExerciseDraft(ref: .catalog("bench"), sets: [SetInput(weightKg: 70, reps: 5, isCompleted: true)]),
        ]), userId: testUser)
        let receipt = try await importer.run(history(3), choices: choices, userId: testUser)
        try await importer.undo(receipt, userId: testUser)
        #expect(try await workouts.finishedDates(userId: testUser) == [mine])
        #expect(try await own.all(userId: testUser).isEmpty)
        #expect(try await records.current(userId: testUser, ref: .catalog("bench")).first { $0.metric == .weight }?.value == 70)
        #expect(try await importer.run(history(3), choices: choices, userId: testUser).workoutIds.count == 3, "it can be done again")
    }

    @Test func leftOutExercisesAndEmptyWorkoutsStayOut() async throws {
        let (workouts, _, importer, _) = try make()
        let receipt = try await importer.run(
            history(2), choices: ["Bench Press (Barbell)": .leaveOut, "Belt Thing": .leaveOut], userId: testUser
        )
        #expect(receipt.workoutIds.isEmpty)
        #expect(try await workouts.finishedDates(userId: testUser).isEmpty)
    }

    /// 21 kg of help on a pull-up is not 21 kg on a belt.
    @Test func helpIsNotStoredAsLoad() async throws {
        let (workouts, _, importer, _) = try make()
        let file = history(1, exercise: "Pull Up (Assisted)", weight: 21)
        _ = try await importer.run(file, choices: ["Pull Up (Assisted)": .catalog("band-assisted-pull-up")], userId: testUser)
        let row = try #require(try await workouts.finishedWorkouts(userId: testUser, before: nil, limit: 1).first?.exercises.first)
        #expect(row.sets.allSatisfy { $0.input.weightKg == 0 })
        #expect(row.notes?.contains("21") == true)
    }

    @Test func aLongHistoryIsQuick() async throws {
        let (workouts, _, importer, _) = try make()
        let clock = ContinuousClock()
        let elapsed = try await clock.measure { _ = try await importer.run(history(600), choices: choices, userId: testUser) }
        #expect(try await workouts.finishedDates(userId: testUser).count == 600)
        #expect(elapsed < .seconds(20), "took \(elapsed)")
    }
}
