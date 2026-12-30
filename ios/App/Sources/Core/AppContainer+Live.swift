import CoachKit
import DataKit
import Foundation
import StrengthKit
import SwiftData
import UIKit

/// The container the shipped app runs on, and the in-memory one the UI tests get.
extension AppContainer {
    /// Production wiring.
    static func live(bundle: Bundle = .main) -> AppContainer {
        #if DEBUG
        // UI tests run against an in-memory auth service instead of a real backend.
        if ProcessInfo.processInfo.arguments.contains("-uitest-fake-auth") {
            UserDefaults.standard.removePersistentDomain(forName: "uitest")
            // The keyboard leaving while the page turns can leave UIKit with an animation it never reports as over on a slow CI
            // machine; XCUITest then waits a minute before every touch.
            if ProcessInfo.processInfo.arguments.contains("-uitest-still") { UIView.setAnimationsEnabled(false) }
            if ProcessInfo.processInfo.arguments.contains("-uitest-store-failed") {
                return finishing(AppContainer(sessionService: PlaceholderSessionService()))
            }
            // `-uitest-onboarded` starts signed in with a finished profile so tests can open the main tabs directly.
            let onboarded = ProcessInfo.processInfo.arguments.contains("-uitest-onboarded")
            let user = AuthUser(id: UUID(), email: "ada@example.com", isEmailConfirmed: true, onboardingComplete: onboarded)
            let asGuest = ProcessInfo.processInfo.arguments.contains("-uitest-guest")
            // The offer of an account is only there for someone without one.
            let isAtTheOffer = DebugScreens.onboardingDraft?.step == .account
            let fake = FakeAuthService(
                initial: (onboarded || DebugScreens.onboardingDraft != nil) && !asGuest && !isAtTheOffer ? .signedIn(user) : .signedOut
            )
            if asGuest || isAtTheOffer { GuestStore(defaults: .device).save(Guest(userId: user.id, onboardingComplete: asGuest)) }
            let store = try? DataStore.inMemory()
            if onboarded, let store { seedUITestData(in: store, userId: user.id) }
            let container = AppContainer(
                sessionService: AuthSessionService(auth: fake), authService: fake,
                accountService: FakeAccountService(), modelContainer: store, health: uiTestHealth(),
                catalog: store.map { CatalogService(modelContainer: $0) }, coach: uiTestCoach(), social: uiTestSocial(),
                purchases: PurchaseService(store: uiTestStore()), guestStore: GuestStore(defaults: .device)
            )
            container.purchases.entitlements.debugForcesPro = ProcessInfo.processInfo.arguments.contains("-uitest-pro")
            if onboarded, let store, ProcessInfo.processInfo.arguments.contains("-uitest-demo-history") {
                Task { await container.seedUITestHistory(in: store, userId: user.id) }
            }
            // `-uitest-import-file PATH`: as if another app had handed over its export.
            if let path = UserDefaults.standard.string(forKey: "uitest-import-file") {
                container.importRequest = ImportRequest(file: URL(fileURLWithPath: path))
            }
            return container
        }
        #endif
        // The answers of a questionnaire that is gone (name, birth date, body data): nothing reads them any more.
        UserDefaults.device.removeObject(forKey: "preSignup.answers")
        let info = bundle.infoDictionary ?? [:]
        let store = LocalStore.open(appGroupID: info["AppGroupID"] as? String)
        guard let config = SupabaseConfiguration(
            infoDictionary: info, urlScheme: info["AppURLScheme"] as? String
        ) else {
            Log.app.error("Supabase is not configured; running signed out. See docs/KURULUM.md.")
            return finishing(AppContainer(
                sessionService: debugSession(over: PlaceholderSessionService()), modelContainer: store,
                catalog: store.map { CatalogService(modelContainer: $0) },
                purchases: makePurchases(config: nil, accessToken: { nil }), guestStore: GuestStore(defaults: .device)
            ))
        }
        let apple = AppleIDTokenProvider()
        let auth = SupabaseAuthService(configuration: config, apple: apple, google: GoogleIDTokenProvider())
        let accessToken: SupabaseRemoteStore.AccessToken = { await auth.accessToken() }
        // Apple users confirm once more with Apple so the server can revoke their Sign in with Apple tokens.
        let appleCode: @Sendable () async -> String? = {
            guard await auth.hasAppleIdentity() else { return nil }
            return try? await apple.credential().authorizationCode
        }
        let account = SupabaseAccountService(configuration: config, accessToken: accessToken, appleAuthorizationCode: appleCode)
        let remote = SupabaseRemoteStore(configuration: config, accessToken: { try await auth.sessionToken() })
        let consentRemote = SupabaseConsentRemote(configuration: config, accessToken: accessToken)
        let consentPusher = store.map { ConsentPusher(repository: SwiftDataConsentRepository(modelContainer: $0), remote: consentRemote) }
        let coach = makeCoach(
            config: config, accessToken: accessToken, refreshedToken: { await auth.refreshedAccessToken() }, consentPusher: consentPusher
        )
        return finishing(AppContainer(
            sessionService: debugSession(over: AuthSessionService(auth: auth)), authService: auth, accountService: account, modelContainer: store,
            health: HealthKitService(),
            catalog: store.map { CatalogService(modelContainer: $0, remote: SupabaseCatalogRemote(configuration: config)) },
            exerciseImageBaseURL: config.url.appendingPathComponent("storage/v1/object/public/exercise-images"),
            contentRemote: SupabaseContentRemote(configuration: config, accessToken: accessToken),
            recipePhotoBaseURL: config.url.appendingPathComponent("storage/v1/object/public/recipe-photos"),
            sync: store.map { makeSync(store: $0, appGroupID: info["AppGroupID"] as? String, remote: remote) },
            modelUpdater: makeModelUpdater(config: config, info: info), coach: coach,
            social: SupabaseSocialService(configuration: config, accessToken: accessToken),
            purchases: makePurchases(config: config, accessToken: accessToken),
            contributionTransport: SupabaseContributionTransport(configuration: config, accessToken: accessToken),
            consentPusher: consentPusher, guestStore: GuestStore(defaults: .device)
        ))
    }

    /// Debug builds keep the developer "Continue" session across launches (see `DebugSessionStore`).
    private static func debugSession(over service: any SessionService) -> any SessionService {
        #if DEBUG
        DebugSessionService(base: service, store: DebugSessionStore())
        #else
        service
        #endif
    }

    private static func finishing(_ container: AppContainer) -> AppContainer {
        container.storeFailed = container.modelContainer == nil
        #if DEBUG
        container.debugSessionStore = DebugSessionStore()
        let proSwitch = DebugProSwitch()
        container.debugProSwitch = proSwitch
        container.purchases.entitlements.debugForcesPro = proSwitch.isOn
        #endif
        return container
    }

    #if DEBUG
    /// `-debug-real-store`: the demo account asks StoreKit, to look at Apple's own payment sheet. Otherwise buying flips a switch.
    private static func uiTestStore() -> any StoreClient {
        ProcessInfo.processInfo.arguments.contains("-debug-real-store") ? StoreKitClient() : FakeStoreClient()
    }

    /// `-uitest-fake-health`: a Health with sample data; otherwise Health is absent and its buttons stay hidden.
    private static func uiTestHealth() -> any HealthService {
        guard ProcessInfo.processInfo.arguments.contains("-uitest-fake-health") else { return UnavailableHealthService() }
        let birth = Calendar.current.date(byAdding: .year, value: -31, to: Date()) ?? Date()
        // Today, so it is not older than the seeded weigh-in (imports start at the newest local day).
        let weighIn = Date()
        return FakeHealthService(
            profile: HealthBodyProfile(heightCm: 182, weightKg: 84.5, birthDate: birth, sex: .male),
            samples: [HealthWeightSample(date: weighIn, weightKg: 84.5, isFromThisApp: false)], activeEnergy: 412
        )
    }

    /// `-uitest-demo-history`: the twelve-week demo training behind the seeded profile, for the screen tour.
    private func seedUITestHistory(in store: ModelContainer, userId: UUID) async {
        do {
            if DebugShowcase.isOn { try await DebugShowcase.seed(store, userId: userId) }
            if DebugShowcase.hasFrozenStreak { try await DebugShowcase.seedFrozenStreak(store, userId: userId) }
            try await TrainingFixtures.seed(store, userId: userId)
            if ProcessInfo.processInfo.arguments.contains("-uitest-demo-missed-week") { Self.dropLastWeek(in: store) }
            let routines = SwiftDataRoutineRepository(modelContainer: store)
            let arms = try await routines.create(name: "Arms", notes: nil, userId: userId)
            let day = try await routines.addDay(routineId: arms.id, name: "Arms")
            for id in ["barbell-curl", "triceps-pushdown"] {
                let target = RoutineExerciseInput(targetSets: 3, targetRepsMin: 8, targetRepsMax: 12, targetRir: 2, supersetGroup: 1, restSeconds: 90)
                try await routines.addExercise(dayId: day.id, ref: .catalog(id), input: target)
            }
        } catch {
            Log.app.error("Demo history could not be written: \(error)")
        }
        historyEvents.changed()
        await refreshScores()
    }

    /// `-uitest-demo-missed-week`: no training in the week before this one, so a rest week is used.
    private static func dropLastWeek(in store: ModelContainer) {
        let context = ModelContext(store)
        let end = WeekPeriod.containing(Date(), calendar: .current).start, start = end.addingTimeInterval(-7 * 86_400)
        for workout in (try? context.fetch(FetchDescriptor<Workout>())) ?? [] where workout.startedAt >= start && workout.startedAt < end {
            workout.deletedAt = Date()
        }
        try? context.save()
    }

    /// A profile and two weigh-ins for UI tests (inserted directly: the repositories are async). `-debug-man`: a heavier man,
    /// whom the demo lifts put in the middle of the score; `-debug-weight 70` sets his weight.
    private static func seedUITestData(in container: ModelContainer, userId: UUID) {
        let context = ModelContext(container)
        let now = Date()
        let birth = Calendar.current.date(byAdding: .year, value: -28, to: now) ?? now
        let isMan = ProcessInfo.processInfo.arguments.contains("-debug-man")
        context.insert(UserProfile(userId: userId, input: ProfileInput(
            firstName: "Ada", lastName: "Lovelace", birthDate: birth, sex: isMan ? .male : .female, heightCm: isMan ? 180 : 170,
            experience: .twoToFiveYears, goal: .strength, weeklyFrequency: 4, equipmentAccess: .fullGym
        )))
        let asked = UserDefaults.standard.double(forKey: "debug-weight")
        let man = asked > 0 ? asked : 85
        for (days, kg) in isMan ? [(14.0, man + 0.5), (0.0, man)] : [(14.0, 62.0), (0.0, 61.0)] {
            let date = now.addingTimeInterval(-days * 86_400)
            context.insert(BodyMeasurement(userId: userId, input: MeasurementInput(date: date, weightKg: kg)))
        }
        try? context.save()
    }
    #endif

    private static func makeModelUpdater(config: SupabaseConfiguration, info: [String: Any]) -> ModelUpdater? {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let defaults = UserDefaults.standard
        let deviceKey = "ModelRolloutDeviceID"
        let deviceId = defaults.string(forKey: deviceKey) ?? {
            let id = UUID().uuidString
            defaults.set(id, forKey: deviceKey)
            return id
        }()
        return ModelUpdater(
            source: SupabaseModelVersionSource(configuration: config),
            directory: support.appendingPathComponent("ModelBundles", isDirectory: true),
            appVersion: info["CFBundleShortVersionString"] as? String ?? "1.0.0",
            deviceId: deviceId
        )
    }
}
