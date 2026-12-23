import DataKit
import Foundation

/// Someone who uses the app without an account. Their rows live only on this iPhone, under an id made here; when they
/// sign up later the rows move to the account (`AppContainer.linkGuest`).
struct Guest: Codable, Equatable, Sendable {
    var userId: UUID
    var onboardingComplete: Bool

    var user: AuthUser { AuthUser(id: userId, email: nil, isEmailConfirmed: false, onboardingComplete: onboardingComplete) }
}

/// `UserDefaults` is documented as thread-safe, hence `@unchecked`.
struct GuestStore: @unchecked Sendable {
    static let key = "guest.session"
    private let defaults: UserDefaults

    init(defaults: UserDefaults) { self.defaults = defaults }

    /// Remembers nothing beyond this run (tests, previews).
    static var temporary: GuestStore { GuestStore(defaults: UserDefaults(suiteName: "guest-\(UUID().uuidString)") ?? .standard) }

    /// The unfinished setups of guests and accounts, next to the other settings that move along.
    var drafts: UserDefaultsOnboardingDraftStore { UserDefaultsOnboardingDraftStore(defaults: defaults) }

    func load() -> Guest? { defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Guest.self, from: $0) } }

    func save(_ guest: Guest?) {
        guard let guest, let data = try? JSONEncoder().encode(guest) else { return defaults.removeObject(forKey: Self.key) }
        defaults.set(data, forKey: Self.key)
    }

    /// Small per-user settings (active program, weekly plan, favourites, food answers …) are stored under keys that end
    /// in the user's id. They follow the rows to the account; what the account already has here wins.
    func moveSettings(from guest: UUID, to user: UUID) {
        copySettings(from: guest, to: user)
        removeSettings(of: guest)
    }

    /// The first half of the move. Returns the keys it wrote, to take them back if the rows cannot follow.
    @discardableResult
    func copySettings(from guest: UUID, to user: UUID) -> [String] {
        defaults.dictionaryRepresentation().compactMap { key, value in
            guard key.contains(guest.uuidString) else { return nil }
            let target = key.replacingOccurrences(of: guest.uuidString, with: user.uuidString)
            guard defaults.object(forKey: target) == nil else { return nil }
            defaults.set(value, forKey: target)
            return target
        }
    }

    func remove(_ keys: [String]) { keys.forEach(defaults.removeObject) }

    /// Exercises whose records wait for the account's own workouts (`AppContainer.recalculateAfterMerge`).
    func remember(_ refs: Set<ExerciseRef>, of user: UUID) {
        let key = "records.stale.\(user.uuidString)"
        guard !refs.isEmpty else { return defaults.removeObject(forKey: key) }
        defaults.set(refs.map { ref in
            switch ref {
            case .catalog(let id): "c:\(id)"
            case .custom(let id): "o:\(id.uuidString)"
            }
        }, forKey: key)
    }

    func stale(of user: UUID) -> Set<ExerciseRef> {
        Set((defaults.stringArray(forKey: "records.stale.\(user.uuidString)") ?? []).compactMap { text in
            let id = String(text.dropFirst(2))
            return text.hasPrefix("c:") ? .catalog(id) : UUID(uuidString: id).map(ExerciseRef.custom)
        })
    }

    func removeSettings(of guest: UUID) {
        for key in defaults.dictionaryRepresentation().keys where key.contains(guest.uuidString) { defaults.removeObject(forKey: key) }
    }
}

/// A guest stays in until their rows have a new owner, whatever the server's session says meanwhile: a sign-in cut short
/// must not leave an account open in front of rows that belong to the guest.
struct GuestSessionService: SessionService {
    let base: any SessionService
    let store: GuestStore

    func restoreSession() async throws -> SessionStatus {
        if let guest = store.load() { return .signedIn(onboardingComplete: guest.onboardingComplete) }
        return try await base.restoreSession()
    }

    func updates() -> AsyncStream<SessionStatus> {
        let upstream = base.updates()
        return AsyncStream { [store] continuation in
            let task = Task {
                for await status in upstream where store.load() == nil { continuation.yield(status) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func signOut() async {
        store.save(nil)
        await base.signOut()
    }

    func markOnboardingComplete() async {
        if var guest = store.load() {
            guest.onboardingComplete = true
            store.save(guest)
        } else {
            await base.markOnboardingComplete()
        }
    }
}
