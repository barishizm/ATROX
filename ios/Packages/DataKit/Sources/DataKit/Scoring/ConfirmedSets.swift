import Foundation

/// Sets the user said are right ("Did you enter this correctly?" → yes). The score takes their jump at once instead of
/// waiting for a second day at that level. Kept on this device: a changed set has to be confirmed again, and without the
/// list the score only waits for the repetition.
public struct ConfirmedSets: Sendable, Equatable {
    private var keys: Set<String> = []

    public init() {}

    public init(userId: UUID, defaults: UserDefaults) {
        keys = Set(defaults.stringArray(forKey: Self.key(userId)) ?? [])
    }

    public func contains(_ id: UUID, weightKg: Double, reps: Int) -> Bool {
        !keys.isEmpty && keys.contains(Self.entry(id, weightKg: weightKg, reps: reps))
    }

    public static func insert(_ id: UUID, weightKg: Double, reps: Int, userId: UUID, defaults: UserDefaults) {
        var list = defaults.stringArray(forKey: key(userId)) ?? []
        let entry = entry(id, weightKg: weightKg, reps: reps)
        guard !list.contains(entry) else { return }
        list.append(entry)
        defaults.set(list, forKey: key(userId))
    }

    private static func key(_ userId: UUID) -> String { "score.confirmed.\(userId.uuidString)" }
    private static func entry(_ id: UUID, weightKg: Double, reps: Int) -> String { "\(id.uuidString)|\(weightKg)|\(reps)" }
}
