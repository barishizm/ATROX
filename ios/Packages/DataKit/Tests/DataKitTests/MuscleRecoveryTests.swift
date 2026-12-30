@testable import DataKit
import Foundation
import SwiftData
import Testing

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func hours(_ value: Double) -> TimeInterval { value * 3600 }

@Suite struct MuscleRecoveryTests {
    private func recover(_ loads: [(hoursAgo: Double, sets: [String: Double])]) -> [String: MuscleRecovery] {
        RecoveryModel.recovery(after: loads.map { MuscleLoad(date: start.addingTimeInterval(-hours($0.hoursAgo)), sets: $0.sets) }, now: start)
    }

    @Test func moreSetsNeedMoreRestButNeverMoreThanTheLongest() {
        let rests = [1.0, 3, 6, 10, 40].map { RecoveryModel.rest(after: $0, of: "chest") }
        #expect(rests == rests.sorted() && Set(rests).count == rests.count)
        #expect(rests.allSatisfy { $0 > 0 && $0 <= hours(72) })
        // An ordinary chest day (6 sets) lands between two and three days, a small one (3 sets) under two.
        #expect((hours(48)...hours(72)).contains(rests[2]))
        #expect((hours(24)...hours(48)).contains(rests[1]))
    }

    @Test func largeLowerBodyMusclesRestLonger() {
        #expect(RecoveryModel.rest(after: 6, of: "quadriceps") > RecoveryModel.rest(after: 6, of: "biceps"))
    }

    @Test func aSetOnTheSideDoesNotSendAMuscleToRest() {
        #expect(recover([(1, ["triceps": 0.5])]).isEmpty)
        #expect(RecoveryModel.rest(after: 0.99, of: "triceps") == 0)
    }

    @Test func theShareRisesToOneAndTheStateFollows() throws {
        let chest = try #require(recover([(0, ["chest": 6])])["chest"])
        let rest = chest.remaining(at: start)
        #expect(chest.state(at: start) == .resting)
        #expect(chest.percent(at: start) < chest.percent(at: start.addingTimeInterval(rest / 2)))
        #expect(chest.state(at: chest.readyAt.addingTimeInterval(-hours(3))) == .nearly)
        #expect(chest.percent(at: chest.readyAt.addingTimeInterval(-60)) == 99, "100 is kept for a muscle that is ready")
        #expect(chest.state(at: chest.readyAt) == .ready && chest.percent(at: chest.readyAt) == 100)
        #expect(chest.remaining(at: chest.readyAt.addingTimeInterval(hours(100))) == 0)
    }

    @Test func trainingAgainTooEarlyAddsToTheRestAndNeverShortensIt() throws {
        let once = try #require(recover([(24, ["chest": 8])])["chest"])
        let twice = try #require(recover([(24, ["chest": 8]), (0, ["chest": 3])])["chest"])
        let rested = try #require(recover([(0, ["chest": 3])])["chest"])
        #expect(twice.readyAt >= once.readyAt)
        #expect(twice.readyAt > rested.readyAt)
        #expect(twice.remaining(at: start) <= hours(72))
        // A single light set after a hard day takes nothing off.
        let light = try #require(recover([(1, ["chest": 20]), (0, ["chest": 1])])["chest"])
        #expect(light.readyAt >= start.addingTimeInterval(-hours(1) + RecoveryModel.rest(after: 20, of: "chest") - 1))
    }

    @Test func theOrderOfTheWorkoutsDoesNotMatterAndOldOrFutureOnesAreIgnored() {
        let loads: [(hoursAgo: Double, sets: [String: Double])] = [(30, ["lats": 6]), (6, ["lats": 4])]
        #expect(recover(loads) == recover(loads.reversed()))
        #expect(recover([(24 * 11, ["lats": 30])]).isEmpty)
        #expect(recover([(-2, ["lats": 30])]).isEmpty)
    }

    @Test func effortWeighsASet() {
        #expect(RecoveryModel.effort(rpe: nil, rir: nil) == 1)
        #expect(RecoveryModel.effort(rpe: 9.5, rir: nil) > 1 && RecoveryModel.effort(rpe: nil, rir: 0) > 1)
        #expect(RecoveryModel.effort(rpe: 6, rir: nil) < 1 && RecoveryModel.effort(rpe: nil, rir: 5) < 1)
        #expect(RecoveryModel.effort(rpe: 8, rir: 0) == 1, "RPE is what the person typed last")
    }

    @Test func theReportNamesWhatRestsAndWhetherADayCanBeTrained() throws {
        let report = RecoveryReport(muscles: recover([(0, ["chest": 8, "triceps": 4]), (60, ["biceps": 6])]), hasTraining: true)
        #expect(report.resting(at: start) == ["chest", "triceps"], "the longest rest first; biceps are done")
        #expect(report.tired(among: ["triceps", "lats"], at: start) == ["triceps"])
        #expect(report.tired(among: ["lats"], at: start).isEmpty)
        #expect(report.state(of: "calves", at: start) == .ready)
        #expect(report.readyAt(["chest", "triceps"], now: start) == report.muscles["chest"]?.readyAt)
        #expect(report.readyAt(["calves"], now: start) == nil)
    }

    @Test func ofTheReadyMusclesTheOneThatWaitedLongestComesFirst() {
        let loads: [(hoursAgo: Double, sets: [String: Double])] = [(100, ["biceps": 6, "lats": 6]), (150, ["calves": 6]), (0, ["chest": 8])]
        let report = RecoveryReport(muscles: recover(loads), hasTraining: true)
        #expect(report.rested(at: start) == ["calves", "biceps", "lats"], "chest still rests; of one day from A to Z")
        #expect(RecoveryReport.empty.rested(at: start).isEmpty)
    }

    @Test func aNearlyRestedMuscleDoesNotStandInTheWayOfADay() throws {
        let muscles = recover([(0, ["chest": 6])])
        let soon = try #require(muscles["chest"]).readyAt.addingTimeInterval(-hours(5))
        #expect(RecoveryReport(muscles: muscles, hasTraining: true).tired(among: ["chest"], at: soon).isEmpty)
    }

    @Test func aDayIsAboutTheMusclesItTrainsFirst() {
        let roles = ["bench": MuscleRoles(primary: ["chest"], secondary: ["triceps"]), "plank": MuscleRoles(primary: ["abdominals"])]
        #expect(RecoveryReport.mainMuscles(of: [("bench", 3), ("plank", 1), ("own", 4)], roles: roles) == ["chest"])
    }

    @Test func rolesNameEachMuscleOnce() {
        let weights = MuscleRoles(primary: ["chest"], secondary: ["chest", "triceps"]).weights
        #expect(weights == ["chest": 1, "triceps": 0.5])
    }
}

@Suite struct TrainingRecoveryTests {
    private let clock = TestClock()

    private func stats(_ workouts: [WorkoutDraft]) async throws -> TrainingStats {
        let container = try DataStore.inMemory()
        _ = try await CatalogService(modelContainer: container, bundled: {
            try CatalogPackage.decode(Data(contentsOf: realCatalogURL))
        }).bootstrap()
        let repository = SwiftDataWorkoutRepository(modelContainer: container, clock: clock.closure)
        for draft in workouts { try await repository.start(draft, userId: testUser) }
        return TrainingStats(modelContainer: container, clock: clock.closure, calendar: Calendar(identifier: .gregorian))
    }

    private func bench(hoursAgo: Double, sets: Int, type: SetType = .working, done: Bool = true, source: WorkoutSource = .manual) -> WorkoutDraft {
        let end = clock.now.addingTimeInterval(-hours(hoursAgo))
        return WorkoutDraft(
            startedAt: end.addingTimeInterval(-3600), endedAt: end, source: source,
            exercises: [WorkoutExerciseDraft(
                ref: .catalog("barbell-bench-press-medium-grip"),
                sets: Array(repeating: SetInput(weightKg: 80, reps: 8, setType: type, isCompleted: done), count: sets)
            )]
        )
    }

    @Test func aChestDayRestsTheChestAndLeavesTheLegsReady() async throws {
        let report = try await stats([bench(hoursAgo: 2, sets: 5)]).recovery(userId: testUser)
        #expect(report.hasTraining)
        #expect(report.state(of: "chest", at: clock.now) == .resting)
        #expect(report.state(of: "quadriceps", at: clock.now) == .ready)
        #expect(report.resting(at: clock.now).first == "chest")
        #expect(report.muscles["chest"]?.trainedAt == clock.now.addingTimeInterval(-hours(2)), "counted from the end of the workout")
    }

    @Test func warmUpsOpenSetsAndTheFirstQuestionsAskForNoRest() async throws {
        let warm = try await stats([bench(hoursAgo: 2, sets: 5, type: .warmup)]).recovery(userId: testUser)
        #expect(warm.muscles.isEmpty && warm.hasTraining)
        let open = try await stats([bench(hoursAgo: 2, sets: 5, done: false)]).recovery(userId: testUser)
        #expect(open.muscles.isEmpty)
        let told = try await stats([bench(hoursAgo: 2, sets: 5, source: .onboarding)]).recovery(userId: testUser)
        #expect(told == .empty)
    }

    @Test func nobodyElsesTrainingAndNoTrainingSaysNothing() async throws {
        let mine = try await stats([bench(hoursAgo: 2, sets: 5)])
        #expect(await mine.recovery(userId: otherUser) == .empty)
        let rested = try await stats([bench(hoursAgo: 24 * 14, sets: 8)]).recovery(userId: testUser)
        #expect(rested.hasTraining && rested.muscles.isEmpty)
    }
}
