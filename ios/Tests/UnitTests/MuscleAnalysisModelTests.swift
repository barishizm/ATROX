import DataKit
import DesignSystem
import Foundation
import Testing

@testable import ATROX

@MainActor
@Suite struct MuscleAnalysisModelTests {
    private func row(_ muscle: Muscle, score: Double?, sets: Double = 0, weak: Bool = false) -> MuscleAnalysisModel.Row {
        MuscleAnalysisModel.Row(muscle: muscle, score: score, sets: sets, change: nil, isWeak: weak)
    }

    @Test func rowsCoverEveryMuscleAndCarryTheLastSevenDaysOfSets() {
        let report = MuscleReport(last7Days: ["chest": 7.5, "lats": 4], weekly: [:])
        let rows = MuscleAnalysisModel.rows(overview: nil, report: report, changes: [:])
        #expect(rows.count == Muscle.allCases.count)
        #expect(rows.first { $0.muscle == .chest }?.sets == 7.5)
        #expect(rows.first { $0.muscle == .calves }?.sets == 0)
        #expect(rows.allSatisfy { $0.score == nil && !$0.isWeak })
    }

    @Test func scoreModeListsBestFirstAndUnscoredLast() {
        let rows = [row(.calves, score: nil), row(.chest, score: 40), row(.lats, score: 72), row(.biceps, score: nil), row(.glutes, score: 40)]
        let sorted = MuscleAnalysisModel.sorted(rows, mode: .score).map(\.muscle)
        #expect(sorted == [.lats, .chest, .glutes, .biceps, .calves])
    }

    @Test func loadModeListsTheMostNeglectedFirst() {
        let rows = [row(.chest, score: 50, sets: 9), row(.calves, score: nil, sets: 0), row(.lats, score: 60, sets: 3), row(.biceps, score: nil, sets: 0)]
        let sorted = MuscleAnalysisModel.sorted(rows, mode: .load).map(\.muscle)
        #expect(sorted == [.biceps, .calves, .lats, .chest])
    }

    @Test func groupsFoldEveryMuscleIntoSixBodyGroups() {
        let report = MuscleReport(last7Days: [:], weekly: [:])
        let rows = MuscleAnalysisModel.rows(overview: nil, report: report, changes: [:])
        let groups = MuscleAnalysisModel.groups(rows, mode: .score)
        #expect(groups.map(\.bucket) == VolumeBucket.allCases)
        #expect(groups.reduce(0) { $0 + $1.members.count } == Muscle.allCases.count)
    }

    @Test func aGroupCountsItsScoredMusclesAndPutsTheStrongestFirst() {
        let rows = [row(.middleBack, score: 40), row(.traps, score: nil), row(.lats, score: 60), row(.chest, score: nil)]
        let groups = MuscleAnalysisModel.groups(rows, mode: .score)
        let back = groups.first { $0.bucket == .back }
        #expect(back?.scoredCount == 2)
        #expect(back?.members.map(\.muscle) == [.lats, .middleBack, .traps])
        #expect(groups.first { $0.bucket == .chest }?.scoredCount == 0)
    }

    /// With three scores or fewer the strongest and the weakest would be the whole list again.
    @Test func theStrongestAndTheWeakestNeedMoreThanThreeScores() {
        let three = [row(.chest, score: 70), row(.lats, score: 60), row(.biceps, score: 40), row(.calves, score: nil)]
        #expect(MuscleAnalysisModel.extremes(three) == nil)
        let ends = MuscleAnalysisModel.extremes(three + [row(.glutes, score: 30)])
        #expect(ends?.strongest.muscle == .chest && ends?.weakest.muscle == .glutes)
    }

    @Test func theHeadlineCurveKeepsTheLastDaysOnly() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let points = [120, 89, 10, 0].map { ScorePoint(date: now.addingTimeInterval(-Double($0) * 86_400), score: Double($0)) }
        #expect(MuscleAnalysisModel.lately(points, now: now).map(\.score) == [89, 10, 0])
        #expect(MuscleAnalysisModel.lately(points, now: now, days: 30).map(\.score) == [10, 0])
    }

    @Test func theLevelCardCountsMusclesByLevel() {
        let counts = MuscleLevelCard.counts([.chest: .elite, .lats: .elite, .biceps: .intermediate])
        #expect(counts[.elite] == 2 && counts[.intermediate] == 1 && counts[.beginner] == nil)
    }

    @Test func theWeightCurveRunsForwardOverHalfAYear() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let weighed = [(0, 80.0), (30, 81), (400, 95)].map { days, kg in
            MeasurementSnapshot(userId: UUID(), input: MeasurementInput(date: now.addingTimeInterval(-Double(days) * 86_400), weightKg: kg))
        }
        #expect(BodyOverviewSection.curve(weighed, now: now).map(\.y) == [81, 80])
    }

    /// Four weeks of zeros are no chart; the page names exercises, and stops doing so with the first set.
    @Test func anUntrainedMuscleIsToldApartFromATrainedOne() async throws {
        let store = try DataStore.inMemory()
        let user = UUID()
        let service = ScoreService(modelContainer: store, scoringModel: { nil })
        let model = MuscleDetailModel(
            muscle: .chest, userId: user, service: service, stats: TrainingStats(modelContainer: store),
            center: ScoreCenter(service: service, updater: nil), names: { [:] }
        ) { muscle in [InsightActions.Suggestion(id: muscle.rawValue, name: "Bench press")] }
        await model.load()
        #expect(model.isRested && model.suggestions.map(\.id) == ["chest"])

        _ = try await CatalogService(modelContainer: store).bootstrap()
        let start = Date().addingTimeInterval(-3_600)
        _ = try await SwiftDataWorkoutRepository(modelContainer: store).start(WorkoutDraft(startedAt: start, endedAt: Date(), exercises: [
            WorkoutExerciseDraft(ref: .catalog("barbell-bench-press-medium-grip"), sets: [SetInput(weightKg: 60, reps: 5, isCompleted: true)]),
        ]), userId: user)
        await model.load()
        #expect(!model.isRested && model.suggestions.isEmpty)
    }
}
