import DataKit
import DesignSystem
import SwiftUI

/// The Workout tab. "Today" leads with the strength score; under it the name of the day's workout, or that it is a rest day,
/// then the week, so any other day is one tap away, and one Start button. "Programs" lists the programs.
struct WorkoutRootView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let router: TabRouter<WorkoutRoute>
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.isWide) private var isWide
    @State private var model: RoutineListModel?
    @State private var today: TodayModel?
    @State private var failed = false
    @State private var tab: WorkoutTab = .today
    /// The weekday picked in the strip; nil follows today.
    @State private var pickedWeekday: Int?
    @State private var cardioRequest: CardioRequest?
    /// What to load next on the exercises of the day on screen, by routine row.
    @State private var targets: [UUID: String] = [:]
    /// The next workout is not known yet, and it is still worth waiting for: the page then comes in one piece.
    @State private var waitsForToday = true
    /// The score, the next workout and the days trained are known. Until then their places are held and nothing is said about them:
    /// a rest day that turns into a workout a moment later was never one.
    @State private var knowsToday = false
    /// What `today` was loaded for last, so that the same is not read twice.
    @State private var loadedFor: TodayReload?
    /// Pictures and muscles of the exercises; they choose the photograph of each day.
    @State private var items: [String: ExerciseListItem] = [:]

    var body: some View {
        Group {
            if let model {
                content(model)
            } else if failed {
                ErrorState(message: "routine.error.load") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .toolbar(.hidden, for: .navigationBar)
        .task { await prepare() }
        .task(id: container.unitRevision) { await prepareToday(rebuild: container.unitRevision > 0) }
        .task(id: reload(of: today)) {
            // Empty when the page opened before the catalog was in place.
            if items.isEmpty { items = await container.exerciseItems() }
            guard let today, loadedFor != reload(of: today) else { return }
            loadedFor = reload(of: today)
            await today.load()
        }
        // Programs that came with a sync or from the coach.
        .onChange(of: container.dataRevision) { Task { await model?.load() } }
        // A new day opens on itself, not on the weekday picked yesterday.
        .onChange(of: container.today) { pickedWeekday = nil }
        .onChange(of: today?.planSignature) { old, _ in if old != nil { Task { await container.refreshWidgets() } } }
        .cardioSheet($cardioRequest)
        .screenIdentifier("workout-root")
    }

    /// Builds the model once; coming back to the tab only reloads it, so state such as the undo bar survives.
    private func prepare() async {
        if let model {
            await model.load()
            return
        }
        failed = false
        if let made = await container.makeRoutineListModel() {
            model = made
            await made.load()
        } else {
            failed = true
        }
    }

    private func prepareToday(rebuild: Bool) async {
        if rebuild { today = nil }
        guard today == nil else { return }
        // On a very long history the programs must not wait for the numbers.
        let limit = Task {
            try? await Task.sleep(for: .milliseconds(800))
            waitsForToday = false
        }
        defer { limit.cancel(); showToday() }
        if items.isEmpty { items = await container.exerciseItems() }
        guard let made = await container.makeTodayModel() else { return }
        loadedFor = reload(of: made)
        today = made
        await made.load(whenShown: showToday)
    }

    private func showToday() {
        waitsForToday = false
        guard !knowsToday else { return }
        withMotion(DSMotion.state) { knowsToday = true }
    }

    private func reload(of today: TodayModel?) -> TodayReload {
        TodayReload(data: container.dataRevision, plan: today?.planSignature, score: today?.latestScore)
    }

    @ViewBuilder
    private func content(_ model: RoutineListModel) -> some View {
        switch model.loadState {
        case .loading: LoadingState()
        case .failed: ErrorState(message: "routine.error.load") { Task { await model.load() } }
        case .loaded: if waitsForToday { LoadingState() } else { page(model).opensLaunchGate() }
        }
    }

    // MARK: - Page

    private func page(_ model: RoutineListModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if model.routines.isEmpty {
                    scoreDial
                    if knowsToday {
                        emptyBlock.padding(.horizontal, Spacing.md)
                        CardioSection().padding(.horizontal, Spacing.md)
                    }
                } else {
                    switch tab {
                    case .today: todayTab(model)
                    case .programs: programsTab(model)
                    }
                }
            }
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            await model.load()
            await today?.load()
        }
        .safeAreaInset(edge: .top, spacing: 0) { pinnedHeader(model) }
        .safeAreaInset(edge: .bottom) { if model.lastDeleted != nil { undoBar(model) } }
    }

    private func pinnedHeader(_ model: RoutineListModel) -> some View {
        VStack(spacing: Spacing.sm) {
            WorkoutHeader(title: dayTitle(.wide), shortTitle: dayTitle(.abbreviated)) { headerControls }
            if !model.routines.isEmpty {
                CapsulePicker(items: WorkoutTab.allCases, selection: $tab, title: \.titleKey) { "workout-tab-\($0.rawValue)" }
            }
        }
        // A bar, like the system's: past this size the day, the streak and the tabs no longer fit beside each other.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.xs)
        // Black below the picker too, so a scrolled title is gone before it touches the capsule.
        .padding(.bottom, Spacing.sm)
        .background { WorkoutHeaderFade() }
    }

    @ViewBuilder
    private var headerControls: some View {
        // Weeks in words, no flame: the flame counts days (Calories, rewards) and the two must not look alike.
        let streak = today?.facts?.streakWeeks ?? 0
        // Bare, like the streak and the XP on the food page.
        Button { router.push(.weeklySummary) } label: {
            HStack(spacing: Spacing.xs) {
                // "0 weeks" says nothing; the button still opens the week.
                if streak > 0 {
                    Image(systemName: "calendar").font(DSFont.headline).foregroundStyle(StreakFlame.fireGradient)
                    Text("workout.streak.weeks \(streak)").font(DSFont.headline.monospacedDigit()).foregroundStyle(DSColor.textPrimary)
                } else {
                    Image(systemName: "calendar").font(DSFont.icon(.regular)).foregroundStyle(DSColor.textPrimary)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, Spacing.xs)
            .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum)
            // Last, so that the button is as wide as its words and they never reach the glass beside it.
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(streak > 0 ? Text("workout.streak.a11y \(streak)") : Text("weekly.title"))
        .accessibilityHint(streak > 0 ? Text("weekly.title") : Text(verbatim: ""))
        .accessibilityIdentifier("workout-streak")
        // Two buttons on one piece of glass.
        HStack(spacing: 0) {
            Button { router.push(.history) } label: { barGlyph("clock.arrow.circlepath") }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(Text("history.title"))
                .accessibilityIdentifier("workout-history")
            Menu {
                Button { router.push(.create) } label: { Label("routine.list.new", systemImage: "plus") }
                Button { cardioRequest = CardioRequest() } label: { Label("cardio.add", systemImage: "figure.run") }
                Button { router.push(.templates) } label: { Label("routine.list.templates", systemImage: "square.grid.2x2") }
                Button { router.push(.exerciseLibrary) } label: { Label("workout.library", systemImage: "books.vertical") }
            } label: {
                barGlyph("ellipsis")
            }
            .accessibilityLabel(Text("workout.more"))
            .accessibilityIdentifier("workout-menu")
        }
        .dsControlGlass(Capsule())
    }

    private func barGlyph(_ symbol: String) -> some View {
        Image(systemName: symbol).font(DSFont.icon(.regular)).foregroundStyle(DSColor.onGlass)
            .frame(width: HitTarget.minimum + Spacing.xs, height: HitTarget.minimum)
            .contentShape(Rectangle())
    }

    private func dayTitle(_ weekday: Date.FormatStyle.Symbol.Weekday) -> Text {
        let month: Date.FormatStyle.Symbol.Month = weekday == .wide ? .wide : .abbreviated
        return Text(verbatim: Date().formatted(.dateTime.weekday(weekday).month(month).day().locale(locale)))
    }

    // MARK: - Today

    @ViewBuilder
    private func todayTab(_ model: RoutineListModel) -> some View {
        let week = WorkoutWeek.make(
            today: Date(), calendar: .current, routines: model.routines,
            dayByWeekday: model.plan.dayByWeekday, trainedDays: today?.trainedDays ?? []
        )
        let selected = week.days.first { $0.weekday == pickedWeekday } ?? week.today
        let art = TrainingArt.assign(model.routines, items: items)
        let routines = weekOrdered(model.routines, plan: model.plan)
        let hero = selected.flatMap { heroDay(for: $0, week: week, routines: model.routines) }
        let isUnplanned = week.plannedCount == 0
        PagePair {
            scoreDial
            if selected != nil {
                DayHeadline(planned: hero)
                    .padding(.horizontal, Spacing.md)
                    .id(hero?.day.id)
                    .transition(.opacity)
                    .opacity(knowsToday ? 1 : 0)
            }
            // On a wide window it fills the column under the dial.
            if isWide, selected != nil, knowsToday { summary }
        } second: {
            if let selected {
                WeekStrip(week: week, selected: selected.weekday, onSelect: pick).padding(.horizontal, Spacing.md)
            }
            if let selected, knowsToday {
                DayStartButton(
                    day: hero?.day, isDone: selected.trained && !isUnplanned, choices: WorkoutChoice.all(in: routines), art: art,
                    onOpen: { if let hero { router.push(.routineDay(routineId: hero.routine.id, dayId: hero.day.id)) } },
                    onPick: { router.push(.routineDay(routineId: $0.routine.id, dayId: $0.day.id)) },
                    onCardio: { cardioRequest = CardioRequest() }
                )
                .padding(.horizontal, Spacing.md)
                if let streak = today?.facts?.streak, streak.restedLastWeek { RestWeekNote(weeks: streak.weeks).padding(.horizontal, Spacing.md) }
                if let hero, selected.isToday, !selected.trained, let rest = today?.recovery(for: hero.day, in: model.routines), !rest.tired.isEmpty {
                    DayRecoveryNote(
                        recovery: rest, now: .now,
                        onAlternative: { router.push(.routineDay(routineId: $0.routineId, dayId: $0.dayId)) }, onOpen: openRecovery
                    )
                    .padding(.horizontal, Spacing.md)
                    .id(hero.day.id)
                    .transition(.opacity)
                }
                if let hero, !hero.day.exercises.isEmpty {
                    DayExercises(routine: hero.routine, day: hero.day, names: today?.names ?? [:], items: items, targets: targets)
                        .padding(.horizontal, Spacing.md)
                        .id(hero.day.id)
                        .transition(.opacity)
                        .dsAnimation(DSMotion.state, value: targets)
                        .task(id: TargetReload(day: hero.day, data: container.dataRevision, unit: container.unitRevision)) {
                            targets = await container.nextTargets(for: hero.day)
                        }
                }
                if !isWide { summary }
            }
            if knowsToday {
                // No spacing of its own: the invitation and the goals bring the gap above them only when they are there.
                VStack(spacing: 0) {
                    CardioSection(showsAdd: hero != nil)
                    RecapInvite(trainedDays: today?.trainedDays ?? [])
                    GoalsSection()
                }
                .padding(.horizontal, Spacing.md)
            }
        }
    }

    @ViewBuilder private var summary: some View {
        if let today, let facts = today.facts {
            TodaySummary(facts: facts, weeklySets: today.weeklySets, highlights: today.highlights, onSets: openProgress)
                .padding(.horizontal, Spacing.md)
        }
    }

    private func openProgress() {
        container.requestedAnalysis = .progress
        container.requestedTab = .analysis
    }

    private func openRecovery() {
        container.requestedLens = .recovery
        container.requestedTab = .analysis
    }

    private func pick(_ day: WorkoutWeek.Day) {
        withMotion(DSMotion.move) { pickedWeekday = day.isToday ? nil : day.weekday }
    }

    /// The day to show for a strip day: what the weekly plan puts there; for today without a weekly plan at all,
    /// the next day of the active program (`TodayModel.plan`).
    private func heroDay(
        for day: WorkoutWeek.Day, week: WorkoutWeek, routines: [RoutineSnapshot]
    ) -> (routine: RoutineSnapshot, day: RoutineDaySnapshot)? {
        if let planned = day.planned { return lookup(routineId: planned.routineId, dayId: planned.dayId, in: routines) }
        guard day.isToday, week.plannedCount == 0, case .planned(let next)? = today?.plan else { return nil }
        return lookup(routineId: next.routineId, dayId: next.dayId, in: routines)
    }

    private func lookup(routineId: UUID, dayId: UUID, in routines: [RoutineSnapshot]) -> (routine: RoutineSnapshot, day: RoutineDaySnapshot)? {
        guard let routine = routines.first(where: { $0.id == routineId }),
              let day = routine.days.first(where: { $0.id == dayId }) else { return nil }
        return (routine, day)
    }

    @ViewBuilder
    private var scoreDial: some View {
        Group {
            if let today, knowsToday {
                StrengthScoreDial(model: today)
            } else if !knowsToday {
                // The dial itself, which then fills.
                ScoreGauge(score: nil) { EmptyView() }.frame(maxWidth: 300).frame(maxWidth: .infinity).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.sm)
    }

    // MARK: - No program yet

    /// The program that fits as a photograph, and beside each other the two other ways to begin: an own program, or the history
    /// from another app.
    private var emptyBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if case .suggestion(let program)? = today?.plan {
                HeroWords(title: "workout.suggested.title", message: "workout.suggested.message")
                Button { router.push(.template(id: program.templateId)) } label: {
                    PhotoCard(
                        art: .full, title: program.name,
                        subtitle: LocalizedText.text("template.summary \(program.daysPerWeek) \(program.minutes)", locale: locale),
                        titleFont: DSFont.numericLarge
                    )
                    .frame(height: typeSize.isAccessibilitySize ? 280 : 208)
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityHidden(true)  // the button under it says and does the same
                WorkoutActionButton("workout.suggested.open") { router.push(.template(id: program.templateId)) }
                    .accessibilityIdentifier("workout-suggested")
                AdaptiveRow(spacing: Spacing.sm) {
                    WorkoutQuietButton(title: "workout.suggested.own", size: .half) { router.push(.create) }
                        .accessibilityIdentifier("workout-create")
                    importButton
                }
            } else {
                HeroWords(title: "workout.empty.title")
                WorkoutActionButton("workout.create.button", systemImage: "plus") { router.push(.create) }
                    .accessibilityIdentifier("workout-create")
                importButton
            }
        }
    }

    @ViewBuilder private var importButton: some View {
        if (today?.facts?.finishedWorkouts ?? 0) == 0 {
            WorkoutQuietButton(title: "import.empty.button", size: .half) { container.importRequest = ImportRequest() }
                .accessibilityIdentifier("workout-import")
        }
    }

    // MARK: - Programs

    private func programsTab(_ model: RoutineListModel) -> some View {
        let art = TrainingArt.assign(model.routines, items: items)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Spacing.sm)) : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return VStack(spacing: Spacing.sm + 4) {
            ForEach(weekOrdered(model.routines, plan: model.plan)) { routine in
                programCard(routine, art: routine.days.first.flatMap { art[$0.id] } ?? .full, model: model)
            }
            layout {
                WorkoutQuietButton(title: "routine.list.new", systemImage: "plus") { router.push(.create) }
                    .accessibilityIdentifier("workout-create")
                WorkoutQuietButton(title: "routine.list.templates", systemImage: "square.grid.2x2") { router.push(.templates) }
                    .accessibilityIdentifier("workout-templates")
            }
            .padding(.top, Spacing.sm)
        }
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.sm)
    }

    private func programCard(_ routine: RoutineSnapshot, art: TrainingArt, model: RoutineListModel) -> some View {
        NavigationLink(value: Self.destination(of: routine)) {
            PhotoCard(
                art: art, title: routine.name, subtitle: programMeta(routine, plan: model.plan),
                badge: model.plan.activeRoutineId == routine.id ? "routine.badge.active" : nil, titleFont: DSFont.numericLarge
            )
            .frame(height: typeSize.isAccessibilitySize ? 280 : 208)
        }
        .buttonStyle(PressScaleStyle())
        .zoomSource(Self.destination(of: routine), art: art)
        .accessibilityIdentifier("program-card-\(routine.name)")
        .overlay(alignment: .topTrailing) { programMenu(routine, model: model).padding(Spacing.sm) }
    }

    private func programMenu(_ routine: RoutineSnapshot, model: RoutineListModel) -> some View {
        Menu {
            Button { model.setActive(routine.id) } label: { Label("routine.action.setActive", systemImage: "checkmark.circle") }
            Button { Task { await model.duplicate(routine.id, name: "\(routine.name) 2") } } label: {
                Label("routine.action.duplicate", systemImage: "plus.square.on.square")
            }
            Button(role: .destructive) { Task { await model.delete(routine.id) } } label: {
                Label("routine.action.delete", systemImage: "trash")
            }
            .tint(DSColor.error)
        } label: {
            MenuGlyph()
        }
        .accessibilityLabel("routine.action.more")
        .accessibilityIdentifier("program-menu-\(routine.name)")
    }

    /// "6 exercises · Mon, Thu" (the weekdays the plan gives its days).
    private func programMeta(_ routine: RoutineSnapshot, plan: RoutinePlanStore) -> String {
        let count = routine.days.count == 1
            ? LocalizedText.text("routine.day.exerciseCount \(routine.exerciseCount)", locale: locale)
            : [
                LocalizedText.text("template.chip.days \(routine.days.count)", locale: locale),
                LocalizedText.text("routine.day.exerciseCount \(routine.exerciseCount)", locale: locale),
            ].joined(separator: " · ")
        var calendar = Calendar.current
        calendar.locale = locale
        let weekdays = Set(routine.days.flatMap { plan.weekdays(of: $0.id) })
        let ordered = (0..<7).map { ($0 + 1) % 7 + 1 }.filter(weekdays.contains)
        let names = ordered.map { calendar.shortWeekdaySymbols[$0 - 1] }
        // Template programs are already named "Push · Mon"; don't repeat the day underneath.
        guard !names.isEmpty, !names.allSatisfy({ routine.name.localizedCaseInsensitiveContains($0) }) else { return count }
        return count + " · " + names.joined(separator: ", ")
    }

    /// Programs in the order the week meets them (first planned weekday); unplanned ones keep their order at the end.
    private func weekOrdered(_ routines: [RoutineSnapshot], plan: RoutinePlanStore) -> [RoutineSnapshot] {
        // Monday first, like the strip of the week.
        func position(_ routine: RoutineSnapshot) -> Int {
            let weekdays = routine.days.flatMap { plan.weekdays(of: $0.id) }
            return weekdays.map { ($0 + 5) % 7 }.min() ?? 7
        }
        return routines.enumerated()
            .sorted { (position($0.element), $0.offset) < (position($1.element), $1.offset) }
            .map(\.element)
    }

    /// A one-day program opens its day (the exercise list with Start Workout); a longer one opens the program.
    static func destination(of routine: RoutineSnapshot) -> WorkoutRoute {
        if routine.days.count == 1, let day = routine.days.first { return .routineDay(routineId: routine.id, dayId: day.id) }
        return .routine(id: routine.id)
    }

    private func undoBar(_ model: RoutineListModel) -> some View {
        HStack {
            Text("routine.deleted.message").font(DSFont.subheadline)
            Spacer()
            Button("routine.action.undo") { Task { await model.undoDelete() } }
                .font(DSFont.subheadline.weight(.semibold))
                .accessibilityIdentifier("routine-undo-delete")
        }
        .padding(Spacing.md)
        .dsSurface(Capsule())
        .padding(.horizontal, Spacing.md)
        .task(id: model.lastDeleted?.id) {
            try? await Task.sleep(for: .seconds(6))
            model.dismissUndo()
        }
    }
}

/// What makes the next targets of a program day reload: the day itself, new data, or another weight unit.
struct TargetReload: Hashable {
    let rows: [UUID]
    let data: AppContainer.DataRevision
    let unit: Int

    init(day: RoutineDaySnapshot, data: AppContainer.DataRevision, unit: Int) {
        rows = day.exercises.map(\.id)
        self.data = data
        self.unit = unit
    }
}

/// The two halves of the Workout tab.
enum WorkoutTab: String, CaseIterable, Identifiable {
    case today, programs
    var id: String { rawValue }

    var titleKey: LocalizedStringKey {
        switch self {
        case .today: "workout.tab.today"
        case .programs: "routine.list.title"
        }
    }
}
