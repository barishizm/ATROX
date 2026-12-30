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

    /// The days of the last year with a workout and with food, for the profile.
    func activeDays(now: Date = Date()) async -> ActiveDays? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        let calendar = Calendar.current, today = calendar.startOfDay(for: now)
        // The dots begin with the week a year ago.
        guard let from = calendar.date(byAdding: .day, value: -7 * 54, to: today),
              let to = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        async let workouts = TrainingStats(modelContainer: modelContainer).workoutCalendar(userId: user.id)
        async let food = SwiftDataNutritionRepository(modelContainer: modelContainer).eatenDates(userId: user.id, from: from, to: to)
        return ActiveDays(workouts: await workouts, food: (try? await food) ?? [], now: now, calendar: calendar)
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
