import DataKit
import DesignSystem
import Foundation
import StrengthKit
import SwiftData
import Testing

@testable import ATROX

@MainActor
@Suite struct ExerciseScoreModelTests {
    private let bench = "barbell-bench-press-medium-grip"
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeModel(
        unit: ATROX.WeightUnit = .kilograms, language: String = "en", seedHistory: Bool = true
    ) async throws -> ExerciseScoreModel {
        let container = try DataStore.inMemory()
        let user = DataFixtures.userId
        try DataFixtures.seed(container, userId: user, now: now)
        if seedHistory {
            let workouts = SwiftDataWorkoutRepository(modelContainer: container)
            for draft in TrainingFixtures.twelveWeekHistory(now: now) { try await workouts.start(draft, userId: user) }
        }
        let scoring = ScoringModel(model: try EmbeddedModelBundle.model(), version: "1.0.0")
        let service = ScoreService(
            modelContainer: container, scoringModel: { scoring }, clock: { [now] in now }, calendar: Calendar(identifier: .gregorian)
        )
        return ExerciseScoreModel(
            exerciseID: bench, userId: user, service: service, population: .gym, unit: unit,
            locale: Locale(identifier: language == "tr" ? "tr_TR" : "en_US"), languageCode: language, name: { "Bench Press" }
        )
    }

    @Test func turkishSuffixFollowsTheLastSpokenNumber() {
        let expected: [Int: String] = [
            1: "'inden", 3: "'ünden", 4: "'ünden", 5: "'inden", 6: "'sından", 9: "'undan", 20: "'sinden", 40: "'ından",
            73: "'ünden", 76: "'sından", 99: "'undan", 100: "'ünden",
        ]
        for (number, suffix) in expected { #expect(ScoreSentence.turkishPossessiveAblative(number) == suffix, "\(number)") }
    }

    @Test func loadsTheScoreSentenceAndBasis() async throws {
        let model = try await makeModel()
        await model.load()
        let percentile = try #require(model.percentile)
        #expect((1...99).contains(percentile))
        #expect(model.sentenceSuffix.isEmpty)
        #expect(model.name == "Bench Press")
        #expect(model.basisText?.contains("1RM") == true)
        #expect(model.levelName?.isEmpty == false)
        #expect(model.ladder.count > 2)
    }

    @Test func turkishGetsTheNumberSuffix() async throws {
        let model = try await makeModel(language: "tr")
        await model.load()
        let percentile = try #require(model.percentile)
        #expect(model.sentenceSuffix == ScoreSentence.turkishPossessiveAblative(percentile))
    }

    /// D36: a rough figure in tenths, never one that says less than the gym score above it.
    @Test(arguments: [(38.0, 66.0, 6 as Int?), (52, 83, 8), (38, 41, nil), (10, 19, nil), (97, 99.9, nil), (60, 99.9, 9)])
    func theGeneralPopulationIsToldInTenths(gym: Double, general: Double, expected: Int?) {
        #expect(ExerciseScoreModel.generalTenths(gym: gym, general: general) == expected)
    }

    @Test func theGeneralComparisonStandsOnlyBesideTheGymScore() async throws {
        let model = try await makeModel()
        await model.load()
        await model.select(.competitor)
        #expect(model.generalTenths == nil)
    }

    @Test func switchingTheReferenceGroupRecomputes() async throws {
        let model = try await makeModel()
        await model.load()
        let gym = try #require(model.score)
        await model.select(.competitor)
        #expect(model.population == .competitor)
        #expect(model.insight?.population == .competitor)
        #expect(try #require(model.score) < gym)
        await model.select(.general)
        #expect(model.insight?.population == .general)
        #expect(model.sentenceKey == "general")
    }

    @Test func nextLevelTargetListsRoundedUpLoads() async throws {
        let model = try await makeModel()
        await model.load()
        let target = try #require(model.target)
        #expect(target.loads.count == ScoreService.targetReps.count)
        #expect(target.minScore > Int(try #require(model.score)))
        // Rounded up to a 2.5 kg step: every text shows a multiple of 2.5.
        for (text, load) in zip(target.loads, try #require(model.insight).targetLoads) {
            let shown = Double(text.split(separator: "×").last?.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " kg",
                with: "").replacingOccurrences(of: ",", with: ".") ?? "") ?? 0
            #expect(shown >= load.weightKg - 1e-6 && shown.truncatingRemainder(dividingBy: 2.5) == 0, "\(text) vs \(load.weightKg)")
        }
    }

    /// The list runs from the heaviest level down, and "you" stands between the levels reached and those still ahead.
    @Test(arguments: [ATROX.WeightUnit.kilograms, .pounds])
    func theLevelListPutsTheUserWhereTheyBelong(unit: ATROX.WeightUnit) async throws {
        let model = try await makeModel(unit: unit)
        await model.load()
        let own = try #require(model.ladder.firstIndex { if case .you = $0 { true } else { false } })
        let current = ScoreLevel(score: try #require(model.score))
        let levels = model.ladder.compactMap { rung -> ScoreLevel? in if case .level(let level, _) = rung { level } else { nil } }
        let order = levels.compactMap { ScoreLevel.allCases.firstIndex(of: $0) }
        #expect(order == order.sorted(by: >))
        if own + 1 < model.ladder.count, case .level(let reached, _) = model.ladder[own + 1] { #expect(reached == current) }
        #expect(model.ladder.allSatisfy { rung in
            switch rung {
            case .level(_, let text), .you(let text): text.hasSuffix(unit.symbol)
            }
        })
    }

    @Test func withoutHistoryTheScreenExplainsWhy() async throws {
        let model = try await makeModel(seedHistory: false)
        await model.load()
        #expect(model.insight?.notScorable == .noData)
        #expect(model.score == nil && model.target == nil)
    }
}
