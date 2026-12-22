import Foundation
import Observation

/// The user's favorite and recently picked exercises (P030), on the device in `UserDefaults`, one pair of lists per
/// account. What was trained recently comes from the workout history; the picks here add what went into a program.
@MainActor
@Observable
public final class ExerciseLists {
    public static let recentLimit = 20
    static let favoritesKey = "exercise.favorites.v1"
    static let recentsKey = "exercise.recents.v1"

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let suffix: String
    /// Insertion order, oldest first.
    public private(set) var favoriteIDs: [String]
    /// Most recent first.
    public private(set) var recentIDs: [String]

    public init(userId: UUID? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        suffix = userId.map { ".\($0.uuidString)" } ?? ""
        if userId != nil { Self.adoptSharedLists(suffix: suffix, defaults: defaults) }
        favoriteIDs = defaults.stringArray(forKey: Self.favoritesKey + suffix) ?? []
        recentIDs = defaults.stringArray(forKey: Self.recentsKey + suffix) ?? []
    }

    /// Earlier versions kept one pair of lists for the whole device; they go to the first account that opens the library.
    private static func adoptSharedLists(suffix: String, defaults: UserDefaults) {
        for key in [favoritesKey, recentsKey] {
            guard let shared = defaults.stringArray(forKey: key) else { continue }
            if defaults.object(forKey: key + suffix) == nil { defaults.set(shared, forKey: key + suffix) }
            defaults.removeObject(forKey: key)
        }
    }

    public func isFavorite(_ id: String) -> Bool { favoriteIDs.contains(id) }

    public func toggleFavorite(_ id: String) {
        if let index = favoriteIDs.firstIndex(of: id) { favoriteIDs.remove(at: index) } else { favoriteIDs.append(id) }
        defaults.set(favoriteIDs, forKey: Self.favoritesKey + suffix)
    }

    /// Marks exercises as just used (e.g. added to a workout); the last id ends up first.
    public func noteUsed(_ ids: [String]) {
        for id in ids {
            recentIDs.removeAll { $0 == id }
            recentIDs.insert(id, at: 0)
        }
        if recentIDs.count > Self.recentLimit { recentIDs.removeLast(recentIDs.count - Self.recentLimit) }
        defaults.set(recentIDs, forKey: Self.recentsKey + suffix)
    }
}
