#if DEBUG
import DataKit
import DesignSystem
import SwiftUI
import UIKit

/// `-debug-open NAME` opens one screen right after launch, `-debug-scroll N` moves it N screenfuls down. Together with the
/// `-uitest-*` arguments (in-memory store, demo training) `tools/autopilot/shots.sh` photographs the whole app without a
/// test run and without touching the account on the simulator.
struct DebugScreens {
    /// Only on the in-memory demo account: some of these screens log a workout.
    static let requested: String? = ProcessInfo.processInfo.arguments.contains("-uitest-fake-auth")
        ? UserDefaults.standard.string(forKey: "debug-open") : nil
    static let scroll = UserDefaults.standard.double(forKey: "debug-scroll")

    let container: AppContainer
    let workout: TabRouter<WorkoutRoute>
    let analysis: TabRouter<AnalysisRoute>
    let profile: TabRouter<ProfileRoute>
    let presenter: ActiveWorkoutPresenter

    /// The tab the screen belongs to; nil when nothing was asked for.
    static var tab: AppTab? {
        guard let name = requested else { return nil }
        let head = name.split(separator: "/").first.map(String.init) ?? name
        return AppTab(rawValue: head)
    }

    /// `-debug-open onboarding/STEP`: the questions answered up to that step (`lifts`, `result`, `terms` …).
    static var onboardingDraft: OnboardingDraft? {
        guard let name = requested, name.hasPrefix("onboarding/") else { return nil }
        let steps: [String: OnboardingStep] = [
            "name": .name, "birth": .birthDate, "sex": .sex, "body": .body, "experience": .experience, "goal": .goal,
            "frequency": .frequency, "equipment": .equipment,
            "focus": .focus, "limits": .limitations, "terms": .terms, "contribution": .contribution,
            "lifts": .lifts, "lifts-set": .lifts, "result": .result, "program": .program, "account": .account,
        ]
        guard let step = steps[String(name.dropFirst("onboarding/".count))] else { return nil }
        var draft = OnboardingDraft()
        draft.step = step
        draft.firstName = "Ada"
        draft.birthDate = Calendar.current.date(byAdding: .year, value: -27, to: .now)
        draft.sex = .male
        draft.experience = .sixMonthsToTwoYears
        draft.goal = .strength
        draft.equipment = .fullGym
        draft.noLimitations = true
        if name.hasSuffix("result") || name.hasSuffix("lifts-set") {
            draft.lifts = OnboardingLifts.blank().map { entry in
                var entry = entry
                if entry.lift == .benchPress { entry.weightKg = 80 }
                if entry.lift == .squat { entry.weightKg = 100 }
                return entry
            }
        }
        return draft
    }

    /// `auth/methods`, `auth/signup`, `auth/verify` … and the taps of the first setup: pages before the tabs.
    @MainActor
    static func openSignedOut(_ container: AppContainer) async {
        guard let name = requested, name.hasPrefix("auth/") || name.hasPrefix("onboarding/") else { return }
        try? await Task.sleep(for: .seconds(1.5))
        let mail = "ada@example.com"
        let routes: [String: [AuthRoute]] = [
            "auth/methods": [.methods(.signUp)], "auth/signin-methods": [.methods(.signIn)], "auth/signup": [.signUp], "auth/signin": [.signIn(email: mail)],
            "auth/verify": [.verify(email: mail)], "auth/reset": [.reset(email: mail)],
        ]
        if let path = routes[name] { container.authFlow.path = path }
        await DebugTaps.run()
        guard scroll > 0 else { return }
        try? await Task.sleep(for: .seconds(1))
        scrollDown(scroll)
    }

    private static let bench = "barbell-bench-press-medium-grip"

    @MainActor
    func open() async {
        guard let name = Self.requested else { return }
        // The demo training is written after launch.
        let hasDemo = ProcessInfo.processInfo.arguments.contains("-uitest-demo-history")
        for _ in 0..<60 where hasDemo {
            if await firstRoutine() != nil { break }
            try? await Task.sleep(for: .milliseconds(250))
        }
        if !hasDemo { try? await Task.sleep(for: .seconds(1)) }
        let page = name.split(separator: "/").dropFirst().first.map(String.init)
        switch name.split(separator: "/").first {
        case "workout": await openWorkout(page)
        case "analysis":
            if page == "tired" { await trainNow() }
            openAnalysis(page)
        case "profile": openProfile(page)
        case "recap": await openRecap(page)
        case "sheet": await openSheet(page)
        case "capture": await openCapture(page)
        case "mascots":
            Self.root?.present(UIHostingController(rootView: MascotGallery()), animated: false)
        case "account-new":
            Self.root?.present(UIHostingController(rootView: NewAccountView().modifier(DebugWindow())), animated: false)
        case "loading":
            Self.root?.present(UIHostingController(rootView: LoadingGallery().progressViewStyle(.balls).modifier(DebugWindow())), animated: false)
        default: break
        }
        await DebugTaps.run()
        guard Self.scroll > 0 else { return }
        try? await Task.sleep(for: .seconds(2.5))
        Self.scrollDown(Self.scroll)
    }

    @MainActor private static var root: UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.rootViewController
    }

    @MainActor
    private func openWorkout(_ page: String?) async {
        // These open without any training too: the empty state of each page.
        let routes: [String: WorkoutRoute] = [
            "library": .exerciseLibrary, "exercise": .exerciseDetail(id: Self.bench), "exercise-history": .exerciseHistory(id: Self.bench),
            "create": .create, "templates": .templates, "history": .history, "weekly": .weeklySummary, "cardio": .cardio, "records": .records,
        ]
        if let page, let route = routes[page] { return workout.push(route) }
        guard let routine = await firstRoutine() else { return }
        let day = routine.days.first
        if page == "live-rest" || page == "live-keypad", let day {
            return await restAfterTwoSets(routine: routine, day: day.id, keypad: page == "live-keypad")
        }
        switch page {
        case "program": workout.push(.routine(id: routine.id))
        case "day": if let day { workout.push(.routineDay(routineId: routine.id, dayId: day.id)) }
        case "detail": if let id = await newestWorkout() { workout.push(.workoutDetail(id: id)) }
        case "goals": await setTwoGoals()
        case "live":
            for _ in 0..<60 where DebugShowcase.isOn && container.historyEvents.version == 0 { try? await Task.sleep(for: .milliseconds(250)) }
            if let day { await presenter.start(routineId: routine.id, dayId: day.id, container: container) }
        case "live-play":
            guard let day else { return }
            await presenter.start(routineId: routine.id, dayId: day.id, container: container)
            for _ in 0..<4 {
                try? await Task.sleep(for: .seconds(2))
                if let model = presenter.model, let id = model.currentSetId { await model.toggleComplete(id) }
                if DebugShowcase.isOn { await declinePrimer() }
            }
        case "summary", "summary-share": await finishWorkout(routine: routine)
        default: await openTired(page, routine: routine)
        }
    }

    /// Right after a workout: the Today page, or the page of the day that was just trained.
    @MainActor
    private func openTired(_ page: String?, routine: RoutineSnapshot) async {
        guard let page, page.hasPrefix("tired") else { return }
        await trainNow()
        if page == "tired-day", let day = routine.days.first { workout.push(.routineDay(routineId: routine.id, dayId: day.id)) }
    }

    /// Two sets done and the rest running, with the weights the history suggests.
    @MainActor
    private func restAfterTwoSets(routine: RoutineSnapshot, day: UUID, keypad: Bool) async {
        for _ in 0..<60 where container.historyEvents.version == 0 { try? await Task.sleep(for: .milliseconds(250)) }
        await presenter.start(routineId: routine.id, dayId: day, container: container)
        for _ in 0..<2 {
            try? await Task.sleep(for: .seconds(1))
            if let model = presenter.model, let id = model.currentSetId { await model.toggleComplete(id) }
        }
        await declinePrimer()
        if keypad, let model = presenter.model, let id = model.currentSetId { await model.beginEditing(id, field: .weight) }
    }

    @MainActor
    private func openRecap(_ page: String?) async {
        // Once the twelve weeks are written.
        for _ in 0..<60 where container.historyEvents.version == 0 { try? await Task.sleep(for: .milliseconds(250)) }
        try? await Task.sleep(for: .seconds(1))
        let period = RecapPeriod.containing(page == "month" ? Date(timeIntervalSinceNow: -30 * 86_400) : .now, kind: page == "month" ? .month : .year)
        let story = RecapStoryView(period: period).environment(container).environment(\.locale, container.language.effectiveLocale())
            .environment(\.scenePhase, .active)  // a hosting controller of its own is told nothing, and the pages would not turn
            .modifier(DebugWindow())
        let cover = UIHostingController(rootView: story)
        cover.modalPresentationStyle = .fullScreen
        Self.root?.present(cover, animated: false)
    }

    /// `capture/photo`, `capture/barcode`, `capture/estimate`, `capture/picker` (coach, progress photos): the camera without the pages before it. Saves nothing.
    @MainActor
    private func openCapture(_ page: String?) async {
        if page == "picker" {
            let picker = UIHostingController(rootView: CameraPicker(offersTimer: true) { _ in Self.root?.dismiss(animated: false) }
                .environment(\.locale, container.language.effectiveLocale()))
            picker.modalPresentationStyle = .fullScreen
            Self.root?.present(picker, animated: false)
            return
        }
        let model = FoodCaptureModel(
            mode: page == "barcode" ? .barcode : .photo, meal: .dinner, service: ScriptedFoodService(), products: container.packagedFoods,
            locale: container.language.effectiveLocale().language.languageCode?.identifier ?? "en"
        )
        let view = FoodCaptureView(
            model: model, camera: CameraModel(), suggestions: [], onSave: { _ in false }, onAgreeAgain: {}, onPhotoLocked: nil,
            onClose: { _ in Self.root?.dismiss(animated: false) }
        )
        .environment(container).environment(\.locale, container.language.effectiveLocale()).modifier(DebugWindow())
        let cover = UIHostingController(rootView: view)
        cover.modalPresentationStyle = .fullScreen
        Self.root?.present(cover, animated: false)
        if page == "estimate" { await model.use(ScriptedCamera.photo) }
    }

    /// Pages that open from a menu, which `-debug-tap` cannot reach.
    @MainActor
    private func openSheet(_ page: String?) async {
        for _ in 0..<60 where container.historyEvents.version == 0 { try? await Task.sleep(for: .milliseconds(250)) }
        let made = await container.makeNutritionModel()
        await made?.load()
        let view: AnyView? = switch page {
        case "sources": AnyView(NutritionSourcesSheet())
        case "how": AnyView(HowItWorksSheet())
        case "account": AnyView(AccountSheet())
        case "rewards": AnyView(RewardsSheet())
        case "manual-food": AnyView(ManualFoodView(editing: nil, meal: .lunch, onDelete: nil, onSave: { _ in false }, onClose: {}))
        case "food-promo": AnyView(FoodProPromoView())
        case "check-in": made.map { AnyView(CheckInView(model: $0)) }
        case "target-change": made.map { AnyView(TargetChangeSheet(model: $0)) }
        case "fast-plan": AnyView(FastPlanSheet { _, _ in false })
        case "paywall-coach": AnyView(PaywallSheet(feature: .coachUnlimited))
        case "paywall-food": AnyView(PaywallSheet(feature: .foodAnalysisUnlimited))
        case "import": AnyView(ImportView(file: nil))
        case "compare": AnyView(DebugPhotos.comparison)
        default: nil
        }
        guard let view else { return }
        let localized = view.environment(container).environment(\.locale, container.language.effectiveLocale())
        Self.root?.present(UIHostingController(rootView: localized), animated: false)
    }

    @MainActor
    private func setTwoGoals() async {
        guard let goals = await container.makeGoalsModel() else { return }
        while goals.lifts.isEmpty {
            try? await Task.sleep(for: .milliseconds(400))
            await goals.load()
        }
        for lift in goals.lifts.prefix(2) {
            goals.store.set(exerciseId: lift.id, targetKg: lift.currentKg * (goals.store.open.isEmpty ? 1.03 : 1.15), currentKg: lift.currentKg * 0.8)
        }
    }

    /// The question about notifications would stand in front of the picture.
    @MainActor
    private func declinePrimer() async {
        for _ in 0..<20 {
            if presenter.model?.rest.showsPermissionPrimer == true { presenter.model?.rest.declinePrimer() }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    @MainActor
    private func finishWorkout(routine: RoutineSnapshot) async {
        guard let day = routine.days.first else { return }
        // Once the twelve weeks are written: the weights and the comparison come from them.
        for _ in 0..<60 where container.historyEvents.version == 0 { try? await Task.sleep(for: .milliseconds(250)) }
        for _ in 0..<40 where container.scoreCenterState?.center.overview == nil { try? await Task.sleep(for: .milliseconds(250)) }
        await presenter.start(routineId: routine.id, dayId: day.id, container: container)
        guard let model = presenter.model else { return }
        // The first lift goes up by a tenth, so there is a record and a score that moves.
        for set in model.session.workout?.exercises.first?.sets ?? [] {
            try? await model.session.editSet(set.id) { $0.weightKg = ($0.weightKg * 0.44).rounded() * 2.5 }
        }
        for exercise in model.session.workout?.exercises ?? [] { for set in exercise.sets { _ = try? await model.session.completeSet(set.id) } }
        // An hour of training, not the second this took.
        let end = model.session.workout?.startedAt.addingTimeInterval(52 * 60)
        guard let result = try? await model.session.finish(endedAt: end) else { return }
        await presenter.finished(result, model: model, container: container)
    }

    /// A workout just done and its summary closed: the muscles it trained are resting.
    @MainActor
    private func trainNow() async {
        guard let routine = await firstRoutine() else { return }
        await finishWorkout(routine: routine)
        presenter.summaryDone()
        presenter.ended()
    }

    @MainActor
    private func openAnalysis(_ page: String?) {
        switch page {
        case "muscle": analysis.push(.muscle("chest"))
        case "score": analysis.push(.exerciseScore(catalogId: Self.bench))
        case "measurements": analysis.push(.measurements)
        case "add-measurement": analysis.push(.addMeasurement)
        case "recovery", "tired": container.requestedLens = .recovery
        case "photos": Task { await DebugPhotos.fill(container) }
        case "exercise": analysis.push(.exerciseDetail(catalogId: Self.bench))
        // A muscle by its catalogue name, e.g. `analysis/neck`.
        default: if let page, Muscle(rawValue: page) != nil { analysis.push(.muscle(page)) }
        }
    }

    @MainActor
    private func openProfile(_ page: String?) {
        let routes: [String: ProfileRoute] = [
            "settings": .settings, "workout-settings": .workoutSettings, "coach-settings": .coachSettings, "privacy": .privacySettings,
            "paywall": .paywall, "edit": .editProfile, "about": .about, "how": .howItWorks, "delete": .deleteAccount,
            "ranking": .ranking, "sharing": .sharing, "people": .findPeople, "measurements": .measurements, "licenses": .licenses,
            "consents": .consentHistory, "contribution": .contributionPreview,
        ]
        if let page, let route = routes[page] { profile.push(route) }
    }

    private func firstRoutine() async -> RoutineSnapshot? {
        guard let store = container.modelContainer, let user = await container.currentUser() else { return nil }
        let all = (try? await SwiftDataRoutineRepository(modelContainer: store).all(userId: user.id)) ?? []
        return all.first { $0.name.hasPrefix("Upper") } ?? all.first
    }

    @MainActor
    private func newestWorkout() async -> UUID? {
        for _ in 0..<60 where container.historyEvents.version == 0 { try? await Task.sleep(for: .milliseconds(250)) }
        guard let store = container.modelContainer, let user = await container.currentUser() else { return nil }
        return try? await SwiftDataWorkoutRepository(modelContainer: store).finishedWorkouts(userId: user.id, before: nil, limit: 1).first?.id
    }

    /// Moves the largest vertical scroll view on screen.
    @MainActor
    static func scrollDown(_ pages: Double) {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        var found: [UIScrollView] = []
        func search(_ view: UIView) {
            if view.isHidden || view.alpha < 0.01 { return }
            if let scroll = view as? UIScrollView, scroll.contentSize.height > scroll.bounds.height + 1 { found.append(scroll) }
            view.subviews.forEach(search)
        }
        for window in windows { search(window) }
        guard let target = found.last(where: { $0.bounds.height > 300 }) ?? found.last else { return }
        let end = target.contentSize.height + target.adjustedContentInset.bottom - target.bounds.height
        let y = min(end, target.contentOffset.y + target.bounds.height * 0.8 * pages)
        target.setContentOffset(CGPoint(x: target.contentOffset.x, y: y), animated: false)
    }
}

/// Every pose at once (`-debug-open mascots`), to film them.
private struct MascotGallery: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(), GridItem(), GridItem()], spacing: 20) {
            ForEach(MascotPose.allCases, id: \.self) { MascotView(pose: $0, size: 122) }
        }
    }
}

/// `-debug-open loading`: the loading balls in every size and on every ground they are used on, and the logo.
private struct LoadingGallery: View {
    var body: some View {
        VStack(spacing: Spacing.lg) {
            LoadingState().frame(height: 260)
            ProgressView("nutrition.photo.loading").font(DSFont.footnote)
            HStack(spacing: Spacing.lg) {
                ProgressView()
                ProgressView().controlSize(.small)
                ProgressView(value: 0.4)
            }
            HStack(spacing: Spacing.lg) {
                TypingIndicator()
                LogoMark(size: 96)
            }
            PrimaryButton("common.save", isLoading: true) {}
            SecondaryButton("common.save", isLoading: true) {}
        }
        .padding(Spacing.lg)
        .frame(maxHeight: .infinity)
        .background(DSColor.background)
    }
}
#endif
