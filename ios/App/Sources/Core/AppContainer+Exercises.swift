import DataKit
import Foundation

extension AppContainer {
    /// Every exercise by id, for screens that show its picture or choose a photograph by its muscles.
    func exerciseItems() async -> [String: ExerciseListItem] {
        guard let modelContainer else { return [:] }
        await ThumbnailLoader.shared.configure(storageBaseURL: exerciseImageBaseURL)
        let cache = catalogCache
        return await Task.detached(priority: .userInitiated) {
            Dictionary(cache.entries(in: modelContainer).map { ($0.item.id, $0.item) }, uniquingKeysWith: { first, _ in first })
        }.value
    }
}

extension AppContainer {
    /// The photograph every program day wears, by the day's id: the same one on its program, in the history and on the summary.
    func dayPictures(items: [String: ExerciseListItem]) async -> [UUID: TrainingArt] {
        guard let modelContainer, let user = await currentUser() else { return [:] }
        let routines = (try? await SwiftDataRoutineRepository(modelContainer: modelContainer).all(userId: user.id)) ?? []
        return TrainingArt.assign(routines, items: items)
    }
}
