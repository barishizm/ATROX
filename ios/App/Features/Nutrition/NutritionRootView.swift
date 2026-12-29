import DataKit
import DesignSystem
import SwiftUI

/// The nutrition screen: the day's calories and macros against the target, the meals, and the ways to add food.
struct NutritionRootView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var model: NutritionModel?
    @State private var consent: FoodConsentModel?
    @State private var sheet: NutritionSheet?
    @State private var tab: NutritionTab = .diary
    /// Index of the block on screen: calories, water, fasting. The diary ends at fasting; you swipe back down to return.
    @State private var pageIndex: Int? = 0
    @State private var showsCalendar = false
    @State private var showsStreak = false
    @State private var showsPlan = false
    /// The first visit: the tour, the permissions and then the target.
    @State private var showsSetup = false
    @State private var showsKitchen = false
    @State private var showsRewards = false
    /// False while a page is pushed over this one.
    @State private var isOnTop = false
    @Environment(\.isTabSelected) private var isTabSelected
    @State private var recipes: RecipesModel?
    @State private var detailMeal: MealType?
    @State private var unavailable = false
    @State private var estimate = FoodEstimateFlow()
    /// For what the estimate missed: foods logged before.
    @State private var logged: [FoodEntryInput] = []

    var body: some View {
        Group {
            if let model {
                diary(model).opensLaunchGate()
            } else if unavailable {
                EmptyState(systemImage: "fork.knife", title: "nutrition.unavailable.title", message: "nutrition.unavailable.message")
            } else {
                LoadingState()
            }
        }
        .background(DSColor.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task { await prepare() }
        .task(id: DiaryReload(data: container.dataRevision, unit: container.unitRevision)) { await model?.load() }
        .onChange(of: container.healthEnergyRevision) { Task { await model?.reloadBurned() } }
        .sheet(item: $sheet) { sheet in sheetContent(sheet) }
        .fullScreenCover(isPresented: $showsPlan) {
            if let model, let profile = model.profile {
                NutritionPlanView(model: model, profile: profile) { showsPlan = false }
            } else {
                // Without a profile there is nothing to calculate from: say so, and leave a way out.
                EmptyState(
                    systemImage: "person.crop.circle.badge.questionmark", title: "nutrition.unavailable.title", message: "nutrition.noprofile.message",
                    actionTitle: "common.close"
                ) { showsPlan = false }
                .background(DSColor.background.ignoresSafeArea())
            }
        }
        .fullScreenCover(isPresented: $showsSetup) {
            if let model, let consent {
                NutritionSetupView(model: model, consent: consent, isGuest: container.isGuest) { showsSetup = false }
            }
        }
        .task(id: offersSetup) { await offerSetup() }
        .sheet(isPresented: $showsKitchen) {
            if let model {
                KitchenPreferencesSheet(current: NutritionPreferences.load(userId: model.userId)) { answers in
                    answers.save(userId: model.userId)
                    recipes?.refresh(preferences: answers, now: model.now(), calendar: model.calendar)
                }
            }
        }
        .sheet(isPresented: $showsCalendar) {
            NutritionCalendarSheet(selection: model?.day ?? Date()) { picked in Task { await model?.select(day: picked) } }
        }
        .sheet(isPresented: $showsStreak) {
            if let model { NutritionStreakSheet(trackedDays: model.trackedDays, now: model.now(), calendar: model.calendar) }
        }
        .sheet(isPresented: $showsRewards) { RewardsSheet() }
        .onChange(of: isHeaderUncovered, initial: true) { _, uncovered in container.rewards.showsXPInPlace = uncovered }
        .onDisappear { container.rewards.showsXPInPlace = false }
        .navigationDestination(item: $detailMeal) { meal in
            if let model {
                MealDetailView(model: model, meal: meal, onAdd: { sheet = .addFood(meal) }, onEdit: { sheet = .manual($0) })
            }
        }
        .screenIdentifier("nutrition-root")
    }

    /// The day, the streak and the XP can be seen: this tab is open and nothing lies over it.
    private var isHeaderUncovered: Bool {
        isTabSelected && isOnTop && sheet == nil && !estimate.isPresenting
            && !showsCalendar && !showsStreak && !showsPlan && !showsSetup && !showsKitchen && !showsRewards
    }

    // MARK: Setup

    /// Nobody has set a target yet, the page is in front, and nothing else is on its way.
    private var offersSetup: Bool {
        guard let model, consent != nil, !NutritionSetupOffer.isSilenced, !NutritionSetupOffer.offered.contains(model.userId) else { return false }
        return !model.isLoading && !model.failed && model.target == nil && model.profile != nil
            && isHeaderUncovered && !container.isAccountSheetOpen && container.importRequest == nil && knowsTheAccount
    }

    /// On a new phone the target of an account comes with the first sync.
    private var knowsTheAccount: Bool { NutritionSetupOffer.isForced || container.isGuest || container.sync?.lastSyncedAt != nil }

    private func offerSetup() async {
        guard offersSetup, let model else { return }
        // The page is seen first, and what the last sync brought is read.
        try? await Task.sleep(for: .milliseconds(900))
        await model.follow()
        guard !Task.isCancelled, offersSetup else { return }
        NutritionSetupOffer.offered.insert(model.userId)
        showsSetup = true
    }

    /// The bullseye goes on where the setup was left; a target that is there already is changed on its own page.
    private func openTarget(_ model: NutritionModel) {
        if model.target == nil, model.profile != nil { showsSetup = true } else { showsPlan = true }
    }

    // MARK: Content

    @ViewBuilder
    private func recipesTab(_ model: NutritionModel) -> some View {
        if let recipes {
            RecipesView(model: recipes, nutrition: model, onKitchen: { showsKitchen = true })
                .task {
                    await container.refreshAdmin()
                    await recipes.loadRemote()
                }
                .task {
                    recipes.refresh(preferences: NutritionPreferences.load(userId: model.userId), now: model.now(), calendar: model.calendar)
                }
        } else {
            LoadingState().frame(maxHeight: .infinity).onAppear { recipes = RecipesModel(content: container.contentStore) }
        }
    }

    @ViewBuilder
    private func diary(_ model: NutritionModel) -> some View {
        if let consent {
            content(model)
                .overlay(alignment: .bottom) {
                    VStack(spacing: Spacing.sm) {
                        if estimate.loadsPhoto { ProgressView("nutrition.photo.loading").font(DSFont.footnote) }
                        if estimate.photoFailed { Text("nutrition.photo.failed").font(DSFont.footnote).foregroundStyle(DSColor.error) }
                        // The sheets that log food have their own.
                        if sheet == nil, let undo = model.undo, undo.isAddition { FoodUndoBar(undo: undo, model: model).dsTransition(.dsDock) }
                    }
                    .dsAnimation(DSMotion.move, value: model.undo?.id)
                }
                .foodEstimateFlow(estimate, model: model, consent: consent, meal: nil, suggestions: logged, onSaved: {})
                .task(id: container.requestedFoodCamera) { await openRequestedCamera(model) }
                .task(id: container.dataRevision) { logged = await model.loggedFoods(for: .suggested(for: model.now())) }
        }
    }

    /// The widget's camera button: today's diary, with whatever lies over it closed.
    private func openRequestedCamera(_ model: NutritionModel) async {
        guard container.requestedFoodCamera else { return }
        container.requestedFoodCamera = false
        // An open estimate may hold something unsaved.
        guard !estimate.isPresenting, !showsPlan, !showsSetup else { return }
        let wasCovered = !isHeaderUncovered
        (sheet, detailMeal, tab) = (nil, nil, .diary)
        (showsCalendar, showsStreak, showsKitchen, showsRewards) = (false, false, false, false)
        // A sheet that is still leaving would swallow the camera.
        try? await Task.sleep(for: .milliseconds(wasCovered ? 600 : 50))
        if !model.isToday { await model.select(day: model.now()) }
        estimate.start(.camera)
    }

    private func content(_ model: NutritionModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            NutritionTabPicker(selection: $tab)
                .padding(.horizontal, Spacing.md)
            switch tab {
            case .diary: pager(model)
            case .recipes:
                recipesTab(model)
            }
        }
        // Pinned above the switch, which stands still: no fade, that would lie on it, and a gap the shadow of the buttons ends in.
        .safeAreaInset(edge: .top, spacing: 0) {
            NutritionHeader(
                title: dayTitle(model), shortTitle: shortDayTitle(model), streak: model.streakHistory,
                rewards: container.rewards, isUncovered: isHeaderUncovered,
                onStreak: { showsStreak = true }, onCalendar: { showsCalendar = true }, onXP: { showsRewards = true }
            )
                .onAppear { isOnTop = true }
                .onDisappear { isOnTop = false }
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.xs)
                // The switch stands 12 pt from the buttons above.
                .padding(.bottom, Spacing.sm + Spacing.xs)
                .background { DSColor.background.ignoresSafeArea(edges: .top) }
        }
    }

    /// The diary is a stack of full-height blocks, like short videos: swipe up for the next one.
    private var block: DiaryBlock {
        let blocks = model?.blocks ?? DiaryBlock.allCases
        return blocks[min(pageIndex ?? 0, blocks.count - 1)]
    }

    @ViewBuilder
    private func pager(_ model: NutritionModel) -> some View {
        if model.isLoading {
            LoadingState()
        } else {
            // The page height is the room above the tab bar, so the strip is never hidden behind it.
            GeometryReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(model.blocks.enumerated()), id: \.offset) { index, item in
                            blockPage(item, index: index, model)
                                .frame(height: proxy.size.height)
                                .id(index)
                        }
                    }
                    .scrollTargetLayout()
                }
                .frame(height: proxy.size.height)
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $pageIndex)
                .scrollIndicators(.hidden)
                .refreshable { await model.load() }
            }
        }
    }

    /// One block: its content centred in the space above the strip that names the next block.
    private func blockPage(_ item: DiaryBlock, index: Int, _ model: NutritionModel) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: Spacing.sm) {
                switch item {
                case .calories: caloriesBlock(model)
                case .water: WaterCard(model: model, onGoal: { sheet = .waterGoal })
                case .fasting: FastingCard(model: model, onStart: { sheet = .fastPlan })
                }
            }
            .padding(.horizontal, Spacing.md)
            // With the gap under the switch 24 pt, what the eye sees above it: 12 pt and the tap room around the day.
            .padding(.top, Spacing.md)
            .frame(maxHeight: .infinity, alignment: .top)
            let isLast = index == model.blocks.count - 1
            let target = isLast ? index - 1 : index + 1
            DiaryNextStrip(next: model.blocks[target], goesBack: isLast) { withMotion(DSMotion.move) { pageIndex = target } }
        }
        .environment(\.diaryTint, item.tint)
    }

    /// Full size when the page has room, tighter when it does not, scrolling at the largest text sizes: the block is
    /// never cut by the header or by the workout bar.
    private func caloriesBlock(_ model: NutritionModel) -> some View {
        ViewThatFits(in: .vertical) {
            caloriesCard(model, compact: false)
            caloriesCard(model, compact: false, showsFacts: false)
            caloriesCard(model, compact: true)
            ScrollView(.vertical) { caloriesCard(model, compact: true) }.scrollIndicators(.hidden)
        }
    }

    private func caloriesCard(_ model: NutritionModel, compact: Bool, showsFacts: Bool = true) -> some View {
        VStack(spacing: Spacing.sm + 4) {
            NutritionSummaryCard(
                model: model, onTarget: { openTarget(model) }, onLog: { estimate.start($0) }, onChange: { sheet = .targetChange },
                onCheckIn: { sheet = .checkIn }, compact: compact, showsFacts: showsFacts
            )
            NutritionMealsGrid(model: model, onOpen: { detailMeal = $0 }, onAdd: { sheet = .addFood($0) }, compact: compact)
        }
    }

    /// "Saturday, November 21"; the header falls back to `shortDayTitle` ("Sat, Nov 21") when this does not fit.
    private func dayTitle(_ model: NutritionModel) -> String {
        model.day.formatted(.dateTime.weekday(.wide).month(.wide).day().locale(locale))
    }

    private func shortDayTitle(_ model: NutritionModel) -> String {
        model.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(locale))
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: NutritionSheet) -> some View {
        switch sheet {
        case .addFood(let meal):
            if let model, let consent {
                AddFoodView(model: model, consent: consent, meal: meal, onClose: { self.sheet = nil })
            }
        case .manual(let entry):
            ManualFoodView(
                editing: entry, meal: nil, onDelete: entry.map { entry in { await model?.remove(entry) ?? false } },
                onSave: { input in
                    if let entry { return await model?.update(id: entry.id, with: input) ?? false }
                    return await model?.save(input) ?? false
                },
                onClose: { self.sheet = nil }
            )
        case .fastPlan: FastPlanSheet { await model?.startFast(hours: $0, label: $1) ?? false }
        case .targetChange:
            if let model { TargetChangeSheet(model: model) }
        case .checkIn:
            if let model { CheckInView(model: model) }
        case .waterGoal:
            if let model { WaterGoalSheet(model: model) }
        }
    }

    private func prepare() async {
        guard model == nil else { return }
        guard let made = await container.makeNutritionModel(), let agreed = await container.foodConsent() else {
            unavailable = true
            return
        }
        consent = agreed
        model = made
        await made.load()
    }
}

struct AnalyzeLaunch: Identifiable {
    let id = UUID()
    let model: FoodAnalyzeModel
}

enum NutritionSheet: Identifiable {
    case addFood(MealType)
    case manual(FoodEntrySnapshot?)
    case fastPlan, targetChange, checkIn, waterGoal

    var id: String {
        switch self {
        case .addFood(let meal): "add-food-\(meal.rawValue)"
        case .manual(let entry): "manual-\(entry?.id.uuidString ?? "new")"
        case .fastPlan: "fast-plan"
        case .targetChange: "target-change"
        case .checkIn: "check-in"
        case .waterGoal: "water-goal"
        }
    }
}

private struct DiaryReload: Hashable {
    let data: AppContainer.DataRevision
    let unit: Int
}
