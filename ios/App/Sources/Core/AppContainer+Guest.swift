import DataKit
import Foundation

/// Using the app without an account, and turning that into an account later.
extension AppContainer {
    /// An account that was in use before signed in while a guest has logged things here: the person decides what happens.
    struct GuestLinkQuestion: Equatable {
        let account: AuthUser
        let workouts: Int
    }

    enum GuestLinkAnswer { case add, discard, notNow }

    var isGuest: Bool { guest != nil }

    /// Whether the server knows who is here: no guest, and nobody who only pretends to be signed in. A real session wins over a
    /// pretended one, as in `currentUser`.
    var hasServerAccount: Bool {
        #if DEBUG
        if cachedUser == nil, debugUser != nil || debugSessionStore?.load() != nil { return false }
        #endif
        return !isGuest
    }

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
        guestLinks += 1
        defer { guestLinks -= 1 }
        guard let guest, guestQuestion == nil, let authService else { return }
        guard case .signedIn(let account) = await authService.restoreSession() else { return }
        // A new account takes everything over. In one that is in use nothing is mixed in unasked; the answers to the first
        // questions alone (a profile, one weigh-in) are not worth a question, the account has its own.
        guard account.onboardingComplete else { return await linkGuest(to: account, keepingRows: true) }
        guard let transfer, let contents = try? await transfer.contents(userId: guest.userId) else { return await linkFailed() }
        if contents.isEmpty, ProgressPhotoStore.shared.index(userId: guest.userId).isEmpty {
            await linkGuest(to: account, keepingRows: false)
        } else {
            guestQuestion = GuestLinkQuestion(account: account, workouts: contents.workouts)
        }
    }

    func answerGuestLink(_ answer: GuestLinkAnswer) async {
        guard let question = guestQuestion else { return }
        guestQuestion = nil
        guestLinks += 1
        defer { guestLinks -= 1 }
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
                // First what is only written down here (plan, goals), then the rows: closed in between, the rows are still the
                // guest's and the link is made again. The other way round the plan would belong to nobody.
                if account.onboardingComplete {
                    let stale = try await transfer.recordedExercises(userId: guest.userId)
                    guestStore.remember(stale.union(guestStore.stale(of: account.id)), of: account.id)
                }
                let copied = guestStore.copySettings(from: guest.userId, to: account.id)
                do {
                    try await transfer.move(from: guest.userId, to: account.id, accountIsNew: !account.onboardingComplete)
                } catch {
                    guestStore.remove(copied)
                    throw error
                }
            } else {
                try await transfer.erase(userId: guest.userId)
            }
        } catch {
            Log.app.error("The guest's rows could not be moved: \(error)")
            return await linkFailed()
        }
        if keepingRows {
            do { try ProgressPhotoStore.shared.move(from: guest.userId, to: account.id) } catch {
                Log.app.error("The guest's photos could not be moved: \(error)")
            }
        } else {
            ProgressPhotoStore.shared.deleteAll(userId: guest.userId)
        }
        guestStore.removeSettings(of: guest.userId)
        // Another call has finished the same link while this one waited.
        guard self.guest?.userId == guest.userId else { return }
        forgetStores(of: account.id)
        guestStore.save(nil)
        self.guest = nil
        // The guest's session ends here, before the account's screens open: ending it from `RootView` afterwards would race
        // with the setup that has just loaded its draft.
        await sessionEndedExternally(keepsDraft: true)
        let isReady = account.onboardingComplete || guest.onboardingComplete
        if isReady, !account.onboardingComplete { await sessionService.markOnboardingComplete() }
        root.sessionWasReplaced(onboardingComplete: isReady, isNewAccount: !account.onboardingComplete)
        guestLinkDone = keepingRows && guest.onboardingComplete
    }

    private func linkFailed() async {
        guestLinkFailed = true
        await authService?.signOut()
    }

    /// After workouts were added to an account in use: once its own workouts are on this iPhone too, records and the
    /// score history are worked out from all of them. Stays noted until that has happened.
    func recalculateAfterMerge(userId: UUID) async {
        let refs = guestStore.stale(of: userId)
        guard !refs.isEmpty, let sync, let modelContainer else { return }
        await sync.waitUntilIdle()
        guard sync.userId == userId, sync.lastSyncedAt != nil, sync.phase == .idle else { return }
        let records = SwiftDataPersonalRecordService(modelContainer: modelContainer)
        do { for ref in refs { try await records.exerciseChanged(ref: ref, userId: userId) } } catch {
            return Log.app.error("Records after a merge: \(error)")
        }
        guestStore.remember([], of: userId)
        await scoreService?.rebuildHistory(userId: userId)
        await refreshScores()
        historyEvents.changed()
    }

    /// Someone under 16 typed their birth date after they had accepted the terms: nothing of theirs stays here.
    func eraseBlockedGuest() async {
        guard let guest, let transfer else { return }
        do { try await transfer.erase(userId: guest.userId) } catch { Log.app.error("The rows could not be deleted: \(error)") }
    }

    /// "Delete everything on this iPhone" for a guest: there is no server copy, so this is final.
    func eraseGuest() async {
        guard let guest, let transfer else { return }
        do { try await transfer.erase(userId: guest.userId) } catch {
            // Still a guest, rows still there and still theirs: it can be tried again.
            Log.app.error("The guest's rows could not be deleted: \(error)")
            guestEraseFailed = true
            return
        }
        ProgressPhotoStore.shared.deleteAll(userId: guest.userId)
        guestStore.removeSettings(of: guest.userId)
        await signOut()
    }

    private var transfer: LocalAccountTransfer? { modelContainer.map { LocalAccountTransfer(modelContainer: $0) } }
}
