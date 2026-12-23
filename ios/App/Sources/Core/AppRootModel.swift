import DataKit
import Foundation
import Observation

/// What the root view shows.
enum SessionState: Sendable, Hashable {
    case loading
    case signedOut
    case needsOnboarding
    case ready
}

/// Drives the root flow: loading → signed out → onboarding → ready.
@MainActor
@Observable
final class AppRootModel {
    private(set) var state: SessionState = .loading
    /// Counts sessions that ended from outside (revoked, or swapped to another account by a link). The root view
    /// rebuilds on it, so a swap that happens within one render pass still tears the old session down.
    private(set) var epoch = 0
    /// The account was made just now: it had not been through the first questions when it signed in, so the server holds
    /// nothing of it to bring back.
    private(set) var isNewAccount = false

    /// True while someone uses the app without an account: what the server says about its session does not concern them,
    /// not even an event that was already on its way when they started.
    @ObservationIgnored var hasLocalSession: @MainActor () -> Bool = { false }

    private let service: any SessionService
    private var updatesTask: Task<Void, Never>?
    /// The pending write of the completion flag; tests await it.
    private(set) var completionTask: Task<Void, Never>?

    init(service: any SessionService) {
        self.service = service
    }

    /// Restores the session. A failed restore falls back to signed out.
    func start() async {
        state = .loading
        listenForUpdates()
        do {
            apply(try await service.restoreSession())
        } catch {
            Log.app.error("Session restore failed: \(error)")
            state = .signedOut
        }
    }

    /// Called by auth once the user has signed in or signed up.
    func didSignIn(onboardingComplete: Bool) {
        guard state == .signedOut || state == .loading else {
            return Log.app.info("Ignored didSignIn in state \(state)", privacy: .public)
        }
        apply(.signedIn(onboardingComplete: onboardingComplete))
    }

    func didCompleteOnboarding() {
        guard state == .needsOnboarding else {
            return Log.app.info("Ignored didCompleteOnboarding in state \(state)", privacy: .public)
        }
        state = .ready
        AppAnalytics.shared.send(.onboardingCompleted)
        AppTab.forgetStart()
        completionTask = Task { [service] in await service.markOnboardingComplete() }
    }

    /// The open session belongs to someone else from now on (a guest got an account): everything built for the old one is
    /// torn down and rebuilt.
    func sessionWasReplaced(onboardingComplete: Bool, isNewAccount: Bool) {
        epoch += 1
        self.isNewAccount = isNewAccount
        state = onboardingComplete ? .ready : .needsOnboarding
    }

    func signOut() async {
        guard state == .needsOnboarding || state == .ready else {
            return Log.app.info("Ignored signOut in state \(state)", privacy: .public)
        }
        await service.signOut()
        state = .signedOut
    }

    /// Follows session changes that happen outside the UI (revoked or unrefreshable session, sign-in from a link).
    private func listenForUpdates() {
        updatesTask?.cancel()
        let stream = service.updates()
        updatesTask = Task { [weak self] in
            for await status in stream {
                guard let self, !Task.isCancelled else { return }
                self.applyExternal(status)
            }
        }
    }

    private func applyExternal(_ status: SessionStatus) {
        guard !hasLocalSession() else { return }
        switch (status, state) {
        case (.signedOut, .needsOnboarding), (.signedOut, .ready):
            epoch += 1
            state = .signedOut
        case (.signedIn(let complete), .signedOut):
            apply(.signedIn(onboardingComplete: complete))
        default:
            break  // Token refreshes and duplicate events don't change the screen.
        }
    }

    private func apply(_ status: SessionStatus) {
        switch status {
        case .signedOut: state = .signedOut
        case .signedIn(let complete):
            isNewAccount = !complete
            state = complete ? .ready : .needsOnboarding
        }
    }
}
