import DataKit
import Foundation

/// Using the app without an account, and turning that into an account later.
extension AppContainer {
    /// An account that was in use before signed in while a guest has workouts here: the person decides what happens.
    struct GuestLinkQuestion: Equatable {
        let account: AuthUser
        let workouts: Int
    }

    enum GuestLinkAnswer { case add, discard, notNow }

    var isGuest: Bool { guest != nil }

    /// "Continue without an account".
    func startGuest() {
        guard guest == nil, root.state == .signedOut else { return }
        let started = Guest(userId: UUID(), onboardingComplete: false)
        guestStore.save(started)
        guest = started
        root.didSignIn(onboardingComplete: false)
    }

    /// Looks whether the guest has signed in to an account since (from the sheet, from an e-mail link, or right before
    /// the app was closed) and moves their rows. Safe to call at any time.
    func resolveGuestLink() async {
        guard let guest, guestQuestion == nil, let authService else { return }
        guard case .signedIn(let account) = await authService.restoreSession() else { return }
        let workouts = await transfer?.workoutCountOrZero(userId: guest.userId) ?? 0
        if account.onboardingComplete, workouts > 0 {
            guestQuestion = GuestLinkQuestion(account: account, workouts: workouts)
        } else {
            await linkGuest(to: account, keepingRows: true)
        }
    }

    func answerGuestLink(_ answer: GuestLinkAnswer) async {
        guard let question = guestQuestion else { return }
        guestQuestion = nil
        switch answer {
        case .add: await linkGuest(to: question.account, keepingRows: true)
        case .discard: await linkGuest(to: question.account, keepingRows: false)
        case .notNow: await authService?.signOut()
        }
    }

    /// Hands the guest's rows to `account` (or deletes them) and opens the account. When the rows cannot be moved the
    /// guest session stays as it is, so nothing is ever left without an owner.
    private func linkGuest(to account: AuthUser, keepingRows: Bool) async {
        // The stored guest knows whether the questions were finished since the app started.
        guard let guest = guestStore.load() ?? guest, let transfer else { return }
        do {
            if keepingRows {
                try await transfer.move(from: guest.userId, to: account.id, accountIsNew: !account.onboardingComplete)
            } else {
                try await transfer.erase(userId: guest.userId)
            }
        } catch {
            Log.app.error("The guest's rows could not be moved: \(error)")
            guestLinkFailed = true
            await authService?.signOut()
            return
        }
        if keepingRows { guestStore.moveSettings(from: guest.userId, to: account.id) } else { guestStore.removeSettings(of: guest.userId) }
        guestStore.save(nil)
        self.guest = nil
        let isReady = account.onboardingComplete || guest.onboardingComplete
        if isReady, !account.onboardingComplete { await sessionService.markOnboardingComplete() }
        root.sessionWasReplaced(onboardingComplete: isReady)
    }

    /// "Delete everything on this iPhone" for a guest: there is no server copy, so this is final.
    func eraseGuest() async {
        guard let guest else { return }
        try? await transfer?.erase(userId: guest.userId)
        guestStore.removeSettings(of: guest.userId)
        await signOut()
    }

    private var transfer: LocalAccountTransfer? { modelContainer.map { LocalAccountTransfer(modelContainer: $0) } }
}

private extension LocalAccountTransfer {
    func workoutCountOrZero(userId: UUID) async -> Int { (try? await workoutCount(userId: userId)) ?? 0 }
}
