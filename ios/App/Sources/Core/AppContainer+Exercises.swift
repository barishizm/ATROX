import DataKit
import Foundation
import SwiftData

extension AppContainer {
    /// Reads the catalog while the first screen is still being put together: every tab asks for it.
    func warmCatalog() {
        guard let modelContainer else { return }
        let cache = catalogCache
        Task.detached(priority: .userInitiated) { _ = cache.entries(in: modelContainer) }
    }

    /// Whether an exercise is held for a time (plank); nothing is while timed sets are off.
    func timedExercises(in modelContainer: ModelContainer) -> @Sendable (ExerciseRef) -> Bool {
        guard TimedSets.isOn else { return { _ in false } }
        let ids = Set(catalogCache.entries(in: modelContainer).filter(\.item.isTimed).map(\.item.id))
        return { ref in
            if case .catalog(let id) = ref { return ids.contains(id) }
            return false
        }
    }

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
