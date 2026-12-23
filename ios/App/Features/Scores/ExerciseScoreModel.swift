import DataKit
import DesignSystem
import Foundation
import Observation
import StrengthKit

/// Percent sentence helpers. Turkish attaches the ablative case to the spoken number ("%73'ünden"), which depends on
/// its last word, so the suffix is computed instead of translated.
enum ScoreSentence {
    /// Suffix (with apostrophe) of "<n>'den/dan/…" in the possessive form used after "%": "%73'ünden", "%40'ından".
    static func turkishPossessiveAblative(_ number: Int) -> String {
        let units: [Int: String] = [
            1: "'inden", 2: "'sinden", 3: "'ünden", 4: "'ünden", 5: "'inden", 6: "'sından", 7: "'sinden", 8: "'inden", 9: "'undan",
        ]
        let tens: [Int: String] = [
            1: "'undan", 2: "'sinden", 3: "'undan", 4: "'ından", 5: "'sinden", 6: "'ından", 7: "'inden", 8: "'inden", 9: "'ından",
        ]
        let value = min(max(number, 0), 100)
        if value == 100 { return "'ünden" }
        if value == 0 { return "'dan" }
        if value % 10 != 0 { return units[value % 10] ?? "'inden" }
        return tens[value / 10] ?? "'inden"
    }
}

/// State of the exercise score screen (P065) for one exercise and one reference group at a time.
@MainActor
@Observable
final class ExerciseScoreModel {
    enum State: Equatable {
        case loading
        case ready(ExerciseInsight)
        case unavailable(ScoreUnavailable)
        case failed
    }

    /// One line of the level list.
    enum Rung: Identifiable, Equatable {
        /// The estimated 1RM a level starts at.
        case level(ScoreLevel, String)
        /// The user's own estimate.
        case you(String)

        var id: String {
            switch self {
            case .level(let level, _): level.localizationKey
            case .you: "you"
            }
        }
    }

    struct Target: Equatable {
        let level: ScoreLevel
        let minScore: Int
        let e1rmText: String
        let gapText: String
        /// "5 × 82,5 kg" per offered rep count; loads are rounded UP to the next loadable step.
        let loads: [String]
    }

    let exerciseID: String
    let userId: UUID
    let unit: WeightUnit
    let locale: Locale
    let languageCode: String
    private(set) var state: State = .loading
    private(set) var name = ""
    /// Of ten people of the same sex, age and weight, trained or not, how many the lift beats. Only beside the gym score.
    private(set) var generalTenths: Int?
    var population: ReferencePopulation
    @ObservationIgnored private let service: ScoreService
    @ObservationIgnored private let nameProvider: @Sendable () async -> String

    init(
        exerciseID: String, userId: UUID, service: ScoreService, population: ReferencePopulation, unit: WeightUnit, locale: Locale,
        languageCode: String, name: @escaping @Sendable () async -> String = { "" }
    ) {
        self.exerciseID = exerciseID
        self.userId = userId
        self.service = service
        self.population = population
        self.unit = unit
        self.locale = locale
        self.languageCode = languageCode
        self.nameProvider = name
    }

    // MARK: Loading

    func load() async {
        name = await nameProvider()
        await reload()
    }

    /// Group switcher: recomputes straight from the history, nothing is stored.
    func select(_ group: ReferencePopulation) async {
        guard group != population else { return }
        population = group
        AppAnalytics.shared.send(.referenceGroupChanged(group: Self.analyticsGroup(group)))
        await reload()
    }

    private static func analyticsGroup(_ group: ReferencePopulation) -> AnalyticsEvent.ReferenceGroup {
        switch group {
        case .gym: .gym
        case .general: .general
        case .competitor: .competitor
        }
    }

    private func reload() async {
        guard let insight = await service.insight(userId: userId, exerciseId: exerciseID, population: population) else {
            switch await service.overview(userId: userId, population: population) {
            case .unavailable(let reason): state = .unavailable(reason)
            case .ready: state = .failed
            }
            return
        }
        generalTenths = await loadGeneralTenths(gym: insight.evaluation?.score.score)
        state = .ready(insight)
        AppAnalytics.shared.send(.firstScoreViewed)
    }

    /// The regular lifters of the gym scale are a strong group, so a sound lift can read as a low number. The general
    /// population is known only roughly (docs/03-ML-MODEL.md §5.3): in tenths, and only when it says something new.
    static func generalTenths(gym: Double, general: Double) -> Int? {
        let tenths = min(Int((general / 10).rounded(.down)), 9)
        return tenths >= 2 && Double(tenths * 10) >= gym + 5 ? tenths : nil
    }

    private func loadGeneralTenths(gym: Double?) async -> Int? {
        guard population == .gym, let gym,
              let general = await service.evaluation(userId: userId, exerciseId: exerciseID, population: .general)?.score.score
        else { return nil }
        return Self.generalTenths(gym: gym, general: general)
    }

    // MARK: Derived values

    var insight: ExerciseInsight? {
        if case .ready(let insight) = state { return insight }
        return nil
    }

    var score: Double? { insight?.evaluation?.score.score }

    /// Whole percent beaten, 1…99.
    var percentile: Int? { score.map { min(max(Int($0.rounded()), 1), 99) } }

    var levelName: String? {
        score.map { ScoreLevel(score: $0).localizedName(locale: locale) }
    }

    /// Turkish suffix of the sentence's number; empty in English.
    var sentenceSuffix: String {
        guard languageCode == "tr", let percentile else { return "" }
        return ScoreSentence.turkishPossessiveAblative(percentile)
    }

    var sentenceKey: String {
        switch population {
        case .gym: "gym"
        case .general: "general"
        case .competitor: "competitor"
        }
    }

    func weightText(_ kg: Double) -> String { WeightFormat.string(kilograms: kg, unit: unit, locale: locale) }

    /// Every level's starting weight, heaviest first, and the user's estimate in its place among them. Empty when the
    /// exercise is not scored by weight.
    var ladder: [Rung] {
        guard let insight, let own = insight.evaluation?.strength.e1rmKg else { return [] }
        let levels = (insight.distribution?.levels ?? []).compactMap { marker in
            ScoreLevel.allCases.first { $0.localizationKey.hasSuffix(".\(marker.key)") }.map { ($0, marker.e1rmKg) }
        }
        guard !levels.isEmpty else { return [] }
        let above = levels.filter { $0.1 > own }.reversed(), below = levels.filter { $0.1 <= own }.reversed()
        return above.map { .level($0.0, weightText($0.1)) } + [.you(weightText(own))] + below.map { .level($0.0, weightText($0.1)) }
    }

    var target: Target? {
        guard let insight, let next = insight.nextTarget else { return nil }
        let level = ScoreLevel.allCases.first { $0.localizationKey.hasSuffix(".\(next.level)") } ?? ScoreLevel(score: next.minScore)
        return Target(
            level: level, minScore: Int(next.minScore.rounded()), e1rmText: weightText(next.e1rmKg), gapText: weightText(next.gapKg),
            loads: insight.targetLoads.map { "\($0.reps) × \(weightText(PlateRounding.up(kilograms: $0.weightKg, unit: unit)))" }
        )
    }

    /// "80 kg × 6 · est. 1RM 94 kg · 12 Nov" of the set that decides the score.
    var basisText: String? {
        guard let basis = insight?.evaluation?.basis else { return nil }
        let date = ScoreCalculator.date(ofDay: basis.day).formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
        let estimate = LocalizedText.string("scorescreen.basis.e1rm %@", locale: locale, weightText(basis.e1rmKg))
        return "\(weightText(basis.weightKg)) × \(basis.reps) · \(estimate) · \(date)"
    }

    var confidence: ScoreConfidence? { insight?.evaluation?.score.confidence }
    var reasons: [ConfidenceReason] { insight?.reasons ?? [] }
    var isMachine: Bool { insight?.evaluation?.score.isMachine ?? false }
}
