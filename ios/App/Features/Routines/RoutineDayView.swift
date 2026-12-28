import DataKit
import DesignSystem
import SwiftUI

/// The exercises of one routine day (P033): add from the library, drag to reorder, swipe to delete or duplicate,
/// group into supersets, tap to edit the targets. Every change is saved at once; the toolbar undoes the last ones.
struct RoutineDayView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let routineId: UUID
    let dayId: UUID
    @Environment(AppContainer.self) private var container
    @Environment(ActiveWorkoutPresenter.self) private var presenter
    @Environment(\.locale) private var locale
    @State private var model: RoutineEditorModel?
    @State private var failed = false
    @State private var editMode: EditMode = .inactive
    @State private var selection: Set<UUID> = []
    @State private var editing: RoutineExerciseSnapshot?
    @State private var picking = false
    @State private var dayName = ""
    @State private var renaming = false
    /// What to load next on each exercise, by routine row.
    @State private var targets: [UUID: String] = [:]
    /// Whether the muscles of the day still rest.
    @State private var recovery: DayRecovery?
    @State private var isStarting = false
    @State private var shift = ScrollShift()
    /// Bottom edge of the header on the screen before any scrolling: how tall the photograph is.
    @State private var heroHeight: CGFloat = 340

    var body: some View {
        Group {
            if let model {
                content(model)
            } else if failed {
                ErrorState(message: "routine.error.load") { Task { await prepare() } }
            } else {
                OpeningState()
            }
        }
        .workoutScreen()
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .screenIdentifier("routine-day-root")
    }

    private var languageCode: String { locale.language.languageCode?.identifier == "tr" ? "tr" : "en" }

    private func prepare() async {
        failed = false
        guard let made = await container.makeRoutineEditorModel(routineId: routineId) else {
            failed = true
            return
        }
        made.languageCode = languageCode
        model = made
        await made.load()
        dayName = made.day(dayId)?.name ?? ""
    }

    @ViewBuilder
    private func content(_ model: RoutineEditorModel) -> some View {
        switch model.loadState {
        case .loading: OpeningState()
        case .failed: ErrorState(message: "routine.error.load") { Task { await model.load() } }
        case .missing:
            EmptyState(systemImage: "questionmark.circle", title: "routine.missing.title", message: "routine.missing.message")
        case .loaded:
            if let day = model.day(dayId) {
                list(day, model: model)
            } else {
                EmptyState(systemImage: "questionmark.circle", title: "routine.missing.title", message: "routine.missing.message")
            }
        }
    }

    private func list(_ day: RoutineDaySnapshot, model: RoutineEditorModel) -> some View {
        List(selection: $selection) {
            Section {
                header(day)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .selectionDisabled()
            if let recovery, !recovery.tired.isEmpty, !editMode.isEditing {
                Section { DayRecoveryNote(recovery: recovery, now: .now) }
                    .listRowInsets(EdgeInsets(top: Spacing.sm, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .selectionDisabled()
            }
            Section {
                if day.exercises.isEmpty {
                    MascotState(
                        pose: .lift, title: "routine.day.empty.title", message: "routine.day.empty.message"
                    )
                    .listRowBackground(Color.clear)
                    .selectionDisabled()
                }
                ForEach(Array(day.exercises.enumerated()), id: \.element.id) { index, exercise in
                    row(exercise, index: index, day: day, model: model)
                        .listRowSeparator(index == 0 ? .hidden : .automatic, edges: .top)
                }
                .onMove { source, destination in
                    Task { await model.moveExercises(dayId: dayId, from: source, to: destination) }
                }
            } header: {
                listHeader(day)
            }
            .workoutListRow()
            .listSectionSeparator(.hidden)
            if !day.exercises.isEmpty { muscleSection(day, model: model) }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Spacing.xs)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, y in shift.move(to: y, height: heroHeight) }
        .background(alignment: .top) { ListHeroPicture(art: art(of: day, model: model), height: heroHeight, shift: shift) }
        .barsOnPhoto(shift.isUnderBars)
        .photoScroll()
        .environment(\.editMode, $editMode)
        .safeAreaInset(edge: .bottom, spacing: 0) { liveBar(day) }
        .task(id: TargetReload(day: day, data: container.dataRevision, unit: container.unitRevision)) {
            targets = await container.nextTargets(for: day)
            recovery = await container.dayRecovery(for: day)
        }
        .toolbar { toolbar(model, day: day) }
        .sheet(isPresented: $picking) {
            NavigationStack {
                LibraryView(onAdd: { ids in
                    picking = false
                    Task { await model.addExercises(dayId: dayId, itemIDs: ids) }
                })
            }
        }
        .sheet(item: $editing) { exercise in
            RoutineExerciseSheet(
                name: model.name(of: exercise.ref), input: exercise.input
            ) { input in
                Task { await model.update(exercise, with: input) }
            }
        }
        .alert("routine.day.rename", isPresented: $renaming) {
            TextField("routine.day.namePrompt", text: $dayName)
            Button("routine.action.cancel", role: .cancel) { dayName = Self.title(of: day, routine: model.routine) }
            Button("routine.action.ok") { commitName(model) }
        }
        .alert("routine.error.save", isPresented: Bindable(model).errorOccurred) {
            Button("routine.action.ok", role: .cancel) {}
        }
        .onChange(of: editMode) { _, mode in if !mode.isEditing { selection = [] } }
    }

    // MARK: Header, analysis, start

    /// The day's name and its figures on the photograph.
    private func header(_ day: RoutineDaySnapshot) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(verbatim: Self.title(of: day, routine: model?.routine))
                .dsHero(.title).foregroundStyle(DSColor.textPrimary)
                .lineLimit(2).minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            DayFigures(day: day).accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 176)
        .padding(.bottom, Spacing.lg)
        .environment(\.colorScheme, .dark)
        .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).maxY }) { [shift] bottom in
            heroHeight = bottom + shift.y
        }
    }

    private func art(of day: RoutineDaySnapshot, model: RoutineEditorModel) -> TrainingArt {
        TrainingArt.assign(model.routine?.days ?? [day]) { model.item(for: $0) }[day.id] ?? .full
    }

    /// The muscles the day works, shaded by how many sets reach them.
    private func muscleSection(_ day: RoutineDaySnapshot, model: RoutineEditorModel) -> some View {
        let muscles = Self.muscleSets(of: day) { model.item(for: $0)?.primaryMuscles ?? [] }
        return Section {
            AnatomyFigureView(intensities: MuscleIntensities.heatmap(muscles))
                .background { StageLight() }
                .frame(height: 280)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.sm)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("routine-day-analysis")
                .selectionDisabled()
        } header: {
            Text("summary.muscles").font(DSFont.title).foregroundStyle(DSColor.textPrimary).textCase(nil)
                .padding(.top, Spacing.md)
                .listRowInsets(EdgeInsets(top: Spacing.sm, leading: Spacing.xs, bottom: Spacing.sm + 4, trailing: Spacing.xs))
        }
        .listRowInsets(EdgeInsets(top: Spacing.md, leading: Spacing.md, bottom: Spacing.md, trailing: Spacing.md))
        .workoutListRow()
    }

    private func listHeader(_ day: RoutineDaySnapshot) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout())
        return layout {
            Text("routine.day.exercises.title")
                .font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            if !typeSize.isAccessibilitySize { Spacer() }
            Button { picking = true } label: {
                Label("routine.day.addExercises", systemImage: "plus").labelStyle(.titleAndIcon)
                }
                .buttonStyle(.dsGlass(.clear, size: .compact))
            .accessibilityIdentifier("routine-add-exercise")
        }
        .textCase(nil)
        .listRowInsets(EdgeInsets(top: Spacing.sm, leading: Spacing.xs, bottom: Spacing.sm + 4, trailing: Spacing.xs))
    }

    /// A one-day program is shown (and renamed) by the program's name, the one its card carries.
    static func title(of day: RoutineDaySnapshot, routine: RoutineSnapshot?) -> String {
        guard let routine, routine.days.count == 1 else { return day.name }
        return routine.name
    }

    /// "6 exercises · 71 min"
    static func summary(_ day: RoutineDaySnapshot, locale: Locale) -> String {
        let count = LocalizedText.text("routine.day.exerciseCount \(day.exercises.count)", locale: locale)
        let minutes = LocalizedText.text("routine.day.minutes \(estimatedMinutes(day))", locale: locale)
        return "\(count) · \(minutes)"
    }

    /// About 45 s of work per set plus the rest between sets (90 s when a target has none).
    nonisolated static func estimatedMinutes(_ day: RoutineDaySnapshot) -> Int {
        let seconds = day.exercises.reduce(0) { $0 + $1.input.targetSets * (45 + ($1.input.restSeconds ?? 90)) }
        return Int((Double(seconds) / 60).rounded())
    }

    /// Sets per muscle, counting each exercise's sets once for every primary muscle it trains.
    static func muscleSets(of day: RoutineDaySnapshot, muscles: (ExerciseRef) -> [String]) -> [Muscle: Double] {
        var result: [Muscle: Double] = [:]
        for exercise in day.exercises {
            for name in muscles(exercise.ref) {
                if let muscle = Muscle(rawValue: name) { result[muscle, default: 0] += Double(exercise.input.targetSets) }
            }
        }
        return result
    }

    @ToolbarContentBuilder
    private func toolbar(_ model: RoutineEditorModel, day: RoutineDaySnapshot) -> some ToolbarContent {
        DSToolbarItem(placement: .topBarTrailing) {
            Button { dayName = Self.title(of: day, routine: model.routine); renaming = true } label: {
                Image(systemName: "pencil")
            }
                .accessibilityLabel("routine.day.rename")
                .accessibilityIdentifier("routine-day-rename")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { editMode = editMode.isEditing ? .inactive : .active } label: {
                    Label(editMode.isEditing ? "routine.action.finishEdit" : "routine.action.reorder",
                          systemImage: "arrow.up.arrow.down")
                }
                .accessibilityIdentifier("routine-reorder")
                Button { Task { await model.undo() } } label: { Label("routine.action.undo", systemImage: "arrow.uturn.backward") }
                    .disabled(!model.canUndo)
                    .accessibilityIdentifier("routine-undo")
                NavigationLink(value: WorkoutRoute.routine(id: routineId)) {
                    Label("routine.day.programSettings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("routine-program-settings")
            } label: {
                MenuGlyph()
            }
            .accessibilityLabel("routine.action.more")
        }
        .sharedBackgroundVisibility(.hidden)
        if editMode.isEditing {
            ToolbarItem(placement: .bottomBar) {
                Button {
                    let ids = Array(selection)
                    selection = []
                    editMode = .inactive
                    Task { await model.makeSuperset(ids) }
                } label: {
                    Text("routine.superset.group \(selection.count)").frame(maxWidth: .infinity)
                }
                .buttonStyle(.dsGlass(.primary, size: .compact))
                .disabled(selection.count < 2)
                .accessibilityIdentifier("routine-make-superset")
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    // MARK: Rows

    private func row(
        _ exercise: RoutineExerciseSnapshot, index: Int, day: RoutineDaySnapshot, model: RoutineEditorModel
    ) -> some View {
        let group = exercise.input.supersetGroup
        let previous = index > 0 ? day.exercises[index - 1].input.supersetGroup : nil
        let next = index + 1 < day.exercises.count ? day.exercises[index + 1].input.supersetGroup : nil
        let joinsPrevious = group != nil && group == previous
        let joinsNext = group != nil && group == next
        return HStack(spacing: Spacing.md) {
            // The largest text needs the width for the name.
            if !typeSize.isAccessibilitySize { ExerciseThumbnail(fileName: model.item(for: exercise.ref)?.thumbnailName, size: 60) }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: model.name(of: exercise.ref))
                    .font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(typeSize.isAccessibilitySize ? 5 : 2)
                targetSummary(exercise)
                if let letter = model.supersetLetter(of: exercise, in: day), !joinsPrevious {
                    TagChip("routine.superset.badge \(letter)", style: .accent)
                }
            }
            Spacer(minLength: 0)
            if !editMode.isEditing {
                Button { editing = exercise } label: {
                    Image(systemName: "slider.horizontal.3").font(DSFont.icon(.regular)).foregroundStyle(DSColor.accent)
                        .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("routine.action.edit")
                .accessibilityIdentifier("routine-exercise-menu-\(index)")
            }
        }
        .contentShape(Rectangle())
        .background {
            // A hidden link keeps the whole row tappable without the list's disclosure chevron.
            NavigationLink(value: WorkoutRoute.exerciseHistory(id: HistoryContext.id(of: exercise.ref))) { EmptyView() }
                .opacity(0)
        }
        .padding(.vertical, Spacing.sm)
        .padding(.leading, group == nil ? 0 : Spacing.sm)
        .overlay(alignment: .leading) {
            if group != nil {
                Rectangle().fill(DSColor.accentFill).frame(width: 3)
                    .padding(.top, joinsPrevious ? 0 : Spacing.sm)
                    .padding(.bottom, joinsNext ? 0 : Spacing.sm)
                    .accessibilityHidden(true)
            }
        }
        .listRowInsets(EdgeInsets(top: 0, leading: Spacing.md, bottom: 0, trailing: Spacing.sm))
        .listRowSeparator(joinsNext ? .hidden : .visible)
        .tag(exercise.id)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { Task { await model.deleteExercise(exercise.id) } } label: {
                Label("routine.action.delete", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading) {
            Button { Task { await model.duplicateExercise(exercise.id) } } label: {
                Label("routine.action.duplicate", systemImage: "plus.square.on.square")
            }
            .tint(DSColor.swipeAction)
        }
        .contextMenu {
            Button { editing = exercise } label: { Label("routine.action.edit", systemImage: "slider.horizontal.3") }
            if group != nil {
                Button { Task { await model.leaveSuperset(exercise.id) } } label: {
                    Label("routine.superset.leave", systemImage: "link.badge.plus")
                }
            }
        }
        .accessibilityIdentifier("routine-exercise-\(index)")
    }

    /// "3 × 5–8 · 2 RiR", and below it what to load next.
    private func targetSummary(_ exercise: RoutineExerciseSnapshot) -> some View {
        let rir = exercise.input.targetRir.map { Double($0).formatted(.number.precision(.fractionLength(0...1)).locale(locale)) }
        return VStack(alignment: .leading, spacing: Spacing.xxs) {
            Group {
                if let rir {
                    Text("\(Text(verbatim: Self.setsAndReps(exercise.input))) · \(Text("routine.target.rir \(rir)"))")
                } else {
                    Text(verbatim: Self.setsAndReps(exercise.input))
                }
            }
            .font(DSFont.footnote).monospacedDigit().foregroundStyle(DSColor.textSecondary)
            if let target = targets[exercise.id] {
                Text("workout.target.value \(target)").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
            }
        }
        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The second way to train the day, next to picking an exercise and adding its sets: the live screen with every
    /// set pre-filled, the rest timer and the Lock Screen activity.
    @ViewBuilder
    private func liveBar(_ day: RoutineDaySnapshot) -> some View {
        // While a workout runs, the bar above the tabs opens it.
        if !editMode.isEditing, !day.exercises.isEmpty, !presenter.hasActiveWorkout {
            WorkoutActionButton("workout.start.live", systemImage: "play.fill", isLoading: isStarting) { startLive() }
            .accessibilityIdentifier("routine-day-live")
            .pinnedAction()
        }
    }

    private func startLive() {
        guard !isStarting else { return }
        isStarting = true
        Task {
            await presenter.start(routineId: routineId, dayId: dayId, container: container)
            isStarting = false
        }
    }

    static func repsText(_ input: RoutineExerciseInput) -> String? {
        switch (input.targetRepsMin, input.targetRepsMax) {
        case let (low?, high?): low == high ? "\(low)" : "\(low)–\(high)"
        case let (low?, nil): "\(low)+"
        case let (nil, high?): "≤\(high)"
        case (nil, nil): nil
        }
    }

    static func setsAndReps(_ input: RoutineExerciseInput) -> String {
        switch (input.targetRepsMin, input.targetRepsMax) {
        case let (low?, high?): low == high ? "\(input.targetSets) × \(low)" : "\(input.targetSets) × \(low)–\(high)"
        case let (low?, nil): "\(input.targetSets) × \(low)+"
        case let (nil, high?): "\(input.targetSets) × ≤\(high)"
        case (nil, nil): "\(input.targetSets) ×"
        }
    }

    static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }

    private func commitName(_ model: RoutineEditorModel) {
        let trimmed = dayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let single = model.routine?.days.count == 1
        Task {
            if single { await model.rename(trimmed, notes: model.routine?.notes) }
            await model.renameDay(dayId, to: trimmed)
        }
    }
}
