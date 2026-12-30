import DataKit
import Foundation
import Observation
import StrengthKit

/// UI-facing score state (P064): the current overview of the preferred reference group, the bodyweight reminder and
/// the one-time model-change notice. The work happens in `ScoreService`; this only mirrors results for SwiftUI.
@MainActor
@Observable
final class ScoreCenter {
    private(set) var overview: ScoreOverview?
    private(set) var unavailable: ScoreUnavailable?
    private(set) var bodyweight: BodyweightStatus?
    private(set) var modelChange: ModelUpdater.Change?
    /// Goes up when new scores, and the snapshots behind the trends, are written.
    private(set) var revision = 0

    let service: ScoreService
    @ObservationIgnored private let updater: ModelUpdater?
    /// Whether all of the user's workouts are on this device; until then nothing of the past is worked out again.
    @ObservationIgnored private let isRestored: @MainActor () async -> Bool

    init(service: ScoreService, updater: ModelUpdater?, isRestored: @escaping @MainActor () async -> Bool = { true }) {
        self.service = service
        self.updater = updater
        self.isRestored = isRestored
    }

    /// "Update your weight" is offered once the newest weigh-in is older than 60 days.
    var showsBodyweightReminder: Bool { bodyweight?.isStale == true }

    /// First start for a user: backfill weekly snapshots, then compute everything.
    func start(userId: UUID) async {
        await service.backfillIfNeeded(userId: userId)
        await rescoreOlderModels(userId: userId)
        apply(await service.recalculate(userId: userId, trigger: .everything))
        // Not waited for: the first page shows none of it, and the model check can be busy with its files for a while.
        Task { await refreshSideState(userId: userId) }
    }

    /// After a local change: recomputes only what changed (nothing when nothing score-relevant did).
    func refresh(userId: UUID) async {
        if let outcome = await service.refresh(userId: userId) {
            apply(outcome)
            revision += 1
        }
        await refreshSideState(userId: userId)
    }

    /// Brings the score over time onto the ruler of the model in use, so a new model does not read as progress.
    func rescoreOlderModels(userId: UUID) async {
        guard await isRestored(), await service.rescoreHistoryOfOlderModels(userId: userId) else { return }
        revision += 1
    }

    func acknowledgeModelChange() {
        modelChange = nil
        Task { await updater?.acknowledgeChange() }
    }

    private func apply(_ outcome: ScoreOutcome) {
        switch outcome {
        case .ready(let value):
            overview = value
            unavailable = nil
        case .unavailable(let reason):
            unavailable = reason
        }
    }

    private func refreshSideState(userId: UUID) async {
        bodyweight = await service.bodyweight(userId: userId)
        modelChange = await updater?.pendingChange()
    }
}
