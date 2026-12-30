import DesignSystem
import StoreKit
import SwiftUI

/// The five-tab shell. Each tab owns a `NavigationStack` driven by its typed route enum.
struct MainTabView: View {
    @State private var selection = AppTab.start()
    @State private var workout = TabRouter<WorkoutRoute>()
    @State private var analysis = TabRouter<AnalysisRoute>()
    @State private var coach = TabRouter<CoachRoute>()
    @State private var profile = TabRouter<ProfileRoute>()
    @State private var workoutPresenter = ActiveWorkoutPresenter()
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.requestReview) private var requestReview
    /// The bar steps aside while the keyboard is up, so a focused field sits straight on the keyboard.
    @State private var keyboardVisible = false
    /// Tabs opened at least once; only these are built, and they stay alive afterwards.
    @State private var visited: Set<AppTab> = []
    /// The window's bottom safe area (the home indicator), so the bar can sit a little into it instead of on top.
    @State private var homeIndicatorInset: CGFloat = 0
    @Namespace private var zoomNamespace
    @State private var zoomLinks = ZoomLinks()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isWide) private var isWide

    private var zoom: ZoomContext { ZoomContext(namespace: zoomNamespace, links: zoomLinks) }

    private var showsMiniBar: Bool {
        guard let model = workoutPresenter.model else { return false }
        return model.isActive && !workoutPresenter.isPresented
    }

    var body: some View {
        // Our own shell rather than `TabView`: a hidden system tab bar still takes the bottom safe area, and a
        // `NavigationStack` ignores a SwiftUI bottom inset from outside, so the bar gets real space instead: the tabs
        // end where it begins and nothing (pushed screens included) lays out under it. Every visited tab stays alive
        // (its stack and scroll position kept); the others wait until first opened.
        ShellLayout(isWide: isWide) {
            ZStack {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    if visited.contains(tab) {
                        let isSelected = tab == selection
                        tabContent(tab)
                            .environment(\.isTabSelected, isSelected && !workoutPresenter.isPresented)
                            .opacity(isSelected ? 1 : 0)
                            // The page comes from the side its icon is on.
                            .offset(x: isSelected || reduceMotion ? 0 : side(of: tab) * 36)
                            .allowsHitTesting(isSelected)
                            .accessibilityHidden(!isSelected)
                            .zIndex(isSelected ? 1 : 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 0) { if isWide { sideBar } else { bottomBar } }
        }
        // Measured on a layer that ignores the keyboard, so the value stays the home indicator's while the keyboard
        // comes and goes (reading it from the content picked up the keyboard's height mid-animation and pushed the
        // bar off the bottom of the screen).
        .background {
            Color.clear
                .ignoresSafeArea(.keyboard)
                .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.bottom }) { homeIndicatorInset = $0 }
                .accessibilityHidden(true)
        }
        .onChange(of: selection, initial: true) { _, tab in
            visited.insert(tab)
        }
        // Bottom: no edge effect, the bar draws its own fade. Top: a soft fade (no hard line) so scrolled content
        // stays legible behind the status bar and title.
        .scrollEdgeEffectHidden(true, for: .bottom)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .haptic(.selection, trigger: selection)
        .task { await trackKeyboardShow() }
        .task { await trackKeyboardHide() }
        .environment(workoutPresenter)
        .onChange(of: container.requestedTab) { _, tab in
            guard let tab else { return }
            selection = tab
            container.requestedTab = nil
        }
        .onChange(of: container.deepLinks.pending, initial: true) { _, pending in
            guard pending != nil, let link = container.deepLinks.consume() else { return }
            open(link)
        }
        .onChange(of: container.requestedWorkoutPage, initial: true) { _, page in
            guard let page else { return }
            container.requestedWorkoutPage = nil
            selection = .workout
            workout.popToRoot()
            workout.push(page)
        }
        .task { await workoutPresenter.prepare(container: container) }
        // After every pass, not only one that brought something: once this phone's own change was sent, the account has it, and a
        // later one from another phone must win.
        .task(id: container.sync?.lastSyncedAt) { await container.syncDeviceSettings() }
        // The pages people go to next are ready before they are asked for.
        .task {
            for tab in [AppTab.workout, .nutrition, .analysis] {
                try? await Task.sleep(for: .seconds(1.5))
                if tab == .analysis { await AnatomyFigureView.warmUp() }
                guard !Task.isCancelled else { return }
                visited.insert(tab)
            }
        }
        .task {
            await container.prepareRewards()
            #if DEBUG
            // `-debug-celebrations` plays every kind of moment once, for looking at them without a week of logging.
            if ProcessInfo.processInfo.arguments.contains("-debug-celebrations") {
                try? await Task.sleep(for: .seconds(2))
                container.rewards.enqueue([
                    .xp(gained: 10, source: .meal, goals: [.meals], perfectDay: false),
                    .streak(days: 7, week: [.active, .active, .frozen, .active, .active, .active, .active]),
                    .rankUp(rank: 4),
                ])
            }
            #endif
        }
        #if DEBUG
        .task {
            guard DebugScreens.requested != nil else { return }
            if let tab = DebugScreens.tab { selection = tab }
            await DebugScreens(container: container, workout: workout, analysis: analysis, profile: profile, presenter: workoutPresenter).open()
        }
        #endif
        // Sync, Health and edits elsewhere move the numbers quietly; only the user's own logs celebrate.
        .onChange(of: container.dataRevision) {
            container.rewards.scheduleQuietRefresh()
            Task { await container.followNutritionTarget() }
        }
        .sheet(item: Binding(get: { container.importRequest }, set: { container.importRequest = $0 })) { ImportView(file: $0.file) }
        .modifier(GuestLinkDialogs(isActive: !container.isAccountSheetOpen))
        .modifier(StaleWorkoutAlert(presenter: workoutPresenter, onWorkoutScreen: false))
        .onChange(of: container.cameToFront) { workoutPresenter.checkStale() }
        .onChange(of: locale.identifier) { Task { await workoutPresenter.displayChanged(container: container) } }
        .alert("workout.unavailable.title", isPresented: $workoutPresenter.routineUnavailable) {
            Button("workout.ok", role: .cancel) {}
        } message: {
            Text("workout.unavailable.message")
        }
        .alert("workout.error.title", isPresented: $workoutPresenter.startFailed) {
            Button("workout.ok", role: .cancel) {}
        } message: {
            Text("workout.error.generic")
        }
        // However the workout screen goes away, moments held for its summary are let go.
        .fullScreenCover(isPresented: $workoutPresenter.isPresented, onDismiss: workoutClosed) {
            if let summary = workoutPresenter.summary {
                WorkoutSummaryView(model: summary, done: summaryDone) {
                    selection = .nutrition
                    summaryDone()
                }
                #if DEBUG
                .modifier(DebugWindow())
                #endif
            } else if let model = workoutPresenter.model {
                ActiveWorkoutView(model: model, presenter: workoutPresenter)
                    .barsOnPhoto(false)
                    .modifier(StaleWorkoutAlert(presenter: workoutPresenter, onWorkoutScreen: true))
                    .environment(container)
                    #if DEBUG
                    .modifier(DebugWindow())
                    #endif
            }
        }
        .screenIdentifier("main-tabs")
    }

    /// −1 for a tab left of the open one, 1 for one right of it.
    private func side(of tab: AppTab) -> CGFloat {
        let all = AppTab.allCases
        return (all.firstIndex(of: tab) ?? 0) < (all.firstIndex(of: selection) ?? 0) ? -1 : 1
    }

    @ViewBuilder
    private func tabContent(_ tab: AppTab) -> some View {
        switch tab {
        case .nutrition:
            NavigationStack { NutritionRootView().readableWidth(760) }
                .id(locale.identifier)
        case .workout:
            NavigationStack(path: $workout.path) {
                WorkoutRootView(router: workout)
                    .navigationDestination(for: WorkoutRoute.self) { workoutDestination($0).readableWidth().zoomDestination($0, in: zoom) }
            }
            .environment(\.zoom, zoom)
            .environment(\.finishCreation) { [workout] in workout.popToRoot() }
            .id(locale.identifier)
        case .analysis:
            NavigationStack(path: $analysis.path) {
                AnalysisRootView(router: analysis)
                    .readableWidth(980)
                    .navigationDestination(for: AnalysisRoute.self) { route in
                        Group { switch route {
                        case .muscle(let name): MuscleDetailView(muscleName: name)
                        case .exerciseScore(let id): ExerciseScoreView(exerciseID: id)
                        case .exerciseDetail(let id): ExerciseDetailView(exerciseID: id)
                        case .measurements: AnalysisMeasurementsView()
                        case .addMeasurement: AnalysisMeasurementsView(adding: true)
                        case .records: RecordsView()
                        } }
                        .readableWidth()
                    }
            }
            .environment(\.opensWorkoutRoutes, false)
            .id(locale.identifier)
        case .coach:
            NavigationStack(path: $coach.path) {
                CoachRootView().readableWidth()
            }
            .id(locale.identifier)
        case .profile:
            ProfileTabView(router: profile)
        }
    }

    @ViewBuilder
    private func workoutDestination(_ route: WorkoutRoute) -> some View {
        switch route {
        case .exerciseLibrary: LibraryView()
        case .exerciseDetail(let id): ExerciseDetailView(exerciseID: id)
        case .create: WorkoutCreateView()
        case .templates: TemplateListView()
        case .template(let id): TemplateView(id: id)
        case .routine(let id): RoutineEditorView(routineId: id)
        case .routineDay(let routineId, let dayId): RoutineDayView(routineId: routineId, dayId: dayId)
        case .history: HistoryView()
        case .cardio: CardioHistoryView()
        case .records: RecordsView()
        case .workoutDetail(let id): WorkoutDetailView(workoutId: id)
        case .exerciseHistory(let id): ExerciseHistoryView(exerciseID: id)
        case .weeklySummary: WeeklySummaryView()
        }
    }

    /// The page where Pro is bought has one thing to do and needs the room; its back button leads out.
    private var isBuying: Bool { selection == .profile && profile.path.last == .paywall }

    /// The mini workout bar (while a workout runs in the background) over the tab row, on a background that fades
    /// out upwards instead of ending in a line.
    @ViewBuilder
    private var bottomBar: some View {
        if !keyboardVisible, !isBuying {
            VStack(spacing: Spacing.sm) {
                if showsMiniBar, let model = workoutPresenter.model {
                    MiniWorkoutBar(model: model) { workoutPresenter.resume() }
                        .frame(height: AtroxTabBar.itemHeight)
                        .dsSurface(Capsule(style: .continuous))
                        .padding(.horizontal, Spacing.md)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                AtroxTabBar(selection: $selection, onReselect: popToRoot)
            }
            .padding(.top, Spacing.sm)
            .padding(.bottom, barBottomPadding)
            .background {
                DSColor.background
                    .ignoresSafeArea(edges: .bottom)
                    // A short fade over the content's last points, so the bar has no visible top edge.
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [DSColor.background.opacity(0), DSColor.background], startPoint: .top, endPoint: .bottom)
                            .frame(height: Spacing.md)
                            .offset(y: -Spacing.md)
                    }
                    .allowsHitTesting(false)
            }
            .dsAnimation(DSMotion.move, value: showsMiniBar)
            .transition(.opacity)
        }
    }

    /// The tabs on wide windows, with the running workout under them.
    private var sideBar: some View {
        VStack(spacing: Spacing.md) {
            Spacer(minLength: 0)
            AtroxTabBar(selection: $selection, onReselect: popToRoot, isVertical: true)
            Spacer(minLength: 0)
        }
        .overlay(alignment: .bottom) {
            if showsMiniBar, let model = workoutPresenter.model {
                MiniWorkoutTile(model: model) { workoutPresenter.resume() }.transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.sm)
        .background(DSColor.background.ignoresSafeArea())
        .dsAnimation(DSMotion.move, value: showsMiniBar)
        // The keyboard covers the end of the bar; pushed up, the workout would lie over the lowest tab.
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    /// The whole home-indicator inset under the icons leaves an oversized gap; on phones with a home indicator the bar
    /// moves into it and keeps a fixed gap above the indicator, elsewhere it keeps a small margin.
    private var barBottomPadding: CGFloat {
        homeIndicatorInset > 0 ? Self.gapAboveHomeIndicator - homeIndicatorInset : Spacing.sm
    }

    private static let gapAboveHomeIndicator: CGFloat = 18

    /// Tapping the selected tab again takes it back to its root, as the system bar did.
    private func popToRoot(_ tab: AppTab) {
        switch tab {
        case .nutrition: break
        case .workout: workout.popToRoot()
        case .analysis: analysis.popToRoot()
        case .coach: coach.popToRoot()
        case .profile: profile.popToRoot()
        }
    }

    private func trackKeyboardShow() async {
        for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillShowNotification) {
            keyboardVisible = true
        }
    }

    private func trackKeyboardHide() async {
        for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillHideNotification) {
            keyboardVisible = false
        }
    }

    private func summaryDone() {
        workoutPresenter.summaryDone()
        container.rewards.release()
    }

    /// However the workout screen went away: held moments play, and a good workout may end with the rating question.
    private func workoutClosed() {
        container.rewards.release()
        guard workoutPresenter.asksForReview else { return }
        workoutPresenter.asksForReview = false
        guard !ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("-uitest") }) else { return }
        ReviewPrompt().noteAsked()
        requestReview()
    }

    /// Opens a deep link in the right tab (P088).
    private func open(_ link: DeepLink) {
        // The page would open behind a running workout; it goes on in the bar above the tabs.
        switch link {
        case .startWorkout, .resumeWorkout: break
        default: if workoutPresenter.summary == nil { workoutPresenter.isPresented = false }
        }
        // Not over the workout itself: what is open there belongs to it.
        guard !workoutPresenter.isPresented, workoutPresenter.summary == nil else { return show(link) }
        Task {
            await PresentedSheets.close()
            show(link)
        }
    }

    private func show(_ link: DeepLink) {
        switch link {
        case .tab(let tab): selection = tab
        case .foodCamera:
            selection = .nutrition
            container.requestedFoodCamera = true
        case .weeklySummary:
            selection = .workout
            workout.popToRoot()
            workout.push(.weeklySummary)
        case .startWorkout(let routineId, let dayId):
            selection = .workout
            Task { await workoutPresenter.start(routineId: routineId, dayId: dayId, container: container) }
        case .resumeWorkout:
            selection = .workout
            Task {
                await workoutPresenter.prepare(container: container)
                workoutPresenter.resume()
            }
        case .friendInvite(let username):
            selection = .profile
            profile.popToRoot()
            profile.push(.invite(username: username))
        }
    }
}

/// "You left a workout open": asked on the workout screen when that is what is on top, else over the tabs.
private struct StaleWorkoutAlert: ViewModifier {
    @Bindable var presenter: ActiveWorkoutPresenter
    let onWorkoutScreen: Bool
    @Environment(AppContainer.self) private var container

    func body(content: Content) -> some View {
        content.alert("workout.stale.title", isPresented: Binding(
            get: { presenter.asksAboutStaleWorkout && presenter.isPresented == onWorkoutScreen },
            set: { presenter.asksAboutStaleWorkout = $0 }
        )) {
            Button("workout.stale.finish") { Task { await presenter.finishStale(container: container) } }
            Button("workout.stale.discard", role: .destructive) { Task { await presenter.discardStale() } }
            Button("workout.stale.keep", role: .cancel) {}
        } message: {
            Text("workout.stale.message")
        }
    }
}
