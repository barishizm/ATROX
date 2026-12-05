import Foundation

/// The server's recipe and food changes, cached in one JSON file so they work offline and are merged over the bundled
/// recipes. Refreshing only asks for rows changed since the newest one already held.
public actor ContentStore {
    private struct Snapshot: Codable {
        var recipes: [RecipeRow] = []
        var foods: [CuratedFood] = []
    }

    private let remote: any ContentRemote
    private let fileURL: URL?
    private var snapshot = Snapshot()
    private var loaded = false

    public init(remote: any ContentRemote, fileURL: URL?) {
        self.remote = remote
        self.fileURL = fileURL
    }

    /// Asks the server for what changed; failures keep what is cached.
    @discardableResult
    public func refresh() async -> Bool {
        loadIfNeeded()
        do {
            let recipes = try await remote.recipeChanges(since: snapshot.recipes.map(\.updatedAt).max())
            let foods = try await remote.foodChanges(since: snapshot.foods.compactMap(\.updatedAt).max())
            for row in recipes { snapshot.recipes.removeAll { $0.id == row.id }; snapshot.recipes.append(row) }
            for food in foods { snapshot.foods.removeAll { $0.id == food.id }; snapshot.foods.append(food) }
            save()
            return !recipes.isEmpty || !foods.isEmpty
        } catch {
            return false
        }
    }

    public func recipeRows() -> [RecipeRow] {
        loadIfNeeded()
        return snapshot.recipes
    }

    public func merged(bundled: [Recipe]) -> [Recipe] {
        RecipeMerge.merge(bundled: bundled, remote: recipeRows())
    }

    /// Live (not deleted) curated foods that correct one of the app's common foods, by common id.
    public func commonFoodOverrides() -> [String: CuratedFood] {
        loadIfNeeded()
        return Dictionary(
            snapshot.foods.compactMap { food in food.isDeleted ? nil : food.commonId.map { ($0, food) } },
            uniquingKeysWith: { _, new in new }
        )
    }

    /// A curated product for `barcode`: asks the server (new corrections show at once), else the cache.
    public func packagedFood(barcode: String) async -> PackagedFood? {
        loadIfNeeded()
        do {
            guard let live = try await remote.food(barcode: barcode) else { return nil }
            snapshot.foods.removeAll { $0.id == live.id }
            snapshot.foods.append(live)
            save()
            return live.packaged
        } catch {
            return snapshot.foods.first { $0.barcode == barcode }?.packaged
        }
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let fileURL, let data = try? Data(contentsOf: fileURL), let value = try? JSONDecoder().decode(Snapshot.self, from: data)
        else { return }
        snapshot = value
    }

    private func save() {
        guard let fileURL, let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
