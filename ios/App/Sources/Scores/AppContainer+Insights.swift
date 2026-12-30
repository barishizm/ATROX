import DataKit
import Foundation
import SwiftData

/// Insight wiring of the composition root (P069).
extension AppContainer {
    /// The insight service of the signed-in user's store; created on first use. nil without a local store.
    func insightService() -> InsightService? {
        if let insightServiceState { return insightServiceState }
        guard let modelContainer, let scoreService else { return nil }
        let service = InsightService(
            modelContainer: modelContainer, scores: scoreService, stats: TrainingStats(modelContainer: modelContainer)
        )
        insightServiceState = service
        return service
    }

    func makeInsightsModel() async -> InsightsModel? {
        guard let service = insightService(), let scoreService, let context = await makeHistoryContext() else { return nil }
        _ = await scoreCenter()
        return InsightsModel(context: context, service: service, scores: scoreService) { [modelContainer] in
            guard let modelContainer else { return [:] }
            let exercises = (try? ModelContext(modelContainer).fetch(FetchDescriptor<Exercise>())) ?? []
            return Dictionary(exercises.map(ExerciseListItem.init).compactMap { item in item.thumbnailName.map { (item.id, $0) } }) { first, _ in first }
        }
    }

    /// What all training adds up to, for the profile.
    func trainingTotals() async -> TrainingTotals? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        return await TrainingStats(modelContainer: modelContainer).totals(userId: user.id)
    }

    /// The finding the coach is asked about first. Only what was found before: the coach's page does not wait for a new look at
    /// all training. An old weigh-in is no question for a coach.
    func topicForCoach() async -> InsightItem? {
        guard let service = insightService(), let context = await makeHistoryContext(),
              let found = await service.current(userId: context.userId).first(where: { $0.kind != .bodyweightStale }) else { return nil }
        return InsightPresenter.item(for: found, names: await context.loadNames(), locale: context.locale)
    }

    /// Catalog exercises that train `muscles` (named in the app language), for "Add a ... exercise".
    func insightSuggestions(muscles: [String], limit: Int = 4) async -> [InsightActions.Suggestion] {
        guard let modelContainer else { return [] }
        let languageCode = language.effectiveLocale().language.languageCode?.identifier == "tr" ? "tr" : "en"
        let items = ((try? ModelContext(modelContainer).fetch(FetchDescriptor<Exercise>())) ?? []).filter { !$0.isArchived }.map(ExerciseListItem.init)
        return InsightSuggestions.pick(from: items, muscles: muscles, limit: limit, languageCode: languageCode)
            .map { InsightActions.Suggestion(id: $0.id, name: $0.name(languageCode: languageCode), thumbnail: $0.thumbnailName) }
    }
}
