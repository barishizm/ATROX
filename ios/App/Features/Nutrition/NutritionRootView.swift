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
    @State private var showsQuiz = false
    @State private var recipes: RecipesModel?
    @State private var detailMeal: MealType?
    @State private var unavailable = false

    var body: some View {
        Group {
            if let model {
                content(model)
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
        .fullScreenCover(isPresented: $showsQuiz) {
            if let model, let profile = model.profile {
                NutritionOnboardingView(model: model, profile: profile) { showsQuiz = false }
            }
        }
        .sheet(isPresented: $showsCalendar) {
            NutritionCalendarSheet(selection: model?.day ?? Date()) { picked in Task { await model?.select(day: picked) } }
        }
        .sheet(isPresented: $showsStreak) {
            if let model { NutritionStreakSheet(trackedDays: model.trackedDays, now: model.now(), calendar: model.calendar) }
        }
        .navigationDestination(item: $detailMeal) { meal in
            if let model {
                MealDetailView(model: model, meal: meal, onAdd: { sheet = .addFood(meal) }, onEdit: { sheet = .manual($0) })
            }
        }
        .screenIdentifier("nutrition-root")
    }

    // MARK: Content

    @ViewBuilder
    private func recipesTab(_ model: NutritionModel) -> some View {
        if let recipes {
            RecipesView(model: recipes, nutrition: model, onQuiz: model.profile == nil ? nil : { showsQuiz = true })
                .task {
                    await container.refreshAdmin()
                    await recipes.loadRemote()
                }
                .task(id: showsQuiz) {
                    // Picks up the kitchen answers again after the quiz closes.
                    recipes.refresh(preferences: NutritionPreferences.load(userId: model.userId), now: model.now(), calendar: model.calendar)
                }
        } else {
            LoadingState().frame(maxHeight: .infinity).onAppear { recipes = RecipesModel(content: container.contentStore) }
        }
    }

    private func content(_ model: NutritionModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.sm) {
                NutritionTabPicker(selection: $tab)
                RankChip(size: HitTarget.minimum + 8)
            }
            .padding(.horizontal, Spacing.md)
            switch tab {
            case .diary: pager(model)
            case .recipes:
                recipesTab(model)
            }
        }
        // Pinned above the pages; they slide under a black, slightly translucent fade.
        .safeAreaInset(edge: .top, spacing: 0) {
            NutritionHeader(
                title: dayTitle(model), shortTitle: shortDayTitle(model), streak: model.streak,
                onStreak: { showsStreak = true }, onCalendar: { showsCalendar = true }
            ) { optionsMenu }
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.xs)
                .background {
                    WorkoutHeaderFade()
                }
        }
    }

    /// The diary is a stack of full-height blocks, like short videos: swipe up for the next one.
    private var block: DiaryBlock { DiaryBlock.allCases[min(pageIndex ?? 0, DiaryBlock.allCases.count - 1)] }

    @ViewBuilder
    private func pager(_ model: NutritionModel) -> some View {
        if model.isLoading {
            LoadingState()
        } else {
            // The page height is the room above the tab bar, so the strip is never hidden behind it.
            GeometryReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(DiaryBlock.allCases.enumerated()), id: \.offset) { index, item in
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
                case .water: WaterCard(model: model)
                case .fasting: FastingCard(model: model, onStart: { sheet = .fastPlan })
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.xs)
            .frame(maxHeight: .infinity)
            DiaryNextStrip(block: item) { withMotion(DSMotion.move) { pageIndex = item.isLast ? index - 1 : index + 1 } }
        }
        .environment(\.diaryTint, item.tint)
    }

    /// Full size when the page has room, tighter when it does not, scrolling at the largest text sizes: the block is
    /// never cut by the header or by the workout bar.
    private func caloriesBlock(_ model: NutritionModel) -> some View {
        ViewThatFits(in: .vertical) {
            caloriesCard(model, compact: false)
            caloriesCard(model, compact: true)
            ScrollView(.vertical) { caloriesCard(model, compact: true) }.scrollIndicators(.hidden)
        }
    }

    private func caloriesCard(_ model: NutritionModel, compact: Bool) -> some View {
        VStack(spacing: Spacing.sm) {
            Card(padding: 0) {
                VStack(spacing: 0) {
                    NutritionSummaryCard(model: model, onTarget: { setTarget(model) }, embedded: true, compact: compact)
                    Divider().overlay(DSColor.separator)
                    NutritionMealsCard(model: model, onOpen: { detailMeal = $0 }, onAdd: { sheet = .addFood($0) }, embedded: true)
                }
            }
            if let left = model.analysesLeft { quotaChip(left) }
        }
    }

    /// "Saturday, November 21"; the header falls back to `shortDayTitle` ("Sat, Nov 21") when this does not fit.
    private func dayTitle(_ model: NutritionModel) -> Text {
        Text(verbatim: model.day.formatted(.dateTime.weekday(.wide).month(.wide).day().locale(locale)))
    }

    private func shortDayTitle(_ model: NutritionModel) -> Text {
        Text(verbatim: model.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(locale)))
    }

    private func quotaChip(_ left: Int) -> some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "sparkles").accessibilityHidden(true)
            Text(verbatim: "\(left)")
            Text("nutrition.quota.left")
        }
        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
    }

    private var optionsMenu: some View {
        Menu {
            Button { if let model { setTarget(model) } } label: { Label("nutrition.target.set", systemImage: "target") }
            Button { sheet = .sources } label: { Label("nutrition.sources.link", systemImage: "books.vertical") }
            if model?.profile != nil { Button { showsQuiz = true } label: { Label("nutrition.quiz.restart", systemImage: "list.bullet.clipboard") } }
            if consent?.isGranted == true {
                Button(role: .destructive) { Task { await consent?.decline() } } label: { Label("nutrition.consent.withdraw", systemImage: "hand.raised") }
            }
        } label: {
            Image(systemName: "ellipsis").font(.title3.weight(.semibold))
                .frame(minWidth: 40, minHeight: HitTarget.minimum, alignment: .trailing).contentShape(Rectangle())
        }
        .accessibilityLabel(Text("nutrition.options"))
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
                editing: entry, meal: nil, onDelete: entry.map { entry in { await model?.delete(id: entry.id) ?? false } },
                onSave: { input in
                    if let entry { return await model?.update(id: entry.id, with: input) ?? false }
                    return await model?.save(input) ?? false
                },
                onClose: { self.sheet = nil }
            )
        case .target:
            NutritionTargetSetupView(
                profile: model?.profile, current: model?.target, onSave: { await model?.setTarget($0) ?? false }, onClose: { self.sheet = nil }
            )
        case .fastPlan: FastPlanSheet { await model?.startFast(hours: $0, label: $1) ?? false }
        case .sources: NutritionSourcesSheet()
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

    /// The first target is worked out from a few questions, asked when the person reaches for it: they have just
    /// answered a dozen to get in, and most opened the app to train. Later changes go to the numbers directly.
    private func setTarget(_ model: NutritionModel) {
        if model.target == nil, model.profile != nil, !NutritionPreferences.quizFinished(userId: model.userId) {
            showsQuiz = true
        } else {
            sheet = .target
        }
    }
}

struct AnalyzeLaunch: Identifiable {
    let id = UUID()
    let model: FoodAnalyzeModel
}

enum NutritionSheet: Identifiable {
    case addFood(MealType)
    case manual(FoodEntrySnapshot?)
    case target
    case fastPlan, sources

    var id: String {
        switch self {
        case .addFood(let meal): "add-food-\(meal.rawValue)"
        case .manual(let entry): "manual-\(entry?.id.uuidString ?? "new")"
        case .target: "target"
        case .fastPlan: "fast-plan"
        case .sources: "sources"
        }
    }
}

private struct DiaryReload: Hashable {
    let data: AppContainer.DataRevision
    let unit: Int
}
