import CoachKit
import DataKit
import Foundation
import Observation
import StrengthKit
import SwiftData

// Composition root: holds the app's dependencies and is handed down via `Environment`.
// Tests build one with fakes through `init`.
// The composition root grows with every feature; splitting it is tracked in docs/ILERLEME.md deferrals.
@MainActor
@Observable
// swiftlint:disable:next type_body_length
final class AppContainer {
    let featureFlags: FeatureFlags
    let sessionService: any SessionService
    /// nil when Supabase is not configured (fresh clone without Secrets.xcconfig).
    let authService: (any AuthService)?
    let root: AppRootModel
    let language: LanguageSettings
    let appearance: AppearanceSettings
    /// Export / account deletion: the Edge Functions in production (P045), a fake in tests and unconfigured builds.
    let accountService: any AccountService
    /// Sync with the server (P044/P045); nil without a local store. Inert (`isAvailable == false`) without Supabase.
    let sync: SyncCoordinator?
    /// Sends the device's consent rows to the server (D129); nil without a server or a local store.
    let consentPusher: ConsentPusher?
    @ObservationIgnored var saveObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var workoutEventsTask: Task<Void, Never>?
    /// True from the moment a user's session starts until it ends; `sessionEndedExternally` only acts while it is open.
    @ObservationIgnored var sessionIsOpen = false
    /// The signed-in user as of the last session restore; cleared whenever a session ends.
    @ObservationIgnored private(set) var cachedUser: AuthUser?
    /// The Analysis tab's loaded profile model, shared with the measurement pages it pushes so they open at once.
    @ObservationIgnored var analysisProfileModel: ProfileModel?
    /// The person using the app without an account; nil once they have one.
    var guest: Guest?
    @ObservationIgnored let guestStore: GuestStore
    /// Asked when a guest signs in to an account that already has training of its own.
    var guestQuestion: GuestLinkQuestion?
    /// The guest's rows could not be handed over; nothing changed.
    var guestLinkFailed = false
    /// What was logged without an account is in the account now.
    var guestLinkDone = false
    /// Rows are on their way from the guest to an account: nothing else may end or finish the setup meanwhile.
    var isLinkingGuest: Bool { guestLinks > 0 }
    var guestLinks = 0
    var guestEraseFailed = false
    var isAccountSheetOpen = false
    /// Opens the import of another app's log, with the file when the app was opened with one.
    var importRequest: ImportRequest?
    let authFlow: AuthFlowModel
    let passwordRecovery: PasswordRecoveryModel
    /// Local SwiftData store (app group container); nil only in tests that do not need persistence.
    let modelContainer: ModelContainer?
    /// The device's store could not be opened; the app shows only that until opening it works. Set by `live()`.
    @ObservationIgnored var storeFailed = false
    /// Apple Health (P023); `UnavailableHealthService` where Health does not exist.
    let health: any HealthService
    /// Copies new Health weigh-ins in automatically once the user connected Health (`AppContainer+Health`).
    @ObservationIgnored var healthImporter: HealthAutoImporter?
    /// Goes up when weigh-ins were imported from Health; part of `dataRevision`, so open screens reload.
    var healthRevision = 0
    /// Goes up with every weigh-in and profile edit made in the app; part of `dataRevision`.
    var bodyRevision = 0
    /// Goes up when Health's burned energy changed; only the Calories figure follows it (it changes every few minutes
    /// with a watch, too often to reload every screen).
    var healthEnergyRevision = 0
    /// The task following Health's changes; started again after the user connected Health.
    @ObservationIgnored var healthListening: Task<Void, Never>?
    /// Exercise catalog import and sync (P028); nil when there is no local store.
    let catalog: CatalogService?
    /// Public Storage bucket with the exercise images (P027); nil without Supabase.
    let exerciseImageBaseURL: URL?
    /// Admin-managed recipes and food corrections (server `recipes` / `curated_foods`); nil without Supabase.
    let contentRemote: (any ContentRemote)?
    let contentStore: ContentStore?
    /// Public bucket with admin-uploaded recipe photos.
    let recipePhotoBaseURL: URL?
    /// The server's admin answer for the signed-in account, reset when the session ends; `isAdmin` shows the editors.
    var adminAccess = AdminAccess.none
    var isAdmin: Bool { adminAccess.isAdmin }
    /// Keeps the score model bundle current (P063); nil without Supabase (the embedded bundle is used).
    let modelUpdater: ModelUpdater?
    /// Score orchestration (P064); nil without a local store.
    let scoreService: ScoreService?
    @ObservationIgnored var scoreCenterState: (userId: UUID, center: ScoreCenter, start: Task<Void, Never>)?
    @ObservationIgnored var scoreRefreshTask: Task<Void, Never>?
    @ObservationIgnored var foodWidgetTask: Task<Void, Never>?
    @ObservationIgnored var insightServiceState: InsightService?
    /// A tab another screen asks the shell to show (insight actions); the shell clears it once it has switched.
    var requestedTab: AppTab?
    /// What the Muscles page should show when it opens (a recovery note on another tab); the page clears it.
    var requestedLens: MuscleLens?
    /// The section Analysis should open on; the page clears it.
    var requestedAnalysis: AnalysisRootView.Section?
    /// Message an insight staged for the coach tab ("Ask the coach"); the coach consumes it when it opens.
    var pendingCoachPrompt: String?
    /// Links, notification taps and widget taps waiting to be opened (P088); the main shell consumes them.
    let deepLinks = DeepLinkRouter()
    /// A page another tab wants opened in the Workout tab (the coach's "open program", the profile's figures); the shell clears it.
    var requestedWorkoutPage: WorkoutRoute?
    /// AI Koç (P079/P080): the chat client and the conversation cache; nil without Supabase.
    let coach: CoachDependencies?
    /// Friends and blocks (P085/P086); nil without Supabase or an account, in which case the social screens say they are unavailable.
    var social: (any SocialService)? { hasServerAccount ? socialService : nil }
    private let socialService: (any SocialService)?
    /// StoreKit 2 subscription flow and the single entitlement source (P089); `purchases.entitlements.isPro` is the gate.
    let purchases: PurchaseService
    /// Anonymous monthly contribution (P093); nil without Supabase or a local store.
    let contribution: ContributionService?
    /// The user's AI-sharing decision (P081), shared by the coach tab and Settings.
    @ObservationIgnored var coachConsentState: CoachConsentModel?
    /// The user's food-photo AI decision, shared by the nutrition screen and its menu.
    @ObservationIgnored var foodConsentState: FoodConsentModel?
    @ObservationIgnored var planStores: [UUID: RoutinePlanStore] = [:]
    @ObservationIgnored var goalStores: [UUID: LiftGoalStore] = [:]
    @ObservationIgnored var workoutSession: WorkoutSession?
    @ObservationIgnored var isRefreshingWidgets = false
    /// A refresh was requested while one was running: run once more when it ends.
    @ObservationIgnored var widgetsDirty = false
    /// Version counter and pending undo of the workout history (P042).
    let historyEvents = HistoryEvents()
    let cardio = CardioCenter()
    /// XP, rank, streak and the celebration queue (`AppContainer+Rewards`).
    let rewards = AppContainer.makeRewardCenter()
    @ObservationIgnored let catalogCache = CatalogCache()
    /// Moves when the display unit changes; screens that captured the unit when they were built rebuild their models.
    var unitRevision = 0
    /// Moves whenever data the Today and Analysis tabs show may have changed: history edits, finished workouts, sync passes that
    /// brought something (a restore, a workout from another device) and data Apple Health brought in (weigh-ins, burned energy).
    /// A new day moves it too: the app stays in memory overnight, and what it calls today would be yesterday in the morning.
    var dataRevision: DataRevision {
        DataRevision(
            history: historyEvents.version, pulled: sync?.pulledRevision ?? 0, health: healthRevision, body: bodyRevision,
            day: today, programs: programRevision, food: foodRevision
        )
    }

    struct DataRevision: Hashable { let history: Int; let pulled: Int; let health: Int; let body: Int; let day: Date; let programs: Int; let food: Int }

    /// Goes up when water from the widget was written to the diary, which stays in memory.
    var foodRevision = 0
    /// The camera button of the widget; the diary opens it and clears this.
    var requestedFoodCamera = false
    /// Goes up when the coach changed a program; the Workout tab stays in memory and would keep showing the old one.
    var programRevision = 0

    private(set) var today = Calendar.current.startOfDay(for: Date())

    /// Goes up each time the app comes to the front.
    var cameToFront = 0

    /// Called when the app comes to the front and at midnight.
    func noteDay(now: Date = Date(), calendar: Calendar = .current) {
        let day = calendar.startOfDay(for: now)
        if day != today { today = day }
    }
    /// One rest timer for the app; it outlives the workout screen (minimizing keeps it running).
    let restTimer: RestTimerController = {
        let timer = RestTimerController(notifications: UserNotificationService(), defaults: .device)
        timer.onFinished = { RestCue.play() }
        return timer
    }()

    /// Workout Live Activity (P038); created together with the active-workout model.
    @ObservationIgnored private(set) var liveActivity: LiveActivityCoordinator?
    /// The workout the Lock Screen buttons act on.
    @ObservationIgnored var liveWorkout: ActiveWorkoutModel?
    @ObservationIgnored private var sessionTask: (userId: UUID, task: Task<WorkoutSession, Never>)?

    init(
        featureFlags: FeatureFlags = FeatureFlags(),
        sessionService: any SessionService,
        authService: (any AuthService)? = nil,
        language: LanguageSettings = LanguageSettings(),
        appearance: AppearanceSettings = AppearanceSettings(),
        accountService: any AccountService = FakeAccountService(),
        modelContainer: ModelContainer? = nil,
        health: any HealthService = UnavailableHealthService(),
        catalog: CatalogService? = nil,
        exerciseImageBaseURL: URL? = nil,
        contentRemote: (any ContentRemote)? = nil,
        recipePhotoBaseURL: URL? = nil,
        sync: SyncCoordinator? = nil,
        modelUpdater: ModelUpdater? = nil,
        coach: CoachDependencies? = nil,
        social: (any SocialService)? = nil,
        purchases: PurchaseService? = nil,
        contributionTransport: (any ContributionTransport)? = nil,
        consentPusher: ConsentPusher? = nil,
        guestStore: GuestStore = .temporary
    ) {
        self.guestStore = guestStore
        self.guest = guestStore.load()
        let sessionService = GuestSessionService(base: sessionService, store: guestStore)
        self.consentPusher = consentPusher
        self.purchases = purchases ?? PurchaseService(store: FakeStoreClient())
        self.coach = coach
        self.socialService = social
        self.sync = sync
        self.modelUpdater = modelUpdater
        self.scoreService = Self.makeScoreService(
            store: modelContainer, updater: modelUpdater,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        )
        self.contribution = Self.makeContribution(store: modelContainer, scores: scoreService, transport: contributionTransport)
        self.exerciseImageBaseURL = exerciseImageBaseURL
        self.contentRemote = contentRemote
        self.recipePhotoBaseURL = recipePhotoBaseURL
        let contentFile = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        self.contentStore = contentRemote.map { ContentStore(remote: $0, fileURL: contentFile?.appendingPathComponent("admin-content.v1.json")) }
        self.health = health
        self.catalog = catalog
        self.modelContainer = modelContainer
        self.featureFlags = featureFlags
        self.sessionService = sessionService
        self.authService = authService
        self.language = language
        self.appearance = appearance
        self.accountService = accountService
        let root = AppRootModel(service: sessionService)
        let signedIn = SignInRelay()
        self.root = root
        self.authFlow = AuthFlowModel(
            service: authService ?? NotConfiguredAuthService(),
            localeCode: { [language] in language.effectiveLocale().language.languageCode?.identifier },
            onSignedIn: { user in signedIn.handler?(user) }
        )
        self.passwordRecovery = PasswordRecoveryModel(service: authService)
        root.hasLocalSession = { [weak self] in self?.isGuest ?? false }
        signedIn.handler = { [weak self] user in
            guard let self, isGuest else { return root.didSignIn(onboardingComplete: user.onboardingComplete) }
            Task { await self.resolveGuestLink() }
        }
        installWorkoutIntentHandler()
        installIntentHandlers()
        observeLocalSaves()
    }

    // MARK: Sync (P045)

    /// Sign-out from the UI: the device's copy of the user's data is removed, then the session ends.
    func signOut() async {
        sessionIsOpen = false
        await endSession(wipesUnsyncedData: true)
        // Not in the made-up account of a UI test, whose workout settings are the phone's own.
        if UserDefaults.device == .standard { DeviceSettings.forget(in: .standard) }
        await root.signOut()
    }

    /// The session ended without the user asking (expired, revoked, cancelled password reset): the same cleanup as a
    /// sign-out, except that rows the server has not received stay on the device. Runs once per open session.
    /// `keepsDraft`: a guest becomes the owner of an account in the middle of the setup, and goes on where they are.
    func sessionEndedExternally(keepsDraft: Bool = false) async {
        cachedUser = nil
        adminAccess = .none
        guard sessionIsOpen else { return }
        sessionIsOpen = false
        await endSession(wipesUnsyncedData: false, keepsDraft: keepsDraft)
    }

    /// Everything that belongs to the signed-in user and must not outlive the session.
    private func endSession(wipesUnsyncedData: Bool, keepsDraft: Bool = false) async {
        cachedUser = nil
        analysisProfileModel = nil
        adminAccess = .none
        workoutEventsTask?.cancel()
        workoutEventsTask = nil
        workoutSession = nil
        RecapSeen.forget()
        #if DEBUG
        debugUser = nil
        #endif
        await restTimer.skip()
        await liveActivity?.endAll()
        liveActivity = nil
        liveWorkout = nil
        await resetScores()
        clearWidgets()
        await coach?.repository.clear()
        coachConsentState = nil
        foodConsentState = nil
        rewards.reset()
        if !keepsDraft { guestStore.drafts.clearAll() }
        authFlow.reset()
        await UserNotificationService().cancel(id: WeeklySummaryNotification.identifier)
        for offset in 0..<TrainingReminder.horizon { await UserNotificationService().cancel(id: TrainingReminder.id(offset)) }
        // The trial reminder stays: the subscription belongs to the Apple Account and charges after a sign-out too.
        purchases.stop()
        // A guest's rows are deleted by `eraseGuest`; sync never had a part in them.
        if isGuest { guest = nil } else { await sync?.signOut(keepingUnsynced: !wipesUnsyncedData) }
        // Progress photos never leave the device, so a sign-out that removes the user's data removes them too.
        if wipesUnsyncedData { ProgressPhotoStore.shared.deleteAll() }
    }

    /// Installs the bundled catalog on first launch (or after an app update), then pulls newer exercises from the
    /// server. Runs off the main actor; an offline sync failure is not an error for the user.
    func prepareCatalog() async {
        guard let catalog else { return }
        do {
            let result = try await catalog.bootstrap()
            Log.app.info("Catalog bootstrap: \(String(describing: result))")
            if case .upToDate = result {} else { catalogCache.invalidate() }
        } catch {
            Log.app.error("Catalog bootstrap failed: \(error)")
            return
        }
        do {
            let result = try await catalog.syncRemote()
            Log.app.info("Catalog sync: \(String(describing: result))")
            if case .upToDate = result {} else { catalogCache.invalidate() }
        } catch {
            Log.app.error("Catalog sync failed (keeping the local catalog): \(error)")
        }
    }

    /// The signed-in user, or nil when signed out / auth is not configured.
    func currentUser() async -> AuthUser? {
        // Dozens of call sites ask; restoring the session each time hit the Keychain (and sometimes the network).
        // The user is remembered until the session ends.
        if let guest { return guest.user }
        if let cachedUser { return cachedUser }
        if let authService {
            switch await authService.restoreSession() {
            case .signedIn(let user), .passwordRecovery(let user):
                cachedUser = user
                return user
            case .signedOut: break
            }
        }
        #if DEBUG
        return debugUser ?? debugSessionStore?.load()?.user
        #else
        return nil
        #endif
    }

    #if DEBUG
    /// Local-only user for the "pretend signed in" developer shortcut; there is no real session behind it.
    @ObservationIgnored private(set) var debugUser: AuthUser?
    /// Saves the debug session so it survives a relaunch; set only by `live()` (tests and UI tests keep it in memory).
    @ObservationIgnored var debugSessionStore: DebugSessionStore?
    /// The developer Pro switch; set only by `live()`, so tests and UI tests never see a saved value.
    @ObservationIgnored var debugProSwitch: DebugProSwitch?

    /// Turns the developer Pro switch on or off; every Pro gate follows at once.
    func setDebugPro(_ isOn: Bool) {
        debugProSwitch?.isOn = isOn
        purchases.entitlements.debugForcesPro = isOn
    }

    func debugSignIn() {
        let user = debugSessionStore?.signIn().user
            ?? AuthUser(id: UUID(), email: "debug@atrox.local", isEmailConfirmed: true, onboardingComplete: false)
        debugUser = user
        root.didSignIn(onboardingComplete: user.onboardingComplete)
    }
    #endif

    /// Launch / foreground: checks for a newer model bundle at most once a day (P063). A new version recomputes the
    /// scores (`ScoreService.refresh` sees the version change) and leaves a one-time notice (`ScoreCenter.modelChange`).
    func checkModelUpdate() async {
        if let modelUpdater {
            let outcome = await modelUpdater.checkIfDue()
            if case let .failed(reason) = outcome { Log.app.error("Model update failed: \(reason)") }
        }
        await prepareScores()
    }

    /// Builds the onboarding model for the signed-in user; nil when there is no user or no local store.
    func makeOnboardingModel() async -> OnboardingViewModel? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        #if DEBUG
        if let draft = DebugScreens.onboardingDraft { guestStore.drafts.save(draft, userId: user.id) }
        #endif
        let model = OnboardingViewModel(
            userId: user.id,
            store: guestStore.drafts,
            profiles: SwiftDataProfileRepository(modelContainer: modelContainer),
            measurements: SwiftDataMeasurementRepository(modelContainer: modelContainer),
            consents: ConsentService(repository: SwiftDataConsentRepository(modelContainer: modelContainer)),
            health: health,
            workouts: SwiftDataWorkoutRepository(modelContainer: modelContainer),
            asksBestSets: true, offersProgram: true, offersAccount: isGuest, doubleTap: .milliseconds(350),
            localeCode: language.effectiveLocale().language.languageCode?.identifier ?? "en"
        )
        #if DEBUG
        if DebugScreens.onboardingDraft != nil { await model.saveForDebugging() }
        #endif
        return model
    }

    /// Builds the exercise library's model; nil when there is no local store. The default equipment filter comes from
    /// the user's profile (full gym when there is none yet).
    func makeLibraryModel(catalogOnly: Bool = false) async -> LibraryModel? {
        guard let modelContainer else { return nil }
        var access = EquipmentAccess.fullGym
        let user = await currentUser()
        if let user,
           let profile = try? await SwiftDataProfileRepository(modelContainer: modelContainer).profile(userId: user.id) {
            access = profile.input.equipmentAccess
        }
        await ThumbnailLoader.shared.configure(storageBaseURL: exerciseImageBaseURL)
        return LibraryModel(
            modelContainer: modelContainer, equipmentAccess: access, userId: user?.id, catalogOnly: catalogOnly,
            lists: ExerciseLists(userId: user?.id, defaults: .device)
        )
    }

    /// Detail screen of one exercise (catalog slug or custom exercise UUID); nil when there is no local store.
    func makeExerciseDetailModel(id: String) async -> ExerciseDetailModel? {
        guard let modelContainer else { return nil }
        await ThumbnailLoader.shared.configure(storageBaseURL: exerciseImageBaseURL)
        return ExerciseDetailModel(id: id, modelContainer: modelContainer, userId: await currentUser()?.id)
    }

    /// The user's programs (P033); nil when there is no user or no local store.
    func makeRoutineListModel() async -> RoutineListModel? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        return RoutineListModel(
            userId: user.id, repository: SwiftDataRoutineRepository(modelContainer: modelContainer),
            plan: planStore(for: user.id), hasEverything: { [weak self] in
                // Without an account there is no server to wait for.
                guard let self, self.hasServerAccount, let sync = self.sync else { return true }
                return await sync.hasEverything
            }
        )
    }

    /// The Today dashboard (P067); nil without a user, a local store or a score state.
    /// `forWidgets`: the same numbers without the insight refresh and the score publication (P096).
    func makeTodayModel(forWidgets: Bool = false) async -> TodayModel? {
        guard let modelContainer, let context = await makeHistoryContext(), let center = await scoreCenter() else { return nil }
        let profile = try? await SwiftDataProfileRepository(modelContainer: modelContainer).profile(userId: context.userId)
        let publish: (@Sendable (ScorePublication) async -> Bool)? = forWidgets ? nil : social.map { service in
            { @Sendable publication in
                // Nothing leaves the device unless the user joined and switched score sharing on.
                guard let profile = try? await service.myProfile(), profile.sharesScore else { return false }
                return (try? await service.publishScore(publication)) ?? false
            }
        }
        return TodayModel(
            context: context, center: center, stats: TrainingStats(modelContainer: modelContainer),
            plan: planStore(for: context.userId), profile: profile?.input, insights: forWidgets ? nil : insightService(),
            publishScore: publish
        )
    }

    /// Editor of one program (P033); nil when there is no user or no local store.
    func makeRoutineEditorModel(routineId: UUID) async -> RoutineEditorModel? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        let userId = user.id
        let catalogCache = self.catalogCache
        return RoutineEditorModel(
            routineId: routineId, repository: SwiftDataRoutineRepository(modelContainer: modelContainer),
            plan: planStore(for: userId)
        ) {
            let context = ModelContext(modelContainer)
            var items = catalogCache.entries(in: modelContainer).map(\.item)
            let own = FetchDescriptor<CustomExercise>(predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil })
            items += ((try? context.fetch(own)) ?? []).map(ExerciseListItem.init)
            return items
        }
    }

    /// The active workout engine (P035), shared by every screen. On first use it restores the user's active workout
    /// from the store, so a workout survives an app kill. nil when there is no user or no local store.
    func activeWorkoutSession() async -> WorkoutSession? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        if let workoutSession, workoutSession.userId == user.id { return workoutSession }
        // Two callers at once (the Lock Screen's button while the app opens) must end up with the same one.
        if let sessionTask, sessionTask.userId == user.id { return await sessionTask.task.value }
        let task = Task { await makeWorkoutSession(userId: user.id, modelContainer: modelContainer) }
        sessionTask = (user.id, task)
        defer { sessionTask = nil }
        return await task.value
    }

    private func makeWorkoutSession(userId: UUID, modelContainer: ModelContainer) async -> WorkoutSession {
        let session = WorkoutSession(
            userId: userId, workouts: SwiftDataWorkoutRepository(modelContainer: modelContainer),
            routines: SwiftDataRoutineRepository(modelContainer: modelContainer),
            records: SwiftDataPersonalRecordService(modelContainer: modelContainer)
        )
        session.progression = await progressionContext(userId: userId, modelContainer: modelContainer)
        _ = try? await session.restore()
        workoutSession = session
        workoutEventsTask?.cancel()
        let events = session.events()
        workoutEventsTask = Task { [weak self, sync, historyEvents] in
            for await event in events {
                if case .workoutFinished = event {
                    sync?.request(.workoutFinished)
                    // Today and Analysis reload on this counter.
                    await MainActor.run {
                        historyEvents.changed()
                        // Score work was held back while the workout ran.
                        self?.scoresMayHaveChanged()
                    }
                }
            }
        }
        return session
    }

    /// What the progression engine (P043) needs: the user's smallest loadable step and each catalog exercise's jump class.
    func progressionContext(userId: UUID, modelContainer: ModelContainer) async -> ProgressionContext {
        let unit = await weightUnit(userId: userId, modelContainer: modelContainer)
        let classes = Dictionary(
            catalogCache.entries(in: modelContainer).map {
                ($0.item.id, LoadClass.classify(movementPattern: $0.pattern, mechanic: $0.mechanic))
            },
            uniquingKeysWith: { first, _ in first }
        )
        return ProgressionContext(
            roundingStepKg: unit.kilograms(from: PlateRounding.step(for: unit)),
            loadClass: { ref in
                if case .catalog(let id) = ref { return classes[id] ?? .upperCompound }
                return .upperCompound
            },
            isTimed: timedExercises(in: modelContainer)
        )
    }

    /// What to load next on each exercise of a program day, ready to show ("62,5 kg × 8"), keyed by the routine row.
    /// The same calculation the live workout pre-fills its sets with; rows without history are absent.
    func nextTargets(for day: RoutineDaySnapshot) async -> [UUID: String] {
        guard let modelContainer, let context = await makeHistoryContext() else { return [:] }
        let lookup = ProgressionLookup(
            userId: context.userId, workouts: context.workouts,
            progression: await progressionContext(userId: context.userId, modelContainer: modelContainer)
        )
        var targets: [UUID: String] = [:]
        for row in day.exercises {
            if let suggestion = try? await lookup(row.ref, target: row.input).suggestion {
                targets[row.id] = context.targetText(suggestion)
            }
        }
        return targets
    }

    /// Screen model of the active workout (P036) around the shared `WorkoutSession`; nil without user or store.
    func makeActiveWorkoutModel() async -> ActiveWorkoutModel? {
        guard let modelContainer, let user = await currentUser(), let session = await activeWorkoutSession() else { return nil }
        let unit = await weightUnit(userId: user.id, modelContainer: modelContainer)
        let catalogCache = self.catalogCache
        let locale = language.effectiveLocale()
        let userId = user.id
        session.progression = await progressionContext(userId: userId, modelContainer: modelContainer)
        let model = ActiveWorkoutModel(
            session: session, unit: unit, autoStartsRest: WorkoutPreferences.autoStartsRest(), restBase: WorkoutPreferences.restSeconds(),
            rest: restTimer,
            languageCode: locale.language.languageCode?.identifier == "tr" ? "tr" : "en",
            decimalSeparator: locale.decimalSeparator ?? "."
        ) {
            let context = ModelContext(modelContainer)
            var entries = catalogCache.entries(in: modelContainer)
            let own = FetchDescriptor<CustomExercise>(predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil })
            entries += ((try? context.fetch(own)) ?? []).map {
                ActiveWorkoutModel.CatalogEntry(item: ExerciseListItem($0), pattern: nil, mechanic: nil)
            }
            return entries
        }
        model.restTimes = RestTimes(userId: userId)
        model.confirmed = { ConfirmedSets.insert($0, weightKg: $1.weightKg, reps: $1.reps, userId: userId, defaults: .device) }
        let coordinator = LiveActivityCoordinator(
            session: session, rest: restTimer, service: ActivityKitLiveActivityService(),
            fallbackName: LocalizedText.text("liveactivity.workout.fallback", locale: locale),
            exerciseName: { [weak model] ref in model?.name(of: ref) ?? "" },
            target: { [weak model] set in model?.lockScreenTarget(set) },
            isEnabled: { WorkoutPreferences.showsLiveActivity() }
        )
        liveActivity = coordinator
        liveWorkout = model
        Task { await coordinator.start() }
        return model
    }

    /// Unit, language and rounding for a workout screen that was built before they were changed.
    func applyDisplay(to model: ActiveWorkoutModel) async {
        guard let modelContainer, let user = await currentUser() else { return }
        let locale = language.effectiveLocale()
        await model.show(
            unit: await weightUnit(userId: user.id, modelContainer: modelContainer),
            languageCode: locale.language.languageCode?.identifier == "tr" ? "tr" : "en", decimalSeparator: locale.decimalSeparator ?? "."
        )
        model.session.progression = await progressionContext(userId: user.id, modelContainer: modelContainer)
        await liveActivity?.preferenceChanged()
    }

    private func weightUnit(userId: UUID, modelContainer: ModelContainer) async -> WeightUnit {
        let profile = try? await SwiftDataProfileRepository(modelContainer: modelContainer).profile(userId: userId)
        return profile?.input.unitSystem == .imperial ? .pounds : .kilograms
    }

    /// The summary screen of a just-finished workout (P041): numbers from DataKit plus the previous comparable
    /// workout and the muscles of each exercise. nil without a local store.
    func makeSummaryModel(
        workout: WorkoutSnapshot, records: [PersonalRecordHit], names: [ExerciseRef: String], unit: WeightUnit,
        decimalSeparator: String
    ) async -> WorkoutSummaryModel? {
        guard let modelContainer else { return nil }
        let repository = SwiftDataWorkoutRepository(modelContainer: modelContainer)
        let earlier = (try? await repository.finishedWorkouts(userId: workout.userId, before: workout.startedAt, limit: 40)) ?? []
        let summary = WorkoutSummary(
            workout: workout, previous: WorkoutSummary.previousComparable(to: workout, among: earlier),
            muscles: Self.muscles(of: workout, in: modelContainer), records: records
        )
        return WorkoutSummaryModel(
            workout: workout, summary: summary, unit: unit, names: names, repository: repository,
            decimalSeparator: decimalSeparator, comments: await makeCommentProvider(),
            language: language.effectiveLocale().language.languageCode?.identifier == "tr" ? "tr" : "en"
        )
    }

    /// Muscles of the workout's catalog and custom exercises.
    private static func muscles(of workout: WorkoutSnapshot, in container: ModelContainer) -> [ExerciseRef: ExerciseMuscles] {
        let context = ModelContext(container)
        var result: [ExerciseRef: ExerciseMuscles] = [:]
        for exercise in workout.exercises {
            switch exercise.ref {
            case .catalog(let id):
                var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == id })
                descriptor.fetchLimit = 1
                if let row = (try? context.fetch(descriptor))?.first {
                    result[exercise.ref] = ExerciseMuscles(primary: row.primaryMuscles, secondary: row.secondaryMuscles)
                }
            case .custom(let id):
                var descriptor = FetchDescriptor<CustomExercise>(predicate: #Predicate { $0.id == id })
                descriptor.fetchLimit = 1
                if let row = (try? context.fetch(descriptor))?.first {
                    result[exercise.ref] = ExerciseMuscles(primary: row.primaryMuscles, secondary: row.secondaryMuscles)
                }
            }
        }
        return result
    }

    /// Everything the history screens need (P042): repositories, the editor that keeps records true, the display unit
    /// and the exercise names; nil without a user or local store.
    func makeHistoryContext() async -> HistoryContext? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        let catalogCache = self.catalogCache
        let profile = try? await SwiftDataProfileRepository(modelContainer: modelContainer).profile(userId: user.id)
        let locale = language.effectiveLocale()
        let languageCode = locale.language.languageCode?.identifier == "tr" ? "tr" : "en"
        let workouts = SwiftDataWorkoutRepository(modelContainer: modelContainer)
        let records = SwiftDataPersonalRecordService(modelContainer: modelContainer)
        let userId = user.id
        var history = HistoryContext(
            userId: userId, workouts: workouts,
            editor: WorkoutHistoryEditor(
                userId: userId, workouts: workouts, records: records,
                health: WorkoutHealthRecorder(workouts: workouts, health: health)
            ),
            routines: SwiftDataRoutineRepository(modelContainer: modelContainer), records: records,
            unit: profile?.input.unitSystem == .imperial ? .pounds : .kilograms, locale: locale, languageCode: languageCode
        ) {
            let context = ModelContext(modelContainer)
            var names: [String: String] = [:]
            for entry in catalogCache.entries(in: modelContainer) {
                names[entry.item.id] = entry.item.name(languageCode: languageCode)
            }
            let own = FetchDescriptor<CustomExercise>(predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil })
            for row in (try? context.fetch(own)) ?? [] {
                let item = ExerciseListItem(row)
                names[item.id] = item.name(languageCode: languageCode)
            }
            return names
        }
        history.isTimed = timedExercises(in: modelContainer)
        return history
    }

    func finishedWorkoutCount() async -> Int? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        return try? await SwiftDataWorkoutRepository(modelContainer: modelContainer).finishedHereCount(userId: user.id)
    }

    /// Keeps Apple Health and the local workouts in step (P041); nil without a local store.
    func workoutHealthRecorder() -> WorkoutHealthRecorder? {
        modelContainer.map { WorkoutHealthRecorder(workouts: SwiftDataWorkoutRepository(modelContainer: $0), health: health) }
    }

    func planStore(for userId: UUID) -> RoutinePlanStore {
        if let existing = planStores[userId] { return existing }
        let store = RoutinePlanStore(userId: userId)
        planStores[userId] = store
        return store
    }
}

/// Lets the sign-in flow, built before the container is complete, report to it.
@MainActor
private final class SignInRelay {
    var handler: (@MainActor (AuthUser) -> Void)?
}
