import DataKit
import Foundation
import SwiftData
import Testing

@testable import ATROX

@MainActor
struct SyncStatusTests {
    @Test func headlineFollowsThePhaseAndPendingRows() {
        #expect(SyncStatusPresenter.headline(phase: .idle, pending: 0) == .upToDate)
        #expect(SyncStatusPresenter.headline(phase: .idle, pending: 3) == .pending(3))
        #expect(SyncStatusPresenter.headline(phase: .syncing, pending: 3) == .syncing)
        #expect(SyncStatusPresenter.headline(phase: .waitingToRetry, pending: 1) == .offline)
        #expect(SyncStatusPresenter.headline(phase: .failed("x"), pending: 0) == .failed)
        let restoring = SyncCoordinator.Phase.restoring(SyncProgress(done: 2, total: 9))
        #expect(SyncStatusPresenter.headline(phase: restoring, pending: 0) == .restoring(done: 2, total: 9))
    }

    @Test func failedRowsOrAFailedPassShowAnError() {
        #expect(SyncStatusPresenter.tone(phase: .idle, failedRows: 0) == .normal)
        #expect(SyncStatusPresenter.tone(phase: .idle, failedRows: 1) == .error)
        #expect(SyncStatusPresenter.tone(phase: .failed("x"), failedRows: 0) == .error)
        #expect(SyncStatusPresenter.tone(phase: .waitingToRetry, failedRows: 0) == .warning)
    }

    @Test func theProfileCardShowsOnlyWhenSyncNeedsAttention() {
        #expect(!SyncStatusPresenter.needsAttention(phase: .idle, failedRows: 0))
        #expect(!SyncStatusPresenter.needsAttention(phase: .syncing, failedRows: 0))
        #expect(!SyncStatusPresenter.needsAttention(phase: .restoring(SyncProgress(done: 1, total: 4)), failedRows: 0))
        #expect(SyncStatusPresenter.needsAttention(phase: .waitingToRetry, failedRows: 0), "offline")
        #expect(SyncStatusPresenter.needsAttention(phase: .failed("x"), failedRows: 0))
        #expect(SyncStatusPresenter.needsAttention(phase: .idle, failedRows: 2), "rows the server refused")
    }

    @Test func syncNowIsHiddenWhileAPassRuns() {
        #expect(SyncStatusPresenter.canSyncNow(phase: .idle))
        #expect(SyncStatusPresenter.canSyncNow(phase: .failed("x")))
        #expect(!SyncStatusPresenter.canSyncNow(phase: .syncing))
        #expect(!SyncStatusPresenter.canSyncNow(phase: .restoring(SyncProgress(done: 0, total: 0))))
        // The page over the app: the first try, and later ones only when there is something to download.
        let waiting = SyncCoordinator.Phase.restoring(SyncProgress(done: 0, total: 0))
        #expect(RestoreOverlay.progress(phase: waiting, attempts: 1) != nil)
        #expect(RestoreOverlay.progress(phase: waiting, attempts: 2) == nil, "a retry on a weak connection leaves the app alone")
        #expect(RestoreOverlay.progress(phase: .restoring(SyncProgress(done: 3, total: 9)), attempts: 4)?.done == 3)
        #expect(RestoreOverlay.progress(phase: .syncing, attempts: 1) == nil)
    }

    @Test func aNewAccountIsSetUpOnceTheFirstContactIsOver() {
        #expect(!NewAccountOverlay.isSetUp(phase: .idle, attempts: 0), "nothing has been tried yet")
        #expect(!NewAccountOverlay.isSetUp(phase: .restoring(SyncProgress(done: 0, total: 1)), attempts: 1))
        #expect(NewAccountOverlay.isSetUp(phase: .syncing, attempts: 1))
        #expect(NewAccountOverlay.isSetUp(phase: .waitingToRetry, attempts: 1), "without a connection the app opens all the same")
    }

    /// Sign-out from the container wipes the device copy before the session ends.
    @Test func containerSignOutWipesLocalRows() async throws {
        let store = try DataStore.inMemory()
        let userId = UUID()
        let remote = InMemoryRemoteStore(userId: userId)
        let metadata = SyncMetadataStore()
        let sync = SyncCoordinator(modelContainer: store, metadata: metadata) { id in
            SyncEngine(userId: id, modelContainer: store, remote: remote, metadata: metadata)
        }
        let user = AuthUser(id: userId, email: "a@example.com", isEmailConfirmed: true, onboardingComplete: true)
        let auth = FakeAuthService(initial: .signedIn(user))
        let container = AppContainer(
            sessionService: AuthSessionService(auth: auth), authService: auth, modelContainer: store, sync: sync
        )
        await container.root.start()
        await container.sessionChanged(container.root.state)
        await sync.waitUntilIdle()
        let measurements = SwiftDataMeasurementRepository(modelContainer: store)
        _ = try await measurements.add(MeasurementInput(date: Date(), weightKg: 80), userId: userId)

        await container.signOut()

        #expect(try ModelContext(store).fetch(FetchDescriptor<BodyMeasurement>()).isEmpty)
        #expect(container.root.state == .signedOut)
        #expect(sync.userId == nil)
    }

    /// A session that ends on its own (expired, revoked) must not destroy rows the server never received, and a
    /// later cold start in the signed-out state must not either.
    @Test func externalSessionEndKeepsUnsyncedRows() async throws {
        let store = try DataStore.inMemory()
        let userId = UUID()
        let remote = InMemoryRemoteStore(userId: userId)
        let metadata = SyncMetadataStore()
        let sync = SyncCoordinator(modelContainer: store, metadata: metadata) { id in
            SyncEngine(userId: id, modelContainer: store, remote: remote, metadata: metadata)
        }
        let user = AuthUser(id: userId, email: "a@example.com", isEmailConfirmed: true, onboardingComplete: true)
        let auth = FakeAuthService(initial: .signedIn(user))
        let container = AppContainer(
            sessionService: AuthSessionService(auth: auth), authService: auth, modelContainer: store, sync: sync
        )
        await container.root.start()
        await container.sessionChanged(.ready)
        await sync.waitUntilIdle()
        await remote.setOffline(true)
        _ = try await SwiftDataMeasurementRepository(modelContainer: store)
            .add(MeasurementInput(date: Date(), weightKg: 80), userId: userId)

        await container.sessionChanged(.signedOut)
        #expect(try ModelContext(store).fetch(FetchDescriptor<BodyMeasurement>()).count == 1)
        #expect(sync.userId == nil)

        await container.sessionChanged(.signedOut)  // e.g. the next cold start
        #expect(try ModelContext(store).fetch(FetchDescriptor<BodyMeasurement>()).count == 1)
    }
}
