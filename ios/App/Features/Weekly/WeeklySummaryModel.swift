import DataKit
import Foundation
import Observation

/// The weekly summary screen (P070): the current week and the weeks before it, newest first.
@MainActor
@Observable
final class WeeklySummaryModel {
    struct Week: Identifiable, Equatable {
        let summary: WeeklySummary
        let title: String
        let isCurrent: Bool
        let cards: [WeeklyCard]

        var id: Int { summary.id }
    }

    static let weekCount = 8

    private(set) var weeks: [Week] = []
    private(set) var isLoading = true
    var selectedId: Int?

    /// Exercise id → name in the app language.
    private(set) var names: [String: String] = [:]
    private(set) var insight: InsightItem?
    private(set) var hasTrained = true
    private(set) var coach = CoachCardState.hidden

    @ObservationIgnored let context: HistoryContext
    @ObservationIgnored private let stats: TrainingStats
    @ObservationIgnored private let scores: ScoreService
    @ObservationIgnored private let insights: InsightService
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let comments: CoachCommentProvider?
    @ObservationIgnored private var commentRequested = false

    init(
        context: HistoryContext, stats: TrainingStats, scores: ScoreService, insights: InsightService, calendar: Calendar = .current,
        comments: CoachCommentProvider? = nil
    ) {
        self.comments = comments
        self.context = context
        self.stats = stats
        self.scores = scores
        self.insights = insights
        self.calendar = calendar
    }

    var selected: Week? { weeks.first { $0.id == selectedId } ?? weeks.first }

    /// The week `offset` places further back than the one shown; nil where the pages end.
    func week(back offset: Int) -> Week? {
        guard let index = weeks.firstIndex(where: { $0.id == selected?.id }), weeks.indices.contains(index + offset) else { return nil }
        return weeks[index + offset]
    }

    /// The overall score at the end of `week`: a week without a new one keeps the score before it.
    func score(of week: Week) -> Double? {
        weeks.lazy.filter { $0.id <= week.id }.compactMap(\.summary.overallScore).first
    }

    /// The overall score week by week up to `week`, oldest first.
    func scores(until week: Week) -> [(week: Int, score: Double)] {
        weeks.reversed().filter { $0.id <= week.id }.compactMap { past in past.summary.overallScore.map { (past.id, $0) } }
    }

    func load() async {
        let names = await context.loadNames()
        self.names = names
        let population = await scores.preferredPopulation(userId: context.userId)
        let summaries = await stats.weeklySummaries(userId: context.userId, population: population, count: Self.weekCount)
        let insight = await insights.current(userId: context.userId).first
            .map { InsightPresenter.item(for: $0, names: names, locale: context.locale) }
        self.insight = insight
        // A failed read keeps the charts of someone who has trained before.
        hasTrained = (try? await context.workouts.finishedWorkouts(userId: context.userId, before: nil, limit: 1).isEmpty == false) ?? true
        weeks = summaries.enumerated().map { index, summary in
            Week(
                summary: summary, title: WeeklySummaryPresenter.rangeTitle(summary.period, locale: context.locale, calendar: calendar),
                isCurrent: index == 0,
                cards: WeeklySummaryPresenter.cards(for: summary, names: names, locale: context.locale, insight: index == 0 ? insight : nil)
            )
        }
        if selectedId == nil || !weeks.contains(where: { $0.id == selectedId }) {
            // Early in a week without a workout yet, the week just finished is the one worth reading.
            let opening = weeks.first.map { $0.summary.isEmpty } == true && weeks.dropFirst().first.map { $0.summary.isEmpty } == false
            selectedId = opening ? weeks[1].id : weeks.first?.id
        }
        isLoading = false
        await loadComment()
    }

    // MARK: Coach comment (P083)

    /// The current week's comment, once: a skeleton card while it is written, the text when it arrives, nothing if it
    /// fails or is not available (no consent, switched off, not Pro).
    private func loadComment() async {
        guard !commentRequested, let comments, let current = weeks.first, !current.summary.isEmpty,
              await comments.mightCommentOnWeek() else { return }
        commentRequested = true
        setCoachCard(.loading)
        let language = context.locale.language.languageCode?.identifier == "tr" ? "tr" : "en"
        let digest = CoachDigestBuilder.weekly(current.summary, names: names)
        if let written = await comments.weeklyComment(digest, language: language) {
            setCoachCard(.text(written.text))
        } else {
            setCoachCard(.hidden)
        }
    }

    private func setCoachCard(_ state: CoachCardState) {
        coach = state
        guard let current = weeks.first else { return }
        weeks[0] = Week(
            summary: current.summary, title: current.title, isCurrent: true,
            cards: WeeklySummaryPresenter.cards(for: current.summary, names: names, locale: context.locale, insight: insight, coach: state)
        )
    }
}
