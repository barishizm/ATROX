import DataKit
import Foundation
import Observation

/// Insight list state of the Analysis tab (P069): what is true now, and the history of dismissed or past insights.
@MainActor
@Observable
final class InsightsModel {
    private(set) var current: [InsightItem] = []
    private(set) var history: [InsightItem] = []

    let context: HistoryContext
    @ObservationIgnored private let service: InsightService
    @ObservationIgnored private let scores: ScoreService
    /// The photographs of the exercises, by id.
    @ObservationIgnored private let loadThumbnails: () async -> [String: String]

    init(context: HistoryContext, service: InsightService, scores: ScoreService, loadThumbnails: @escaping () async -> [String: String]) {
        self.context = context
        self.service = service
        self.scores = scores
        self.loadThumbnails = loadThumbnails
    }

    func load() async {
        let names = await context.loadNames()
        let userId = context.userId, locale = context.locale
        let found = await service.refresh(userId: userId)
        var evidence = InsightEvidence(thumbnails: await loadThumbnails())
        if case .ready(let overview) = await scores.overview(userId: userId) { evidence.overview = overview }
        // How the lift went is the picture of a plateau.
        for id in found.filter({ $0.kind == .plateau }).compactMap(\.payload.subjects.first) {
            evidence.curves[id] = await scores.estimates(userId: userId, exerciseId: id, weeks: 12)
        }
        // Both lists at once: the page comes whole.
        let past = await service.history(userId: userId)
        current = found.map { InsightPresenter.item(for: $0, names: names, locale: locale, evidence: evidence) }
        history = past.map { InsightPresenter.item(for: $0, names: names, locale: locale, evidence: evidence) }
    }

    func dismiss(_ item: InsightItem) async {
        await service.dismiss(id: item.id)
        current.removeAll { $0.id == item.id }
        await load()
    }
}
