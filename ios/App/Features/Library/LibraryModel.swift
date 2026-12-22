import DataKit
import Foundation
import Observation
import SwiftData

/// State of the exercise library (P030): the catalog as light value items, the search text, filters, the favorite /
/// recent lists and the multi-select used when adding exercises to a program or workout.
@MainActor
@Observable
final class LibraryModel {
    enum LoadState: Equatable { case loading, loaded, failed }

    enum SectionKind: String { case recent, favorites, popular, all, results }

    struct Section: Identifiable, Equatable {
        let kind: SectionKind
        let items: [ExerciseListItem]
        var id: String { kind.rawValue }
    }

    static let recentShown = 8
    static let popularShown = 10
    /// Fewer than this under the filters, and "Popular" would only repeat the list below it.
    static let popularMinimum = 4

    private(set) var loadState: LoadState = .loading
    private(set) var sections: [Section] = []
    private(set) var selectionOrder: [String] = []
    /// True while the equipment filter is the automatic one derived from the user's equipment access.
    private(set) var isEquipmentSuggestion = false

    var query = "" { didSet { if query != oldValue { refresh() } } }
    var filter = ExerciseFilter() {
        didSet {
            if filter != oldValue { refresh() }
            if filter.equipment != suggestedFilter.equipment { isEquipmentSuggestion = false }
        }
    }
    /// "tr" / "en"; names and A–Z order follow it.
    var languageCode = "en" { didSet { if languageCode != oldValue { refresh() } } }

    let lists: ExerciseLists
    private let modelContainer: ModelContainer
    private let equipmentAccess: EquipmentAccess
    /// The signed-in user; nil hides custom exercises (and creating them).
    let userId: UUID?
    /// Catalog exercises only (the "similar to" picker).
    let catalogOnly: Bool
    private var items: [ExerciseListItem] = []
    private var byID: [String: ExerciseListItem] = [:]
    /// Exercises of the user's finished workouts, the latest first.
    private var trained: [String] = []

    init(
        modelContainer: ModelContainer, equipmentAccess: EquipmentAccess = .fullGym, userId: UUID? = nil,
        catalogOnly: Bool = false, lists: ExerciseLists? = nil
    ) {
        self.modelContainer = modelContainer
        self.equipmentAccess = equipmentAccess
        self.userId = userId
        self.catalogOnly = catalogOnly
        self.lists = lists ?? ExerciseLists(userId: userId)
    }

    var canCreateCustom: Bool { userId != nil && !catalogOnly }

    var suggestedFilter: ExerciseFilter { .suggested(for: equipmentAccess) }
    var hasEquipmentSuggestion: Bool { suggestedFilter.isActive }
    var totalCount: Int { items.count }
    var resultCount: Int { sections.reduce(0) { $0 + $1.items.count } }
    var availableEquipment: [String] {
        Array(Set(items.map { $0.equipment ?? ExerciseFilter.noEquipmentToken })).sorted()
    }

    func load() async {
        loadState = .loading
        do {
            // Reading ~800 rows and folding their names stays off the main thread (P098).
            let fetched = try await Self.fetchItemsOffMain(container: modelContainer, userId: userId, catalogOnly: catalogOnly)
            apply(fetched)
            await loadTrained()
            if catalogOnly {
                filter.scorableOnly = true
            } else if hasEquipmentSuggestion {
                filter = suggestedFilter
                isEquipmentSuggestion = true
            }
            loadState = .loaded
            refresh()
        } catch {
            loadState = .failed
        }
    }

    private func loadTrained() async {
        guard let userId else { return }
        let refs = (try? await SwiftDataWorkoutRepository(modelContainer: modelContainer).recentExercises(userId: userId, limit: 60)) ?? []
        trained = refs.map(ActiveWorkoutModel.id(of:))
    }

    private func apply(_ fetched: [ExerciseListItem]) {
        items = fetched
        byID = Dictionary(fetched.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func fetchItems() throws {
        apply(try Self.fetchItems(container: modelContainer, userId: userId, catalogOnly: catalogOnly))
    }

    nonisolated private static func fetchItemsOffMain(
        container: ModelContainer, userId: UUID?, catalogOnly: Bool
    ) async throws -> [ExerciseListItem] {
        try fetchItems(container: container, userId: userId, catalogOnly: catalogOnly)
    }

    nonisolated static func fetchItems(container: ModelContainer, userId: UUID?, catalogOnly: Bool) throws -> [ExerciseListItem] {
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { !$0.isArchived })
        descriptor.sortBy = [SortDescriptor(\.id)]
        var fetched = try context.fetch(descriptor).map(ExerciseListItem.init)
        if let userId, !catalogOnly {
            let own = FetchDescriptor<CustomExercise>(predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil })
            fetched += try context.fetch(own).map(ExerciseListItem.init)
        }
        return fetched
    }

    /// Re-reads the exercises after a custom exercise was created, edited or deleted; keeps query and filters.
    func reload() {
        guard loadState == .loaded else { return }
        try? fetchItems()
        let stillThere = Set(items.map(\.id))
        selectionOrder.removeAll { !stillThere.contains($0) }
        refresh()
    }

    /// A custom exercise was just created: show it (clear the search and filters that could hide it) and, in
    /// selection mode, pick it.
    func didCreateCustom(id: String, select: Bool) {
        query = ""
        clearFilters()
        reload()
        if select, byID[id] != nil, !isSelected(id) { selectionOrder.append(id) }
    }

    // MARK: Filters

    func useSuggestedEquipment() {
        filter.equipment = suggestedFilter.equipment
        isEquipmentSuggestion = hasEquipmentSuggestion
    }

    func clearFilters() {
        filter = ExerciseFilter()
        isEquipmentSuggestion = false
    }

    // MARK: Favorites

    func toggleFavorite(_ id: String) {
        lists.toggleFavorite(id)
        refresh()
    }

    // MARK: Selection

    var selectionCount: Int { selectionOrder.count }
    func isSelected(_ id: String) -> Bool { selectionOrder.contains(id) }

    func toggleSelection(_ id: String) {
        if let index = selectionOrder.firstIndex(of: id) { selectionOrder.remove(at: index) } else { selectionOrder.append(id) }
    }

    /// Records the picked exercises as recently used and returns them in the order they were tapped.
    func confirmSelection() -> [String] {
        let picked = selectionOrder
        lists.noteUsed(picked)
        selectionOrder = []
        refresh()
        return picked
    }

    // MARK: Derived lists

    func refresh() {
        guard loadState == .loaded else { return }
        let filtered = items.filter(filter.matches)
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            sections = [Section(kind: .results, items: ExerciseSearch.rank(query: query, in: filtered, used: Set(trained)))]
            return
        }
        let allowed = Set(filtered.map(\.id))
        let picked = lists.recentIDs.filter { !trained.contains($0) }
        let recentPicks = picked.filter(allowed.contains).prefix(2)
        let recent = (trained.filter(allowed.contains).prefix(Self.recentShown - recentPicks.count) + recentPicks).compactMap { byID[$0] }
        let favorites = lists.favoriteIDs.filter(allowed.contains).compactMap { byID[$0] }
            .sorted { sortKey($0) < sortKey($1) }
        let shown = Set((recent + favorites).map(\.id))
        let popular = ExerciseStaples.ids.filter { allowed.contains($0) && !shown.contains($0) }
            .prefix(Self.popularShown).compactMap { byID[$0] }
        let all = filtered.sorted { sortKey($0) < sortKey($1) }
        sections = [
            Section(kind: .recent, items: recent),
            Section(kind: .favorites, items: favorites),
            Section(kind: .popular, items: popular.count < Self.popularMinimum ? [] : popular),
            Section(kind: .all, items: all),
        ].filter { !$0.items.isEmpty }
    }

    private func sortKey(_ item: ExerciseListItem) -> String {
        SearchFolding.fold(item.name(languageCode: languageCode))
    }
}
