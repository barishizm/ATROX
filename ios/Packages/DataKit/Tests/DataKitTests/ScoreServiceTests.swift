@testable import DataKit
import Foundation
import StrengthKit
import SwiftData
import Testing

private let bench = "barbell-bench-press-medium-grip"

private struct ScoreEnv {
    let container: ModelContainer
    let clock = TestClock()
    let workouts: SwiftDataWorkoutRepository
    let version = LockedBox("1.0.0")
    let service: ScoreService

    init(seedHistory: Bool = true, confirmedIn suite: String? = nil) async throws {
        container = try DataStore.inMemory()
        let now = clock.now
        let box = version
        let model = try EmbeddedModelBundle.model()
        workouts = SwiftDataWorkoutRepository(modelContainer: container, clock: clock.closure)
        service = ScoreService(
            modelContainer: container, scoringModel: { ScoringModel(model: model, version: box.value) }, clock: clock.closure,
            calendar: Calendar(identifier: .gregorian),
            confirmedSets: { user in suite.flatMap(UserDefaults.init(suiteName:)).map { ConfirmedSets(userId: user, defaults: $0) } ?? ConfirmedSets() }
        )
        try await MainActor.run { try DataFixtures.seed(container, userId: testUser, now: now) }
        if seedHistory {
            for draft in TrainingFixtures.twelveWeekHistory(now: now) { try await workouts.start(draft, userId: testUser) }
        }
    }

    @discardableResult
    func addWorkout(
        _ id: String, weight: Double, reps: Int, daysAgo: Int = 0, source: WorkoutSource = .manual
    ) async throws -> WorkoutSnapshot {
        let start = clock.now.addingTimeInterval(-Double(daysAgo) * 86_400 - 3_600)
        let sets = [SetInput(weightKg: weight, reps: reps, rir: 1, setType: .working, isCompleted: true)]
        return try await workouts.start(
            WorkoutDraft(
                startedAt: start, endedAt: start.addingTimeInterval(1_800), source: source,
                exercises: [WorkoutExerciseDraft(ref: .catalog(id), sets: sets)]
            ),
            userId: testUser
        )
    }

    func snapshots() throws -> [ScoreSnapshot] {
        try ModelContext(container).fetch(FetchDescriptor<ScoreSnapshot>())
    }
}

private final class LockedBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: String
    init(_ value: String) { stored = value }
    var value: String { get { lock.withLock { stored } } set { lock.withLock { stored = newValue } } }
}

private func ready(_ outcome: ScoreOutcome) throws -> ScoreOverview {
    guard case .ready(let overview) = outcome else { throw Failure.notReady(outcome) }
    return overview
}

private enum Failure: Error { case notReady(ScoreOutcome) }

@Suite struct ScoreServiceTests {
    @Test func scoresTheHistoryAndAggregatesGroups() async throws {
        let env = try await ScoreEnv()
        let overview = try ready(await env.service.overview(userId: testUser))
        let score = try #require(overview.exercises[bench])
        #expect((1...99).contains(score.score.score))
        #expect(score.basis != nil)
        #expect(overview.overall != nil)
        #expect(overview.muscles["chest"] != nil)
    }

    /// The small curve and the big chart read the same sets: one point a training day, oldest first.
    @Test func theSmallCurveAgreesWithTheChart() async throws {
        let env = try await ScoreEnv()
        let points = await env.service.estimates(userId: testUser, exerciseId: bench, weeks: 52)
        let chart = try #require(await env.service.exerciseProgress(userId: testUser, exerciseId: bench, population: .gym))
        #expect(!points.isEmpty && points.map(\.date) == points.map(\.date).sorted())
        #expect(points.map(\.e1rmKg) == chart.points.map(\.e1rmKg))
        let lately = await env.service.estimates(userId: testUser, exerciseId: bench, weeks: 4)
        #expect(lately.count < points.count && lately.last == points.last)
        #expect(await env.service.estimates(userId: testUser, exerciseId: "no-such-exercise", weeks: 52).isEmpty)
    }

    @Test func incrementalEqualsFullAfterAWorkoutAndAfterAnEdit() async throws {
        let env = try await ScoreEnv()
        _ = await env.service.recalculate(userId: testUser, trigger: .everything)  // warm the cache
        // A believable step up (a bigger jump would wait for the user's confirmation as an outlier).
        try await env.addWorkout(bench, weight: 77.5, reps: 6)
        let incremental = try ready(await env.service.recalculate(userId: testUser, trigger: .exercises([bench])))
        await env.service.reset()
        let full = try ready(await env.service.recalculate(userId: testUser, trigger: .everything))
        #expect(incremental == full)
        #expect(incremental.exercises[bench]?.basis?.weightKg == 77.5)

        // Edit: remove that workout's set → back to the earlier strength, still equal to a full pass.
        let finished = try await env.workouts.finishedWorkouts(userId: testUser, before: nil, limit: 1)
        let newest = try #require(finished.first)
        try await env.workouts.delete(id: newest.id)
        let afterDelete = try ready(await env.service.recalculate(userId: testUser, trigger: .exercises([bench])))
        await env.service.reset()
        #expect(afterDelete == (try ready(await env.service.recalculate(userId: testUser, trigger: .everything))))
        #expect(afterDelete.exercises[bench]?.basis?.weightKg != 77.5)
    }

    @Test func refreshStillPublishesWhatAnEarlierOverviewComputedWithoutStoring() async throws {
        let env = try await ScoreEnv()
        // `overview` fills the cache but writes no snapshots; the next refresh must not mistake that for "already done".
        let overview = try ready(await env.service.overview(userId: testUser))
        #expect(try env.snapshots().isEmpty)
        let published = try ready(try #require(await env.service.refresh(userId: testUser)))
        #expect(published == overview)
        #expect(try !env.snapshots().isEmpty)
        #expect(await env.service.refresh(userId: testUser) == nil)
    }

    @Test func refreshOnlyWorksWhenSomethingScoreRelevantChanged() async throws {
        let env = try await ScoreEnv()
        #expect(await env.service.refresh(userId: testUser) != nil)  // first run computes
        #expect(await env.service.refresh(userId: testUser) == nil)  // nothing changed
        try await env.addWorkout(bench, weight: 77.5, reps: 6)
        let after = try ready(try #require(await env.service.refresh(userId: testUser)))
        #expect(after.exercises[bench]?.basis?.weightKg == 77.5)
        await env.service.reset()
        #expect(after == (try ready(await env.service.recalculate(userId: testUser, trigger: .everything))))
        // A new weigh-in changes everyone's scores.
        let context = ModelContext(env.container)
        context.insert(BodyMeasurement(userId: testUser, input: MeasurementInput(date: env.clock.now.addingTimeInterval(60), weightKg: 95), now: env.clock.now))
        try context.save()
        #expect(await env.service.refresh(userId: testUser) != nil)
        // A new model version too.
        env.version.value = "1.2.0"
        #expect(await env.service.refresh(userId: testUser) != nil)
        #expect(await env.service.refresh(userId: testUser) == nil)
    }

    @Test func recalculatingTwiceWritesNoDuplicateSnapshots() async throws {
        let env = try await ScoreEnv()
        _ = await env.service.recalculate(userId: testUser, trigger: .everything)
        let first = try env.snapshots()
        #expect(!first.isEmpty)
        _ = await env.service.recalculate(userId: testUser, trigger: .everything)
        let second = try env.snapshots()
        #expect(second.count == first.count)
        #expect(Set(second.map(\.id)).count == second.count)
        #expect(second.allSatisfy { $0.syncState == .pending })
        #expect(first.contains { $0.scope == .overall && $0.key == "overall" })
        #expect(first.contains { $0.scope == .muscle } && first.contains { $0.scope == .exercise })
    }

    @Test func aChangedScoreUpdatesTodaysSnapshotInPlace() async throws {
        let env = try await ScoreEnv()
        _ = await env.service.recalculate(userId: testUser, trigger: .everything)
        let before = try #require(try env.snapshots().first { $0.key == bench })
        try await env.addWorkout(bench, weight: 77.5, reps: 6)
        _ = await env.service.recalculate(userId: testUser, trigger: .exercises([bench]))
        let rows = try env.snapshots().filter { $0.key == bench }
        #expect(rows.count == 1)
        #expect(rows[0].id == before.id)
        #expect(rows[0].score > before.score)
    }

    @Test func aNewModelVersionRewritesSnapshotsAndKeepsOneRowPerDay() async throws {
        let env = try await ScoreEnv()
        _ = await env.service.recalculate(userId: testUser, trigger: .everything)
        let count = try env.snapshots().count
        env.version.value = "1.1.0"
        _ = await env.service.recalculate(userId: testUser, trigger: .everything)
        let rows = try env.snapshots()
        #expect(rows.count == count)
        #expect(rows.allSatisfy { $0.modelVersion == "1.1.0" })
    }

    /// The new ruler must not look like progress: the past is measured with it too, on the same days.
    @Test func scoresOfAnOlderModelAreWorkedOutAgain() async throws {
        let env = try await ScoreEnv()
        await env.service.backfillIfNeeded(userId: testUser)
        let expected = await env.service.history(userId: testUser, scope: .overall, key: "overall", population: .gym)
        let context = ModelContext(env.container)
        for row in try context.fetch(FetchDescriptor<ScoreSnapshot>()) { row.score /= 2 }
        try context.save()

        #expect(await env.service.rescoreHistoryOfOlderModels(userId: testUser) == false, "the same model has nothing to do")
        env.version.value = "1.1.0"
        #expect(await env.service.rescoreHistoryOfOlderModels(userId: testUser))
        let after = await env.service.history(userId: testUser, scope: .overall, key: "overall", population: .gym)
        #expect(after.map(\.date) == expected.map(\.date))
        for (a, b) in zip(after, expected) { #expect(abs(a.score - b.score) < 1e-9) }
        #expect(try env.snapshots().filter { $0.deletedAt == nil }.allSatisfy { $0.modelVersion == "1.1.0" })
        #expect(await env.service.rescoreHistoryOfOlderModels(userId: testUser) == false, "once is enough")

        // Another device is ahead: its rows stay.
        env.version.value = "1.0.0"
        #expect(await env.service.rescoreHistoryOfOlderModels(userId: testUser) == false)
    }

    @Test func backfillCreatesWeeklySnapshotsOnceAndSeriesIsOrdered() async throws {
        let env = try await ScoreEnv()
        await env.service.backfillIfNeeded(userId: testUser)
        let series = await env.service.history(userId: testUser, scope: .exercise, key: bench, population: .gym)
        #expect(series.count >= 8)
        #expect(series.map(\.date) == series.map(\.date).sorted())
        // Strength grows through the fixture history, so the series must not fall overall.
        #expect(try #require(series.last).score >= #require(series.first).score)
        let count = try env.snapshots().count
        await env.service.backfillIfNeeded(userId: testUser)
        #expect(try env.snapshots().count == count)
        let overall = await env.service.history(userId: testUser, scope: .overall, key: "overall", population: .gym)
        #expect(!overall.isEmpty)
    }

    /// Adding old training and taking it back leaves the months before as they were: the body weight of the day counts,
    /// not today's, and no reference group loses its history.
    @Test func rebuildingTheHistoryIsRepeatable() async throws {
        let env = try await ScoreEnv()
        let old = env.clock.now.addingTimeInterval(-40 * 86_400)
        let context = ModelContext(env.container)
        for row in try context.fetch(FetchDescriptor<BodyMeasurement>()) { row.date = env.clock.now.addingTimeInterval(-100 * 86_400) }
        try context.save()
        await env.service.backfillIfNeeded(userId: testUser)
        let before = await env.service.history(userId: testUser, scope: .exercise, key: bench, population: .gym)

        _ = try await SwiftDataMeasurementRepository(modelContainer: env.container, clock: env.clock.closure)
            .add(MeasurementInput(date: env.clock.now, weightKg: 110), userId: testUser)
        await env.service.rebuildHistory(userId: testUser)
        let after = await env.service.history(userId: testUser, scope: .exercise, key: bench, population: .gym)
        #expect(after.map(\.date) == before.map(\.date))
        for (a, b) in zip(after, before) where b.date < old { #expect(abs(a.score - b.score) < 1e-9) }
        #expect(try #require(after.last).score != #require(before.last).score, "today is scored at today's weight")
    }

    @Test func referenceGroupChangesTheScoreWithoutStoring() async throws {
        let env = try await ScoreEnv()
        let gym = try #require(await env.service.evaluation(userId: testUser, exerciseId: bench, population: .gym))
        let general = try #require(await env.service.evaluation(userId: testUser, exerciseId: bench, population: .general))
        let competitor = try #require(await env.service.evaluation(userId: testUser, exerciseId: bench, population: .competitor))
        #expect(gym.score.score != general.score.score)
        #expect(competitor.score.score < gym.score.score)
        #expect(try env.snapshots().isEmpty)
    }

    @Test func onboardingSquatCountsForTheAnchorSquat() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        try await env.addWorkout("barbell-squat", weight: 100, reps: 5)
        let overview = try ready(await env.service.overview(userId: testUser))
        #expect(overview.exercises["barbell-full-squat"]?.basis?.weightKg == 100)
        #expect(overview.exercises["barbell-squat"] == nil)
    }

    /// What somebody told from memory is no measure for what they lift.
    @Test func theFirstLiftedDayCountsHoweverFarItIsFromTheToldOne() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        try await env.addWorkout(bench, weight: 60, reps: 5, daysAgo: 7, source: .onboarding)
        #expect(try ready(await env.service.overview(userId: testUser)).exercises[bench]?.basis?.weightKg == 60)
        try await env.addWorkout(bench, weight: 80, reps: 5)
        #expect(try ready(await env.service.overview(userId: testUser)).exercises[bench]?.basis?.weightKg == 80)
    }

    @Test func aJumpWaitsForASecondDayAndATypingMistakeStaysOut() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        try await env.addWorkout(bench, weight: 60, reps: 5, daysAgo: 20)
        try await env.addWorkout(bench, weight: 80, reps: 5, daysAgo: 10)
        #expect(try ready(await env.service.overview(userId: testUser)).exercises[bench]?.basis?.weightKg == 60)
        try await env.addWorkout(bench, weight: 82.5, reps: 5, daysAgo: 5)
        #expect(try ready(await env.service.overview(userId: testUser)).exercises[bench]?.basis?.weightKg == 82.5)
        try await env.addWorkout(bench, weight: 200, reps: 5)
        #expect(try ready(await env.service.overview(userId: testUser)).exercises[bench]?.basis?.weightKg == 82.5)
    }

    @Test func aConfirmedJumpCountsAtOnceButNotAfterTheSetIsChanged() async throws {
        let suite = "confirmed-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let env = try await ScoreEnv(seedHistory: false, confirmedIn: suite)
        try await env.addWorkout(bench, weight: 60, reps: 5, daysAgo: 20)
        let jump = try await env.addWorkout(bench, weight: 80, reps: 5)
        let set = try #require(jump.exercises.first?.sets.first)
        #expect(try ready(await env.service.overview(userId: testUser)).exercises[bench]?.basis?.weightKg == 60)
        ConfirmedSets.insert(set.id, weightKg: 80, reps: 5, userId: testUser, defaults: defaults)
        #expect(try ready(await env.service.overview(userId: testUser)).exercises[bench]?.basis?.weightKg == 80)
        var changed = set.input
        changed.weightKg = 180
        try await env.workouts.updateSet(id: set.id, with: changed)
        #expect(try ready(await env.service.overview(userId: testUser)).exercises[bench]?.basis?.weightKg == 60)
    }

    /// Strength, but no training: no day in the week, no volume, no workout in the year.
    @Test func whatWasToldInTheFirstQuestionsIsNoWorkout() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        try await env.addWorkout(bench, weight: 60, reps: 5, source: .onboarding)
        let stats = TrainingStats(modelContainer: env.container, clock: env.clock.closure, calendar: Calendar(identifier: .gregorian))
        let facts = await stats.dashboard(userId: testUser, population: .gym, overallScore: nil)
        #expect(facts.finishedWorkouts == 0 && facts.workoutsThisWeek == 0 && !facts.trainedToday)
        #expect(await stats.workoutCalendar(userId: testUser).isEmpty)
        #expect(await stats.weeklyVolume(userId: testUser, weeks: 1).allSatisfy { $0.totalSets == 0 })
        #expect(try await env.workouts.finishedDates(userId: testUser).isEmpty)
    }

    /// The bars of the Workout page: whole weeks from Monday on, not seven days back from today.
    @Test func setsAreCountedInCalendarWeeks() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        let calendar = Calendar(identifier: .gregorian)
        let stats = TrainingStats(modelContainer: env.container, clock: env.clock.closure, calendar: calendar)
        let today = ScoreCalculator.dayNumber(env.clock.now, calendar: calendar)
        let sinceMonday = today - WeekPeriod.containing(env.clock.now, calendar: calendar).startDay
        try await env.addWorkout(bench, weight: 60, reps: 5)
        try await env.addWorkout(bench, weight: 60, reps: 5, daysAgo: sinceMonday + 1)
        try await env.addWorkout(bench, weight: 60, reps: 5, daysAgo: sinceMonday + 7)
        let sets = await stats.calendarWeekSets(userId: testUser, weeks: 3)
        #expect(sets.count == 3 && sets[0] == 0)
        #expect(sets[1] == sets[2] * 2, "Sunday and the Monday before it are one week")
        #expect(sets[2] > 0)
        #expect(await stats.calendarWeekSets(userId: UUID(), weeks: 3) == [0, 0, 0])
    }

    /// The pages of the weekly summary are read in one go; each has to say what it says when it is read alone.
    @Test func weeksReadTogetherSayWhatEachSaysAlone() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        let stats = TrainingStats(modelContainer: env.container, clock: env.clock.closure, calendar: Calendar(identifier: .gregorian))
        try await env.addWorkout(bench, weight: 60, reps: 5)
        try await env.addWorkout(bench, weight: 60, reps: 5, daysAgo: 8)
        let weeks = await stats.weeklySummaries(userId: testUser, population: .gym, count: 3)
        #expect(weeks.count == 3 && weeks[0].workouts == 1 && weeks[0].trainedDays.count == 1)
        for week in weeks {
            #expect(await stats.weeklySummary(userId: testUser, weekContaining: week.period.start, population: .gym) == week)
        }
        #expect(await stats.weeklySummaries(userId: testUser, population: .gym, count: 0).isEmpty)
    }

    @Test func theLatestRecordIsAWeightWhenAWorkoutSetSeveral() {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        func record(_ id: String, _ kind: RecordKind, _ daysAgo: Double = 0) -> RecordHighlight {
            RecordHighlight(exerciseId: id, kind: kind, value: 100, date: day.addingTimeInterval(-daysAgo * 86_400))
        }
        #expect(TrainingStats.latest([]) == nil)
        #expect(TrainingStats.latest([record("a", .e1rm), record("b", .weight), record("c", .weight, 1)]) == record("b", .weight))
        #expect(TrainingStats.latest([record("a", .volume), record("a", .e1rm)]) == record("a", .e1rm))
        #expect(TrainingStats.latest([record("c", .weight), record("b", .weight)]) == record("b", .weight))
        // Eight with more on the bar rather than twelve with less.
        var long = record("a", .reps), heavy = record("a", .reps)
        long.value = 12
        heavy.value = 8
        #expect(TrainingStats.latest([long, heavy])?.value == 8)
    }

    @Test func theLatestRecordKnowsItsSet() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        let workout = try await env.addWorkout(bench, weight: 82.5, reps: 5)
        let context = ModelContext(env.container)
        context.insert(PersonalRecord(
            userId: testUser, ref: .catalog(bench), kind: .weight, value: 82.5, setId: workout.exercises.first?.sets.first?.id, date: workout.startedAt
        ))
        try context.save()
        let stats = TrainingStats(modelContainer: env.container, clock: env.clock.closure, calendar: Calendar(identifier: .gregorian))
        let facts = await stats.dashboard(userId: testUser, population: .gym, overallScore: nil)
        #expect(facts.lastRecord?.lift == .init(weightKg: 82.5, reps: 5))
    }

    @Test func unavailableWithoutProfileOrWeight() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        let ghost = UUID()
        #expect(await env.service.overview(userId: ghost) == .unavailable(.noProfile))
        let context = ModelContext(env.container)
        context.insert(UserProfile(userId: ghost, input: DataFixtures.profileInput(now: env.clock.now), now: env.clock.now))
        try context.save()
        #expect(await env.service.overview(userId: ghost) == .unavailable(.noBodyweight))
    }

    @Test func bodyweightGetsStaleAfterSixtyDays() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        #expect(await env.service.bodyweight(userId: testUser)?.isStale == false)
        env.clock.advance(by: 61 * 86_400)
        #expect(await env.service.bodyweight(userId: testUser)?.isStale == true)
    }

    @Test func snapshotIdIsDeterministicAndSurvivesTheSyncDTO() throws {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let first = ScoreSnapshot(userId: testUser, scope: .muscle, key: "chest", referenceGroup: "gym", score: 61.5, z: 0.29, confidence: "medium",
            modelVersion: "1.0.0", date: day)
        let second = ScoreSnapshot(
            userId: testUser, scope: .muscle, key: "chest", referenceGroup: "gym", score: 10, z: -1.2, confidence: "low",
            modelVersion: "1.0.1", date: day.addingTimeInterval(3_600)
        )
        #expect(first.id == second.id)
        #expect(first.id != ScoreSnapshot(userId: testUser, scope: .muscle, key: "chest", referenceGroup: "general", score: 1, z: 0,
            confidence: "low", modelVersion: "1", date: day).id)
        let copy = ScoreSnapshot(syncDTO: first.makeDTO())
        #expect(copy.id == first.id && copy.score == 61.5 && copy.key == "chest" && copy.syncState == .synced)
    }

    @Test func insightHasDistributionTargetAndConsistentGroups() async throws {
        let env = try await ScoreEnv()
        var scores: [ReferencePopulation: Double] = [:]
        for group in ReferencePopulation.allCases {
            let insight = try #require(await env.service.insight(userId: testUser, exerciseId: bench, population: group))
            let evaluation = try #require(insight.evaluation)
            scores[group] = evaluation.score.score
            #expect(insight.notScorable == nil && insight.distribution?.points.isEmpty == false)
            #expect(evaluation.score.population == group)
            let band = try #require(insight.bandE1RMKg)
            #expect(band.contains(try #require(evaluation.strength.e1rmKg)))
            if let target = insight.nextTarget {
                #expect(target.minScore > evaluation.score.score && target.gapKg > 0)
                #expect(insight.targetLoads.map(\.reps) == ScoreService.targetReps)
                // Fewer reps need a heavier load.
                #expect(insight.targetLoads.map(\.weightKg) == insight.targetLoads.map(\.weightKg).sorted(by: >))
            }
        }
        // The insight agrees with the stored overview of the preferred group.
        let overview = try ready(await env.service.overview(userId: testUser, population: .gym))
        #expect(overview.exercises[bench]?.score.score == scores[.gym])
        #expect(try #require(scores[.competitor]) < #require(scores[.gym]))
    }

    @Test func insightExplainsMissingScores() async throws {
        let env = try await ScoreEnv(seedHistory: false)
        #expect(await env.service.insight(userId: testUser, exerciseId: UUID().uuidString, population: .gym)?.notScorable == .notInModel)
        #expect(await env.service.insight(userId: testUser, exerciseId: bench, population: .gym)?.notScorable == .noData)
        try await env.addWorkout(bench, weight: 60, reps: 8)
        let one = try #require(await env.service.insight(userId: testUser, exerciseId: bench, population: .gym))
        #expect(one.evaluation != nil)
        #expect(one.reasons.contains(.fewSessions))
    }
}

@Suite struct ScoreTriggerSaveTests {
    /// Runs `body`, saves, and returns the `didSave` notification of that save.
    private func saveNotification(_ container: ModelContainer, _ body: (ModelContext) throws -> Void) throws -> Notification {
        final class Box: @unchecked Sendable { var notification: Notification? }
        let box = Box()
        let context = ModelContext(container)
        let observer = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { box.notification = $0 }
        defer { NotificationCenter.default.removeObserver(observer) }
        try body(context)
        try context.save()
        return try #require(box.notification)
    }

    @Test func derivedOnlySavesAreNotRelevant() throws {
        let container = try DataStore.inMemory()
        let snapshot = try saveNotification(container) {
            $0.insert(ScoreSnapshot(
                userId: testUser, scope: .overall, key: "overall", referenceGroup: "gym", score: 50, z: 0, confidence: "high",
                modelVersion: "1", date: Date(timeIntervalSince1970: 1_800_000_000), now: Date(timeIntervalSince1970: 1_800_000_000)))
        }
        #expect(!ScoreTrigger.isRelevant(saveNotification: snapshot))
    }

    @Test func historySavesAreRelevant() throws {
        let container = try DataStore.inMemory()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let mixed = try saveNotification(container) {
            $0.insert(ScoreSnapshot(
                userId: testUser, scope: .overall, key: "overall", referenceGroup: "gym", score: 50, z: 0, confidence: "high",
                modelVersion: "1", date: now, now: now))
            $0.insert(Workout(
                userId: testUser, name: nil, startedAt: now, endedAt: now,
                routineId: nil, routineDayId: nil, notes: nil, source: .manual, now: now
            ))
        }
        #expect(ScoreTrigger.isRelevant(saveNotification: mixed))
        #expect(ScoreTrigger.isRelevant(saveNotification: Notification(name: ModelContext.didSave)))
    }
}
