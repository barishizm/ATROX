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
