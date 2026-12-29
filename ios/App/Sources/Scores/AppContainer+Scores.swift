import DataKit
import DesignSystem
import Foundation
import StrengthKit
import SwiftData

/// Score orchestration wiring of the composition root (P064).
extension AppContainer {
    /// Every local save (a finished workout, an edited set, a new weigh-in, a changed profile or reference group)
    /// asks for a debounced score refresh; `ScoreService.refresh` does nothing when no score input changed.
    func scoresMayHaveChanged() {
        guard scoreService != nil else { return }
        // Every set edit of a workout in progress is a save; the score chain (refresh, notification text, widgets,
        // Today model) runs once when the workout finishes instead.
        if workoutSession?.phase == .active { return }
        scoreRefreshTask?.cancel()
        scoreRefreshTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await self?.refreshScores()
        }
    }

    func refreshScores() async {
        guard let center = await scoreCenter(), let user = await currentUser() else { return }
        await center.refresh(userId: user.id)
        await rescheduleWeeklySummary()
        await rescheduleTrainingReminders()
        await refreshWidgets()
    }

    /// The score state of the signed-in user; the first call per user backfills history and computes everything.
    func scoreCenter() async -> ScoreCenter? {
        guard let service = scoreService, let user = await currentUser() else { return nil }
        if let existing = scoreCenterState, existing.userId == user.id {
            // Whoever asks during the first calculation waits for it: a page built on nothing would say "not scored".
            await existing.start.value
            return existing.center
        }
        let center = ScoreCenter(service: service, updater: modelUpdater, isRestored: { [weak self] in
            guard let self, !self.isGuest, let sync = self.sync else { return true }
            #if DEBUG
            // Pretending to be signed in: there is no server whose workouts could be missing.
            if user.id == (self.debugUser ?? self.debugSessionStore?.load()?.user)?.id { return true }
            #endif
            if await sync.hasRestored(userId: user.id) { return true }
            return await sync.hasEverything
        })
        let start = Task { await center.start(userId: user.id) }
        scoreCenterState = (user.id, center, start)
        await start.value
        return center
    }

    /// Launch / foreground / sign-in: makes sure scores exist and are current (also picks up a new model version).
    func prepareScores() async {
        guard let center = await scoreCenter(), let user = await currentUser() else { return }
        await center.rescoreOlderModels(userId: user.id)
        await center.refresh(userId: user.id)
    }

    func resetScores() async {
        scoreRefreshTask?.cancel()
        scoreCenterState = nil
        insightServiceState = nil
        await scoreService?.reset()
    }

    /// Muscle heat map and list of the Analysis tab (P066); nil without a user or local store.
    func makeMuscleAnalysisModel() async -> MuscleAnalysisModel? {
        guard let modelContainer, let center = await scoreCenter(), let user = await currentUser() else { return nil }
        return MuscleAnalysisModel(userId: user.id, center: center, stats: TrainingStats(modelContainer: modelContainer))
    }

    /// Progress charts of the Analysis tab (P068); nil without a user or local store.
    func makeProgressModel() async -> ProgressModel? {
        guard let modelContainer, let center = await scoreCenter(), let context = await makeHistoryContext() else { return nil }
        return ProgressModel(context: context, center: center, stats: TrainingStats(modelContainer: modelContainer))
    }

    func makeMuscleDetailModel(muscle: Muscle) async -> MuscleDetailModel? {
        guard let modelContainer, let service = scoreService, let center = await scoreCenter(),
              let context = await makeHistoryContext() else { return nil }
        return MuscleDetailModel(
            muscle: muscle, userId: context.userId, service: service, stats: TrainingStats(modelContainer: modelContainer),
            center: center, names: context.loadNames,
            suggest: { [weak self] muscle in
                await self?.insightSuggestions(muscles: [muscle.rawValue], limit: 3) ?? []
            }
        )
    }

    static func makeScoreService(
        store: ModelContainer?, updater: ModelUpdater?, appVersion: String
    ) -> ScoreService? {
        guard let store else { return nil }
        let provider = ScoringModelProvider(updater: updater, appVersion: appVersion)
        return ScoreService(
            modelContainer: store, scoringModel: { await provider.current() }, confirmedSets: { ConfirmedSets(userId: $0, defaults: .device) }
        )
    }
}
