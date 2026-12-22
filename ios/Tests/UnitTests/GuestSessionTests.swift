import DataKit
import Foundation
import SwiftData
import Testing

@testable import ATROX

/// Using the app without an account and getting one later.
@MainActor
@Suite struct GuestSessionTests {
    @MainActor
    private final class Fixture {
        let store: ModelContainer
        let auth: FakeAuthService
        let guests: GuestStore
        let defaults: UserDefaults
        let metadata = SyncMetadataStore()
        var container: AppContainer

        init(auth state: AuthState = .signedOut, saved: Guest? = nil) throws {
            store = try DataStore.inMemory()
            auth = FakeAuthService(initial: state)
            let name = "guest-\(UUID().uuidString)"
            defaults = try #require(UserDefaults(suiteName: name))
            guests = GuestStore(defaults: defaults)
            guests.save(saved)
            container = Self.make(store, auth, guests, metadata)
        }

        func relaunch() { container = Self.make(store, auth, guests, metadata) }

        private static func make(
            _ store: ModelContainer, _ auth: FakeAuthService, _ guests: GuestStore, _ metadata: SyncMetadataStore
        ) -> AppContainer {
            let sync = SyncCoordinator(modelContainer: store, metadata: metadata) { id in
                SyncEngine(userId: id, modelContainer: store, remote: InMemoryRemoteStore(userId: id), metadata: metadata)
            }
            return AppContainer(
                sessionService: AuthSessionService(auth: auth), authService: auth, modelContainer: store, sync: sync, guestStore: guests
            )
        }

        /// What `RootView` does when the session changes.
        func follow() async {
            await container.sessionEndedExternally()
            await container.sessionChanged(container.root.state)
            await container.sync?.waitUntilIdle()
        }

        func signIn(_ user: AuthUser) async throws {
            await auth.setAppleUser(user)
            _ = try await auth.signInWithApple()
        }

        func log(userId: UUID) async throws {
            let start = Date(timeIntervalSinceNow: -3600)
            try await SwiftDataWorkoutRepository(modelContainer: store).start(
                WorkoutDraft(startedAt: start, endedAt: Date(), exercises: [
                    WorkoutExerciseDraft(ref: .catalog("bench"), sets: [SetInput(weightKg: 60, reps: 5, isCompleted: true)]),
                ]), userId: userId
            )
        }

        func workouts(_ userId: UUID) async throws -> Int {
            try await SwiftDataWorkoutRepository(modelContainer: store).finishedDates(userId: userId).count
        }
    }

    private func started() async throws -> (Fixture, UUID) {
        let fixture = try Fixture()
        await fixture.container.root.start()
        fixture.container.startGuest()
        fixture.container.root.didCompleteOnboarding()
        await fixture.container.root.completionTask?.value
        await fixture.container.sessionChanged(.ready)
        let id = try #require(fixture.container.guest?.userId)
        try await fixture.log(userId: id)
        return (fixture, id)
    }

    @Test func aGuestGetsInAndIsStillThereAfterARelaunch() async throws {
        let (fixture, id) = try await started()
        #expect(fixture.container.root.state == .ready)
        #expect(await fixture.container.currentUser()?.id == id)
        #expect(fixture.container.sync?.userId == nil, "nothing is sent anywhere")
        fixture.relaunch()
        await fixture.container.root.start()
        await fixture.container.sessionChanged(fixture.container.root.state)
        #expect(fixture.container.root.state == .ready)
        #expect(await fixture.container.currentUser()?.id == id)
        #expect(try await fixture.workouts(id) == 1)
    }

    @Test func aNewAccountTakesOverTheTraining() async throws {
        let (fixture, id) = try await started()
        fixture.defaults.set("x", forKey: "routine.active.v1.\(id.uuidString)")
        let account = try await fixture.auth.signInWithApple()
        await fixture.container.resolveGuestLink()
        #expect(!fixture.container.isGuest)
        #expect(fixture.container.root.state == .ready, "the questions were answered as a guest")
        await fixture.follow()
        #expect(await fixture.container.currentUser()?.id == account.id)
        #expect(try await fixture.workouts(account.id) == 1)
        #expect(try await fixture.workouts(id) == 0)
        #expect(fixture.defaults.string(forKey: "routine.active.v1.\(account.id.uuidString)") == "x")
        #expect(fixture.container.sync?.userId == account.id)
    }

    @Test func anAccountInUseAsksFirst() async throws {
        let (fixture, id) = try await started()
        let account = AuthUser(id: UUID(), email: "a@b.co", isEmailConfirmed: true, onboardingComplete: true)
        try await fixture.signIn(account)
        await fixture.container.resolveGuestLink()
        #expect(fixture.container.guestQuestion?.workouts == 1)
        #expect(await fixture.container.currentUser()?.id == id, "still the guest until it is answered")
        await fixture.container.answerGuestLink(.add)
        await fixture.follow()
        #expect(try await fixture.workouts(account.id) == 1)
    }

    @Test func notNowKeepsTheGuestAndTheirTraining() async throws {
        let (fixture, id) = try await started()
        try await fixture.signIn(AuthUser(id: UUID(), email: "a@b.co", isEmailConfirmed: true, onboardingComplete: true))
        await fixture.container.resolveGuestLink()
        await fixture.container.answerGuestLink(.notNow)
        #expect(fixture.container.isGuest)
        #expect(await fixture.auth.restoreSession() == .signedOut)
        #expect(try await fixture.workouts(id) == 1)
    }

    /// The app is closed between the sign-in and the hand-over.
    @Test func aSignInCutShortIsFinishedOnTheNextLaunch() async throws {
        let (fixture, id) = try await started()
        let account = try await fixture.auth.signInWithApple()
        fixture.relaunch()
        await fixture.container.root.start()
        await fixture.container.sessionChanged(fixture.container.root.state)
        for _ in 0..<400 where fixture.container.isGuest { try await Task.sleep(for: .milliseconds(5)) }
        await fixture.follow()
        #expect(try await fixture.workouts(account.id) == 1)
        #expect(try await fixture.workouts(id) == 0)
    }

    @Test func erasingAGuestLeavesNothing() async throws {
        let (fixture, id) = try await started()
        await fixture.container.eraseGuest()
        #expect(fixture.container.root.state == .signedOut)
        #expect(try await fixture.workouts(id) == 0)
        #expect(fixture.guests.load() == nil)
    }
}
