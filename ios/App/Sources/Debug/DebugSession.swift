#if DEBUG
import DataKit
import Foundation

/// Keeps the "pretend signed in" developer session across launches (compiled out of Staging/Release).
/// The debug user has no backend session, so without this every relaunch dropped back to the welcome screen.
struct DebugSessionStore: Sendable {
    struct Saved: Codable, Equatable, Sendable {
        var userId: UUID
        var onboardingComplete: Bool

        var user: AuthUser {
            AuthUser(id: userId, email: "debug@atrox.local", isEmailConfirmed: true, onboardingComplete: onboardingComplete)
        }
    }

    static let key = "DebugSession.saved"

    /// nil uses `UserDefaults.standard`; tests pass their own suite.
    let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    func load() -> Saved? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return try? JSONDecoder().decode(Saved.self, from: data)
    }

    /// Starts (or resumes) the debug session. The same user id is kept, so data logged under it stays visible.
    @discardableResult
    func signIn() -> Saved {
        if let saved = load() { return saved }
        let saved = Saved(userId: UUID(), onboardingComplete: false)
        save(saved)
        return saved
    }

    func markOnboardingComplete() {
        guard var saved = load() else { return }
        saved.onboardingComplete = true
        save(saved)
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }

    private func save(_ saved: Saved) {
        guard let data = try? JSONEncoder().encode(saved) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

/// Wraps the real session service: when the backend has no session but a debug session is saved, the app restores
/// into the debug session instead of signing out.
struct DebugSessionService: SessionService {
    let base: any SessionService
    let store: DebugSessionStore

    func restoreSession() async throws -> SessionStatus {
        let status: SessionStatus
        do {
            status = try await base.restoreSession()
        } catch {
            guard let saved = store.load() else { throw error }
            return .signedIn(onboardingComplete: saved.onboardingComplete)
        }
        if status == .signedOut, let saved = store.load() {
            return .signedIn(onboardingComplete: saved.onboardingComplete)
        }
        return status
    }

    /// The backend reports "signed out" while only the debug session is open; that must not end it.
    func updates() -> AsyncStream<SessionStatus> {
        let upstream = base.updates()
        let store = store
        return AsyncStream { continuation in
            let task = Task {
                for await status in upstream {
                    if status == .signedOut, store.load() != nil { continue }
                    continuation.yield(status)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func signOut() async {
        store.clear()
        await base.signOut()
    }

    func markOnboardingComplete() async {
        if store.load() != nil {
            store.markOnboardingComplete()
        } else {
            await base.markOnboardingComplete()
        }
    }
}
#endif
