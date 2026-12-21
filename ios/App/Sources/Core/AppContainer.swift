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
    @ObservationIgnored private var cachedUser: AuthUser?
    /// The Analysis tab's loaded profile model, shared with the measurement pages it pushes so they open at once.
    @ObservationIgnored var analysisProfileModel: ProfileModel?
    let authFlow: AuthFlowModel
    let passwordRecovery: PasswordRecoveryModel
    /// Local SwiftData store (app group container); nil only in tests that do not need persistence.
    let modelContainer: ModelContainer?
    /// Apple Health (P023); `UnavailableHealthService` where Health does not exist.
    let health: any HealthService
    /// Copies new Health weigh-ins in automatically once the user connected Health (`AppContainer+Health`).
    @ObservationIgnored var healthImporter: HealthAutoImporter?
    /// Goes up when weigh-ins were imported from Health; part of `dataRevision`, so open screens reload.
    private(set) var healthRevision = 0
    /// Goes up when Health's burned energy changed; only the Calories figure follows it (it changes every few minutes
    /// with a watch, too often to reload every screen).
    private(set) var healthEnergyRevision = 0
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
    @ObservationIgnored var scoreCenterState: (userId: UUID, center: ScoreCenter)?
    @ObservationIgnored var scoreRefreshTask: Task<Void, Never>?
    @ObservationIgnored var insightServiceState: InsightService?
    /// A tab another screen asks the shell to show (insight actions); the shell clears it once it has switched.
    var requestedTab: AppTab?
    /// Message an insight staged for the coach tab ("Ask the coach"); the coach consumes it when it opens.
    var pendingCoachPrompt: String?
    /// Links, notification taps and widget taps waiting to be opened (P088); the main shell consumes them.
    let deepLinks = DeepLinkRouter()
    /// A routine another screen wants opened in the Workout tab (the coach's "open program"); the shell clears it.
    var requestedRoutine: UUID?
    /// AI Koç (P079/P080): the chat client and the conversation cache; nil without Supabase.
    let coach: CoachDependencies?
    /// Friends and blocks (P085/P086); nil without Supabase, in which case the social screens say they are unavailable.
    let social: (any SocialService)?
    /// StoreKit 2 subscription flow and the single entitlement source (P089); `purchases.entitlements.isPro` is the gate.
    let purchases: PurchaseService
    /// Anonymous monthly contribution (P093); nil without Supabase or a local store.
    let contribution: ContributionService?
    /// The user's AI-sharing decision (P081), shared by the coach tab and Settings.
    @ObservationIgnored var coachConsentState: CoachConsentModel?
    /// The user's food-photo AI decision, shared by the nutrition screen and its menu.
    @ObservationIgnored var foodConsentState: FoodConsentModel?
    @ObservationIgnored private var planStores: [UUID: RoutinePlanStore] = [:]
    @ObservationIgnored var workoutSession: WorkoutSession?
    @ObservationIgnored var isRefreshingWidgets = false
    /// A refresh was requested while one was running: run once more when it ends.
    @ObservationIgnored var widgetsDirty = false
    /// Version counter and pending undo of the workout history (P042).
    let historyEvents = HistoryEvents()
    /// XP, rank, streak and the celebration queue (`AppContainer+Rewards`).
    let rewards = AppContainer.makeRewardCenter()
    @ObservationIgnored let catalogCache = CatalogCache()
    /// Moves when the display unit changes; screens that captured the unit when they were built rebuild their models.
    var unitRevision = 0
    /// Moves whenever data the Today and Analysis tabs show may have changed: history edits, finished workouts
    /// and completed sync passes (a restore on a new device, a workout pulled from another device), and data Apple
    /// Health brought in (weigh-ins, burned energy).
    var dataRevision: DataRevision {
        DataRevision(history: historyEvents.version, syncedAt: sync?.lastSyncedAt, health: healthRevision)
    }

    struct DataRevision: Hashable { let history: Int; let syncedAt: Date?; let health: Int }
    /// One rest timer for the app; it outlives the workout screen (minimizing keeps it running).
    let restTimer: RestTimerController = {
        let timer = RestTimerController(notifications: UserNotificationService())
        timer.onFinished = { RestCue.play() }
        return timer
    }()

    /// Workout Live Activity (P038); created together with the active-workout model.
    @ObservationIgnored private(set) var liveActivity: LiveActivityCoordinator?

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
        consentPusher: ConsentPusher? = nil
    ) {
        self.consentPusher = consentPusher
        self.purchases = purchases ?? PurchaseService(store: FakeStoreClient())
        self.coach = coach
        self.social = social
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
        self.root = root
        self.authFlow = AuthFlowModel(
            service: authService ?? NotConfiguredAuthService(),
            localeCode: { [language] in language.effectiveLocale().language.languageCode?.identifier },
            onSignedIn: { user in root.didSignIn(onboardingComplete: user.onboardingComplete) }
        )
        self.passwordRecovery = PasswordRecoveryModel(service: authService)
        installRestIntentHandler()
        installIntentHandlers()
        observeLocalSaves()
    }

    // MARK: Sync (P045)

    /// Sign-out from the UI: the device's copy of the user's data is removed, then the session ends.
    func signOut() async {
        sessionIsOpen = false
        await endSession(wipesUnsyncedData: true)
        await root.signOut()
    }

    /// The session ended without the user asking (expired, revoked, cancelled password reset): the same cleanup as a
    /// sign-out, except that rows the server has not received stay on the device. Runs once per open session.
    func sessionEndedExternally() async {
        cachedUser = nil
        adminAccess = .none
        guard sessionIsOpen else { return }
        sessionIsOpen = false
        await endSession(wipesUnsyncedData: false)
    }

    /// Everything that belongs to the signed-in user and must not outlive the session.
    private func endSession(wipesUnsyncedData: Bool) async {
        cachedUser = nil
        analysisProfileModel = nil
        adminAccess = .none
        workoutEventsTask?.cancel()
        workoutEventsTask = nil
        workoutSession = nil
        #if DEBUG
        debugUser = nil
        #endif
        await restTimer.skip()
        await liveActivity?.endAll()
        liveActivity = nil
        await resetScores()
        clearWidgets()
        await coach?.repository.clear()
        coachConsentState = nil
        foodConsentState = nil
        rewards.reset()
        UserDefaultsOnboardingDraftStore().clearAll()
        authFlow.reset()
        await UserNotificationService().cancel(id: WeeklySummaryNotification.identifier)
        purchases.stop()
        await sync?.signOut(keepingUnsynced: !wipesUnsyncedData)
        // Progress photos never leave the device, so a sign-out that removes the user's data removes them too.
        if wipesUnsyncedData { ProgressPhotoStore.shared.deleteAll() }
    }

    /// Lets the Live Activity buttons ("skip", "+15 s") drive the rest timer (P038).
    private func installRestIntentHandler() {
        RestCommandCenter.shared.handler = { [restTimer] command in
            switch command {
            case .skip: await restTimer.skip()
            case .adjust(let seconds): await restTimer.adjust(by: TimeInterval(seconds))
            }
        }
    }

    /// Installs the bundled catalog on first launch (or after an app update), then pulls newer exercises from the
    /// server. Runs off the main actor; an offline sync failure is not an error for the user.
    func prepareCatalog() async {
        guard let catalog else { return }
        do {
            let result = try await catalog.bootstrap()
            Log.app.info("Catalog bootstrap: \(String(describing: result))")
            catalogCache.invalidate()
        } catch {
            Log.app.error("Catalog bootstrap failed: \(error)")
            return
        }
        do {
            let result = try await catalog.syncRemote()
            Log.app.info("Catalog sync: \(String(describing: result))")
            catalogCache.invalidate()
        } catch {
            Log.app.error("Catalog sync failed (keeping the local catalog): \(error)")
        }
    }

    /// The signed-in user, or nil when signed out / auth is not configured.
    func healthDataChanged(_ kind: HealthDataKind) {
        switch kind {
        case .weight: healthRevision += 1
        case .activeEnergy: healthEnergyRevision += 1
        }
    }

    func currentUser() async -> AuthUser? {
        // Dozens of call sites ask; restoring the session each time hit the Keychain (and sometimes the network).
        // The user is remembered until the session ends.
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

    /// Builds the onboarding model for the signed-in user; nil when there is no user or no local store.
    func makeOnboardingModel() async -> OnboardingViewModel? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        return OnboardingViewModel(
            userId: user.id,
            store: UserDefaultsOnboardingDraftStore(),
            profiles: SwiftDataProfileRepository(modelContainer: modelContainer),
            measurements: SwiftDataMeasurementRepository(modelContainer: modelContainer),
            consents: ConsentService(repository: SwiftDataConsentRepository(modelContainer: modelContainer)),
            health: health,
            workouts: SwiftDataWorkoutRepository(modelContainer: modelContainer),
            localeCode: language.effectiveLocale().language.languageCode?.identifier ?? "en"
        )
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
        return LibraryModel(modelContainer: modelContainer, equipmentAccess: access, userId: user?.id, catalogOnly: catalogOnly)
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
            plan: planStore(for: user.id)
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

    /// Program templates (P034): the bundled templates, the exercise catalog for personalizing them and the user's
    /// profile for the recommendation; nil when there is no user, no local store or the template file is unreadable.
    func makeTemplateListModel() async -> TemplateListModel? {
        guard let modelContainer, let user = await currentUser(),
              let library = try? TemplateLibrary.bundled() else { return nil }
        let profile = try? await SwiftDataProfileRepository(modelContainer: modelContainer).profile(userId: user.id)
        let catalog = ((try? ModelContext(modelContainer).fetch(FetchDescriptor<Exercise>())) ?? [])
            .map(TemplateExerciseInfo.init)
        return TemplateListModel(
            userId: user.id, templates: library.templates, catalog: catalog, profile: profile?.input,
            repository: SwiftDataRoutineRepository(modelContainer: modelContainer), plan: planStore(for: user.id)
        )
    }

    /// The active workout engine (P035), shared by every screen. On first use it restores the user's active workout
    /// from the store, so a workout survives an app kill. nil when there is no user or no local store.
    func activeWorkoutSession() async -> WorkoutSession? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        if let workoutSession, workoutSession.userId == user.id { return workoutSession }
        let session = WorkoutSession(
            userId: user.id, workouts: SwiftDataWorkoutRepository(modelContainer: modelContainer),
            routines: SwiftDataRoutineRepository(modelContainer: modelContainer),
            records: SwiftDataPersonalRecordService(modelContainer: modelContainer)
        )
        session.progression = await progressionContext(userId: user.id, modelContainer: modelContainer)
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
        let profile = try? await SwiftDataProfileRepository(modelContainer: modelContainer).profile(userId: userId)
        let unit: WeightUnit = profile?.input.unitSystem == .imperial ? .pounds : .kilograms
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
            }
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
        let profile = try? await SwiftDataProfileRepository(modelContainer: modelContainer).profile(userId: user.id)
        let unit: WeightUnit = profile?.input.unitSystem == .imperial ? .pounds : .kilograms
        let catalogCache = self.catalogCache
        let locale = language.effectiveLocale()
        let userId = user.id
        session.progression = await progressionContext(userId: userId, modelContainer: modelContainer)
        let model = ActiveWorkoutModel(
            session: session, unit: unit, showsRir: WorkoutPreferences.showsRir(),
            autoStartsRest: WorkoutPreferences.autoStartsRest(),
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
        let coordinator = LiveActivityCoordinator(
            session: session, rest: restTimer, service: ActivityKitLiveActivityService(),
            fallbackName: String(localized: "liveactivity.workout.fallback"),
            exerciseName: { [weak model] ref in model?.name(of: ref) ?? "" },
            isEnabled: { WorkoutPreferences.showsLiveActivity() }
        )
        liveActivity = coordinator
        Task { await coordinator.start() }
        return model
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
        return HistoryContext(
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

    func makeAccountModel(userId: UUID) -> AccountModel {
        AccountModel(
            userId: userId,
            service: accountService,
            confirmationWord: DeleteConfirmation.word(for: language.effectiveLocale()),
            beforeDeletion: { [contribution] in try? await contribution?.withdraw(userId: userId) },
            onDeleted: { [weak self] in await self?.signOut() }
        )
    }

    /// Production wiring.
    static func live(bundle: Bundle = .main) -> AppContainer {
        #if DEBUG
        // UI tests run against an in-memory auth service instead of a real backend.
        if ProcessInfo.processInfo.arguments.contains("-uitest-fake-auth") {
            // `-uitest-onboarded` starts signed in with a finished profile so tests can open the main tabs directly.
            let onboarded = ProcessInfo.processInfo.arguments.contains("-uitest-onboarded")
            let user = AuthUser(id: UUID(), email: "ada@example.com", isEmailConfirmed: true, onboardingComplete: onboarded)
            let fake = FakeAuthService(initial: onboarded ? .signedIn(user) : .signedOut)
            let store = try? DataStore.inMemory()
            if onboarded, let store { seedUITestData(in: store, userId: user.id) }
            return AppContainer(
                sessionService: AuthSessionService(auth: fake), authService: fake,
                accountService: FakeAccountService(), modelContainer: store, health: uiTestHealth(),
                catalog: store.map { CatalogService(modelContainer: $0) }, coach: uiTestCoach(), social: uiTestSocial(),
                purchases: PurchaseService(store: FakeStoreClient())
            )
        }
        #endif
        let info = bundle.infoDictionary ?? [:]
        let store = makeStore(appGroupID: info["AppGroupID"] as? String)
        guard let config = SupabaseConfiguration(
            infoDictionary: info, urlScheme: info["AppURLScheme"] as? String
        ) else {
            Log.app.error("Supabase is not configured; running signed out. See docs/KURULUM.md.")
            return withDebugSession(AppContainer(
                sessionService: debugSession(over: PlaceholderSessionService()), modelContainer: store,
                catalog: store.map { CatalogService(modelContainer: $0) },
                purchases: makePurchases(config: nil, accessToken: { nil })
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
        let remote = SupabaseRemoteStore(configuration: config, accessToken: accessToken)
        let consentRemote = SupabaseConsentRemote(configuration: config, accessToken: accessToken)
        let consentPusher = store.map { ConsentPusher(repository: SwiftDataConsentRepository(modelContainer: $0), remote: consentRemote) }
        let coach = makeCoach(
            config: config, accessToken: accessToken, refreshedToken: { await auth.refreshedAccessToken() }, consentPusher: consentPusher
        )
        return withDebugSession(AppContainer(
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
            consentPusher: consentPusher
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

    private static func withDebugSession(_ container: AppContainer) -> AppContainer {
        #if DEBUG
        container.debugSessionStore = DebugSessionStore()
        let proSwitch = DebugProSwitch()
        container.debugProSwitch = proSwitch
        container.purchases.entitlements.debugForcesPro = proSwitch.isOn
        #endif
        return container
    }

    #if DEBUG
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

    /// A profile and two weigh-ins for UI tests (inserted directly: the repositories are async).
    private static func seedUITestData(in container: ModelContainer, userId: UUID) {
        let context = ModelContext(container)
        let now = Date()
        let birth = Calendar.current.date(byAdding: .year, value: -28, to: now) ?? now
        context.insert(UserProfile(userId: userId, input: ProfileInput(
            firstName: "Ada", lastName: "Lovelace", birthDate: birth, sex: .female, heightCm: 170,
            experience: .twoToFiveYears, goal: .strength, weeklyFrequency: 4, equipmentAccess: .fullGym
        )))
        for (days, kg) in [(14.0, 62.0), (0.0, 61.0)] {
            let date = now.addingTimeInterval(-days * 86_400)
            context.insert(BodyMeasurement(userId: userId, input: MeasurementInput(date: date, weightKg: kg)))
        }
        try? context.save()
    }
    #endif

    /// App group store; if the group is missing (unsigned build) fall back to the app's own sandbox.
    private static func makeStore(appGroupID: String?) -> ModelContainer? {
        do {
            if let appGroupID { return try DataStore.production(appGroupID: appGroupID) }
            Log.app.error("AppGroupID missing from Info.plist; using the app sandbox for local data.")
            return try DataStore.onDisk(directory: fallbackStoreDirectory)
        } catch {
            Log.app.error("App group store unavailable (\(error)); using the app sandbox for local data.")
            return try? DataStore.onDisk(directory: fallbackStoreDirectory)
        }
    }

    /// Where the store lives without an app group: Application Support, not the root of the sandbox.
    private static var fallbackStoreDirectory: URL {
        let base = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
}
