#if DEBUG
import DataKit
import Foundation
import Testing

@testable import ATROX

struct DebugSessionTests {
    private func makeStore() -> DebugSessionStore {
        DebugSessionStore(suiteName: "debug-session-\(UUID().uuidString)")
    }

    @Test func signInKeepsTheSameUserAcrossCalls() {
        let store = makeStore()
        #expect(store.load() == nil)
        let first = store.signIn()
        #expect(store.signIn() == first)
        store.markOnboardingComplete()
        #expect(store.load() == DebugSessionStore.Saved(userId: first.userId, onboardingComplete: true))
        store.clear()
        #expect(store.load() == nil)
    }

    @Test func restoreFallsBackToTheSavedDebugSession() async throws {
        let store = makeStore()
        let service = DebugSessionService(base: PlaceholderSessionService(), store: store)
        #expect(try await service.restoreSession() == .signedOut)

        store.signIn()
        #expect(try await service.restoreSession() == .signedIn(onboardingComplete: false))

        await service.markOnboardingComplete()
        #expect(try await service.restoreSession() == .signedIn(onboardingComplete: true))

        await service.signOut()
        #expect(try await service.restoreSession() == .signedOut)
    }

    @Test func aRealSessionWinsOverTheDebugOne() async throws {
        let store = makeStore()
        store.signIn()
        let user = AuthUser(id: UUID(), email: "a@b.co", isEmailConfirmed: true, onboardingComplete: true)
        let real = AuthSessionService(auth: FakeAuthService(initial: .signedIn(user)))
        let service = DebugSessionService(base: real, store: store)
        #expect(try await service.restoreSession() == .signedIn(onboardingComplete: true))
    }

    @Test func backendSignedOutEventsDoNotEndTheDebugSession() async throws {
        let store = makeStore()
        let fake = FakeAuthService()
        let service = DebugSessionService(base: AuthSessionService(auth: fake), store: store)
        store.signIn()
        var iterator = service.updates().makeAsyncIterator()
        _ = try await fake.signInWithApple()
        // The initial backend "signed out" is dropped; the first event through is the real sign-in.
        #expect(await iterator.next() == .signedIn(onboardingComplete: false))
    }

    @MainActor
    @Test func theDebugSessionSurvivesARelaunch() async throws {
        let store = makeStore()
        let first = AppContainer(sessionService: DebugSessionService(base: PlaceholderSessionService(), store: store))
        first.debugSessionStore = store
        await first.root.start()
        #expect(first.root.state == .signedOut)
        first.debugSignIn()
        #expect(first.root.state == .needsOnboarding)
        first.root.didCompleteOnboarding()
        await first.root.completionTask?.value

        // A cold start: a new container over the same saved state.
        let second = AppContainer(sessionService: DebugSessionService(base: PlaceholderSessionService(), store: store))
        second.debugSessionStore = store
        await second.root.start()
        #expect(second.root.state == .ready)
        #expect(await second.currentUser()?.id == store.load()?.userId)
    }

    /// There is nobody to ask the server about: no friends, no sync, nothing that could fail.
    @MainActor
    @Test func theServerDoesNotKnowThePretendedUser() async throws {
        let store = makeStore()
        let container = AppContainer(sessionService: PlaceholderSessionService(), social: FakeSocialService())
        container.debugSessionStore = store
        #expect(container.hasServerAccount && container.social != nil)
        container.debugSignIn()
        #expect(!container.hasServerAccount && container.social == nil)
    }

    @MainActor
    @Test func aRealSessionIsAnAccountEvenBesideAPretendedOne() async throws {
        let store = makeStore()
        store.signIn()
        let user = AuthUser(id: UUID(), email: "a@b.co", isEmailConfirmed: true, onboardingComplete: true)
        let container = AppContainer(sessionService: PlaceholderSessionService(), authService: FakeAuthService(initial: .signedIn(user)))
        container.debugSessionStore = store
        #expect(await container.currentUser()?.id == user.id)
        #expect(container.hasServerAccount)
    }

    @MainActor
    @Test func theDebugAccountGetsTheDemoHistoryOnce() async throws {
        let store = makeStore()
        store.signIn()
        store.markOnboardingComplete()
        let userId = try #require(store.load()?.userId)
        let data = try DataStore.inMemory()
        let container = AppContainer(sessionService: PlaceholderSessionService(), modelContainer: data)
        container.debugSessionStore = store
        let defaults = try #require(UserDefaults(suiteName: "debug-demo-\(UUID().uuidString)"))

        await container.seedDebugDemoDataIfNeeded(defaults: defaults)
        await container.seedDebugDemoDataIfNeeded(defaults: defaults)

        let workouts = try await SwiftDataWorkoutRepository(modelContainer: data).finishedDates(userId: userId)
        let weighIns = try await SwiftDataMeasurementRepository(modelContainer: data).all(userId: userId)
        #expect(workouts.count == TrainingFixtures.weeks * TrainingFixtures.sessionsPerWeek)
        #expect(weighIns.count == TrainingFixtures.weeks)
    }

    @MainActor
    @Test func theDemoHistoryWaitsForOnboarding() async throws {
        let store = makeStore()
        store.signIn()
        let userId = try #require(store.load()?.userId)
        let data = try DataStore.inMemory()
        let container = AppContainer(sessionService: PlaceholderSessionService(), modelContainer: data)
        container.debugSessionStore = store
        let defaults = try #require(UserDefaults(suiteName: "debug-demo-\(UUID().uuidString)"))

        await container.seedDebugDemoDataIfNeeded(defaults: defaults)

        #expect(try await SwiftDataWorkoutRepository(modelContainer: data).finishedDates(userId: userId).isEmpty)
    }
}
#endif
