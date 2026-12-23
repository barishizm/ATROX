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

    @Test func groupSetsAreSummedAndScoresStayPerMuscle() {
        let rows = [
            row(.lats, score: 60, sets: 4), row(.middleBack, score: 40, sets: 2), row(.traps, score: nil, sets: 1.5),
            row(.chest, score: nil, sets: 0),
        ]
        let groups = MuscleAnalysisModel.groups(rows, mode: .score)
        let back = groups.first { $0.bucket == .back }
        #expect(back?.sets == 7.5)
        #expect(back?.scoredCount == 2)
        #expect(back?.members.map(\.muscle) == [.lats, .middleBack, .traps])
        #expect(groups.first { $0.bucket == .chest }?.sets == 0)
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
