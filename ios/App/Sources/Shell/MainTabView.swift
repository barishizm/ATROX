import SwiftUI

/// The five-tab shell. Each tab owns a `NavigationStack` driven by its typed route enum.
struct MainTabView: View {
    @State private var selection: AppTab = .nutrition
    @State private var workout = TabRouter<WorkoutRoute>()
    @State private var analysis = TabRouter<AnalysisRoute>()
    @State private var coach = TabRouter<CoachRoute>()
    @State private var profile = TabRouter<ProfileRoute>()
    @State private var workoutPresenter = ActiveWorkoutPresenter()
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale

    private var showsMiniBar: Bool {
        guard let model = workoutPresenter.model else { return false }
        return model.isActive && !workoutPresenter.isPresented
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab(AppTab.nutrition.title, systemImage: AppTab.nutrition.systemImage, value: AppTab.nutrition) {
                NavigationStack { NutritionRootView() }
                    .id(locale.identifier)
            }
            Tab(AppTab.workout.title, systemImage: AppTab.workout.systemImage, value: AppTab.workout) {
                NavigationStack(path: $workout.path) {
                    WorkoutRootView(router: workout)
                        .navigationDestination(for: WorkoutRoute.self) { route in
                            switch route {
                            case .exerciseLibrary: LibraryView()
                            case .exerciseDetail(let id): ExerciseDetailView(exerciseID: id)
                            case .routines: RoutineListView()
                            case .create: WorkoutCreateView()
                            case .templates: TemplateListView()
                            case .routine(let id): RoutineEditorView(routineId: id)
                            case .routineDay(let routineId, let dayId): RoutineDayView(routineId: routineId, dayId: dayId)
                            case .history: HistoryView()
                            case .workoutDetail(let id): WorkoutDetailView(workoutId: id)
                            case .exerciseHistory(let id): ExerciseHistoryView(exerciseID: id)
                            case .weeklySummary: WeeklySummaryView()
                            }
                        }
                }
                .environment(\.finishCreation) { [workout] in workout.popToRoot() }
                .id(locale.identifier)
            }
            Tab(AppTab.analysis.title, systemImage: AppTab.analysis.systemImage, value: AppTab.analysis) {
                NavigationStack(path: $analysis.path) {
                    AnalysisRootView(router: analysis)
                        .navigationDestination(for: AnalysisRoute.self) { route in
                            switch route {
                            case .muscle(let name): MuscleDetailView(muscleName: name)
                            case .exerciseScore(let id): ExerciseScoreView(exerciseID: id)
                            case .exerciseDetail(let id): ExerciseDetailView(exerciseID: id)
                            }
                        }
                }
                .id(locale.identifier)
            }
            Tab(AppTab.coach.title, systemImage: AppTab.coach.systemImage, value: AppTab.coach) {
                NavigationStack(path: $coach.path) {
                    CoachRootView()
                }
                .id(locale.identifier)
            }
            Tab(AppTab.profile.title, systemImage: AppTab.profile.systemImage, value: AppTab.profile) {
                ProfileTabView(router: profile)
            }
        }
        // Bottom: no opaque band, content flows under the floating glass tab bar.
        // Top: a soft fade (no hard line) so scrolled content stays legible behind the status bar and title.
        .scrollEdgeEffectHidden(true, for: .bottom)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .sensoryFeedback(.selection, trigger: selection)
        .modifier(MiniBarAccessory(isEnabled: showsMiniBar) {
            if let model = workoutPresenter.model, model.isActive, !workoutPresenter.isPresented {
                MiniWorkoutBar(model: model) { workoutPresenter.resume() }
            }
        })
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
        .onChange(of: container.requestedRoutine, initial: true) { _, id in
            guard let id else { return }
            container.requestedRoutine = nil
            selection = .workout
            workout.popToRoot()
            workout.push(.routine(id: id))
        }
        .task { await workoutPresenter.prepare(container: container) }
        .task {
            await container.prepareRewards()
            #if DEBUG
            // `-debug-celebrations` plays every kind of moment once, for looking at them without a week of logging.
            if ProcessInfo.processInfo.arguments.contains("-debug-celebrations") {
                try? await Task.sleep(for: .seconds(2))
                container.rewards.enqueue([
                    .xp(gained: 10, source: .meal, goals: [.meals], perfectDay: false),
                    .streak(days: 7, week: [true, true, true, true, true, true, true]),
                    .rankUp(rank: 4),
                ])
            }
            #endif
        }
        // Sync, Health and edits elsewhere move the numbers quietly; only the user's own logs celebrate.
        .task(id: container.dataRevision) {
            // A save the user made celebrates through its own `didLog()` straight away; waiting here keeps this quiet
            // recount from getting there first and swallowing the change it would have celebrated.
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            await container.rewards.refreshQuietly()
        }
        .background(CelebrationWindowInstaller(container: container))
        .alert("workout.stale.title", isPresented: $workoutPresenter.asksAboutStaleWorkout) {
            Button("workout.stale.finish") { Task { await workoutPresenter.finishStale(container: container) } }
            Button("workout.stale.discard", role: .destructive) { Task { await workoutPresenter.discardStale() } }
            Button("workout.stale.keep", role: .cancel) {}
        } message: {
            Text("workout.stale.message")
        }
        .alert("workout.unavailable.title", isPresented: $workoutPresenter.routineUnavailable) {
            Button("workout.ok", role: .cancel) {}
        } message: {
            Text("workout.unavailable.message")
        }
        .fullScreenCover(isPresented: $workoutPresenter.isPresented) {
            if let summary = workoutPresenter.summary {
                WorkoutSummaryView(model: summary) {
                    workoutPresenter.summaryDone()
                    container.rewards.release()
                }
            } else if let model = workoutPresenter.model {
                ActiveWorkoutView(model: model, presenter: workoutPresenter)
                    .environment(container)
            }
        }
        .accessibilityIdentifier("main-tabs")
    }

    /// Opens a deep link in the right tab (P088).
    private func open(_ link: DeepLink) {
        switch link {
        case .tab(let tab): selection = tab
        case .weeklySummary:
            selection = .workout
            workout.popToRoot()
            workout.push(.weeklySummary)
        case .startWorkout(let routineId, let dayId):
            selection = .workout
            Task { await workoutPresenter.start(routineId: routineId, dayId: dayId, container: container) }
        case .friendInvite(let username):
            selection = .profile
            profile.popToRoot()
            profile.push(.invite(username: username))
        }
    }
}

/// Hides the bottom accessory entirely when there is nothing to show (iOS 26.1+);
/// on 26.0 the accessory API has no way to be disabled, so it stays as before.
private struct MiniBarAccessory<Accessory: View>: ViewModifier {
    let isEnabled: Bool
    @ViewBuilder let accessory: () -> Accessory

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: isEnabled, content: accessory)
        } else {
            content.tabViewBottomAccessory(content: accessory)
        }
    }
}
