import DataKit
import DesignSystem
import SwiftUI

/// The active workout screen (P036), built for one hand in the gym: pre-filled sets finish with one tap, numbers
/// come from a custom keypad, and the whole screen can be minimized while the workout keeps running.
struct ActiveWorkoutView: View {
    /// The set whose weight was long-pressed; opens the plate calculator.
    struct PlateTarget: Identifiable {
        let setId: UUID
        let weight: Double
        var id: UUID { setId }
    }

    let model: ActiveWorkoutModel
    let presenter: ActiveWorkoutPresenter
    @AppStorage(WorkoutPreferences.keepAwakeKey) private var keepAwake = true
    @AppStorage(WorkoutPreferences.showRirKey) var showsRir = true
    @Environment(\.dynamicTypeSize) var typeSize
    @Environment(\.locale) var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppContainer.self) private var container
    @State private var finishPrompt: FinishPrompt?
    /// Saving drops the sets that were not done; the log is gone from sight before it falls together.
    @State private var isClosing = false
    @State private var confirmsCancel = false
    @State private var adding = false
    @State private var replacing: ActiveWorkoutModel.ExerciseCard?
    @State private var noting: ActiveWorkoutModel.ExerciseCard?
    @State private var noteText = ""
    @State private var history: ActiveWorkoutModel.ExerciseCard?
    @State var plateTarget: PlateTarget?
    @State private var reordering = false
    @State private var showsRest = false
    /// What the bars and the keypad leave of the list: a pinned name takes about 130 points of it, a set 54.
    @State private var listHeight: CGFloat = 0
    @Environment(\.isWide) private var isWide

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                ScrollViewReader { proxy in
                    list
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                        .allowsHitTesting(model.isActive)
                        .safeAreaInset(edge: .top, spacing: 0) { progressLine }
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            VStack(spacing: 0) {
                                if let undo = model.undo {
                                    WorkoutUndoBar(undo: undo, model: model).dsTransition(.dsDock)
                                }
                                // With the keypad open the rest is a clock in its header; two bars would bury the list.
                                if model.rest.isRunning, model.editing == nil, !isWide {
                                    RestTimerView(timer: model.rest, next: model.upNextText) { showsRest = true }.dsTransition(.dsDock)
                                }
                                if showsFinishBar { finishBar.dsTransition(.dsDock) }
                                if let editing = model.editing { WorkoutKeypadView(model: model, editing: editing).dsTransition(.dsDock) }
                            }
                        }
                        // Outside the inset, so the list makes room in the same movement the bar arrives with.
                        .dsAnimation(DSMotion.move, value: model.undo?.id)
                        .dsAnimation(DSMotion.move, value: model.rest.isRunning)
                        .dsAnimation(DSMotion.move, value: model.editing != nil)
                        .dsAnimation(DSMotion.move, value: showsFinishBar)
                        .dsAnimation(DSMotion.move, value: model.cards.map { $0.rows.map(\.id) })
                        // The keypad takes half the screen; the set being edited moves into what is left.
                        .onChange(of: model.editing?.place) { _, place in
                            guard let setId = place?.setId else { return }
                            Task {
                                try? await Task.sleep(for: .milliseconds(120))
                                // The first sets fit above the keypad together with the name: centring cut the set before in half.
                                withMotion(DSMotion.move) { show(setId, with: proxy, fitting: Int((listHeight - 130) / 54)) }
                            }
                        }
                        // Back from the bar above the tabs, or after a restart: open where the workout is.
                        .task {
                            guard let next = nextSetId, model.exerciseId(ofSet: next) != model.cards.first?.id else { return }
                            show(next, with: proxy)
                        }
                        // The next set of a superset, or of the next exercise, can be off the screen.
                        .onChange(of: nextSetId) { old, new in
                            guard let old, let new, model.exerciseId(ofSet: old) != model.exerciseId(ofSet: new) else { return }
                            withMotion(DSMotion.move) { show(new, with: proxy) }
                        }
                        .opacity(isClosing ? 0 : 1)
                        .dsAnimation(DSMotion.state, value: isClosing)
                }
                // The phone lies open on the bench: the rest and the next set stand beside the log.
                if isWide, model.isActive, model.rest.isRunning || model.restNext != nil {
                    RestStage(timer: model.rest, next: model.restNext, unit: model.unit, counts: model.editing == nil)
                        .frame(width: 380).background { StageLight().ignoresSafeArea() }
                }
            }
            .workoutScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .navigationDestination(for: WorkoutRoute.self) { route in
                switch route {
                case .exerciseDetail(let id): ExerciseDetailView(exerciseID: id)
                case .exerciseHistory(let id): ExerciseHistoryView(exerciseID: id, allowsLogging: false)
                case .workoutDetail(let id): WorkoutDetailView(workoutId: id)
                default: EmptyView()
                }
            }
        }
        .environment(\.isInLiveWorkout, true)
        .task { await model.load() }
        .sheet(isPresented: Binding(
            get: { model.rest.showsPermissionPrimer }, set: { if !$0 { model.rest.declinePrimer() } }
        )) { RestNotificationPrimerView(timer: model.rest) }
        .sheet(isPresented: $showsRest) { RestStageView(timer: model.rest, next: model.restNext, unit: model.unit) }
        .onChange(of: scenePhase) { _, phase in if phase != .active { Task { await model.saveTyped() } } }
        .onChange(of: model.rest.isRunning) { _, isRunning in if !isRunning { showsRest = false } }
        .onChange(of: isWide) { if isWide { showsRest = false } }
        .onAppear { applyKeepAwake() }
        .onChange(of: keepAwake) { applyKeepAwake() }
        .onDisappear { WorkoutPreferences.setIdleTimerDisabled(false) }
        .sheet(item: $finishPrompt) { prompt in
            FinishWorkoutSheet(
                prompt: prompt, completed: model.completedSetCount, total: model.totalSetCount, finish: finish, discard: discard
            )
        }
        .sheet(isPresented: $adding) {
            NavigationStack {
                LibraryView(onAdd: { ids in
                    adding = false
                    Task {
                        for id in ids { await model.addExercise(Self.ref(id)) }
                    }
                })
            }
        }
        .sheet(item: $replacing) { card in replaceSheet(card) }
        .sheet(isPresented: $reordering) { ReorderExercisesSheet(model: model) }
        .sheet(item: $history) { card in historySheet(card) }
        .sheet(item: $plateTarget) { target in
            PlateCalculatorView(unit: model.unit, initialWeight: target.weight) { weight in
                Task { await model.applyPlateWeight(target.setId, displayWeight: weight) }
            }
            .presentationDetents([.large])
        }
        .alert("workout.note.title", isPresented: Binding(get: { noting != nil }, set: { if !$0 { noting = nil } })) {
            TextField("workout.note.placeholder", text: $noteText)
            Button("workout.note.save") {
                if let card = noting { Task { await model.setNotes(card.id, noteText) } }
                noting = nil
            }
            Button("workout.cancel.keep", role: .cancel) { noting = nil }
        }
        .alert("workout.record.confirm.title", isPresented: Binding(get: { model.recordToConfirm != nil }, set: { _ in })) {
            Button("workout.record.confirm.yes") { model.confirmRecord() }
            Button("workout.record.confirm.fix", role: .cancel) { Task { await model.reviseRecordSet() } }
        } message: {
            Text("workout.record.confirm.message")
        }
        .alert("workout.error.title", isPresented: Binding(get: { model.errorKey != nil }, set: { if !$0 { model.errorKey = nil } })) {
            Button("workout.ok", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(model.errorKey ?? "workout.error.generic"))
        }
        .screenIdentifier("active-workout-root")
    }

    // MARK: List

    private var list: some View {
        let next = nextSetId
        return List {
            if model.cards.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("workout.empty.live.title").dsHero(.title).foregroundStyle(DSColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("workout.empty.live.message").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Spacing.lg)
                .liveRow()
            }
            ForEach(model.cards) { card in
                Section {
                    ForEach(card.rows) { row in
                        setRow(row, card: card, isNext: row.id == next)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                SwipeDeleteButton("workout.set.delete") { Task { await model.removeSet(row.id) } }
                            }
                    }
                    addSetButton(card)
                } header: {
                    header(card)
                }
                .listSectionSpacing(model.joinsNext(card.id) ? 0 : Spacing.md)
            }
            Section {
                Button { adding = true } label: {
                    HStack(spacing: Spacing.sm) {
                        Image(systemName: "plus").accessibilityHidden(true)
                        Text("workout.exercise.add")
                    }
                }
                .buttonStyle(.dsGlass(model.cards.isEmpty ? .primary : .clear))
                .liveRow()
                .accessibilityIdentifier("workout-add-exercise")
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 1)
        .contentMargins(.top, Spacing.sm, for: .scrollContent)
        .scrollContentBackground(.hidden)
    }

    /// Brings a set into view with its exercise from the name down. Centred on the set alone, the exercise before stayed
    /// pinned above it as a header without its sets. A set far down a long exercise is centred all the same.
    private func show(_ setId: UUID, with proxy: ScrollViewProxy, fitting: Int = 5) {
        guard let rows = model.cards.first(where: { $0.rows.contains { $0.id == setId } })?.rows, let first = rows.first,
              let index = rows.firstIndex(where: { $0.id == setId }), index < fitting, !typeSize.isAccessibilitySize
        else {
            // With the RIR scale above the keys the middle of the list lies under the pinned name: the set goes right above the keypad.
            return proxy.scrollTo(setId, anchor: listHeight < 300 ? .bottom : .center)
        }
        proxy.scrollTo(first.id, anchor: .top)
    }

    /// The set to do now.
    private var nextSetId: UUID? { model.currentSetId }

    // MARK: Exercise header

    /// Stays pinned while the exercise's sets scroll: its name and what the columns are.
    private func header(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.sm + 4) {
                if !typeSize.isAccessibilitySize { ExerciseThumbnail(fileName: model.item(of: card.ref)?.thumbnailName, size: 52)
                    .overlay(alignment: .bottomTrailing) { doneMark(card) }
                }
                Text(verbatim: card.name).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(typeSize.isAccessibilitySize ? 4 : 2).textCase(nil).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                exerciseMenu(card)
            }
            .padding(.bottom, Spacing.xs)
            if let partners = model.partnerNames(of: card.id) {
                Label("workout.superset.with \(partners)", systemImage: "arrow.triangle.2.circlepath")
                    .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.accent).textCase(nil)
                    .lineLimit(2)
                    .accessibilityIdentifier("workout-superset")
            }
            // One hint at a time: for the exercise being done.
            if let hint = card.hintText, card.rows.contains(where: { $0.id == nextSetId }) {
                Text(verbatim: hint).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).textCase(nil)
                    .accessibilityLabel(card.suggestionText ?? hint)
                    .accessibilityIdentifier("workout-suggestion")
            }
            if let notes = card.notes {
                Text(verbatim: notes).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).textCase(nil)
                    // Pinned with the name: a long note must not cover the sets. All of it is behind "Note" in the menu.
                    .lineLimit(2)
            }
            columnHeads(card).padding(.top, Spacing.sm)
        }
        .padding(.top, Spacing.sm + 4)
        .padding(.bottom, Spacing.xs)
        .padding(.leading, Spacing.md + Self.cardInset)
        .padding(.trailing, Spacing.md)
        // Opaque: the header stays pinned while the sets scroll under it.
        .background {
            DSColor.background.overlay { Self.cardGround(top: followsPartner(card.id) ? 0 : Radius.lg) }
        }
        .overlay(alignment: .leading) { supersetBar(card, top: followsPartner(card.id) ? 0 : Radius.lg) }
        .listRowInsets(EdgeInsets())
    }

    /// Every set of the exercise is behind.
    @ViewBuilder
    private func doneMark(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        let isDone = !card.rows.isEmpty && card.rows.allSatisfy(\.isCompleted)
        ZStack {
            if isDone {
                Image(systemName: "checkmark.circle.fill").font(DSFont.icon(.large, weight: .regular)).symbolRenderingMode(.palette)
                    .foregroundStyle(DSColor.background, DSColor.success)
                    .background(DSColor.surface, in: Circle())
                    .offset(x: 6, y: 6)
                    .dsTransition(.scale.combined(with: .opacity))
            }
        }
        .dsAnimation(DSMotion.celebrate, value: isDone)
        .accessibilityHidden(true)
    }

    /// What is needed in a full gym first, then what is set up once, then what takes something away.
    private func exerciseMenu(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        Menu {
            Section {
                Button { replacing = card } label: { Label("workout.exercise.replace", systemImage: "arrow.triangle.2.circlepath") }
                Button { history = card } label: { Label("workout.exercise.history", systemImage: "clock.arrow.circlepath") }
                Button {
                    noteText = card.notes ?? ""
                    noting = card
                } label: { Label("workout.exercise.note", systemImage: "note.text") }
                NavigationLink(value: WorkoutRoute.exerciseDetail(id: ActiveWorkoutModel.id(of: card.ref))) {
                    Label("workout.exercise.detail", systemImage: "info.circle")
                }
            }
            Section {
                Picker(selection: restChoice(card)) {
                    ForEach(restChoices(card), id: \.self) { Text(verbatim: RoutineDayView.clock($0)).tag($0) }
                } label: {
                    Label("routine.field.rest", systemImage: "timer")
                    let time = RoutineDayView.clock(model.restSeconds(forExercise: card.id))
                    if model.restIsPlanned(card.id) { Text("workout.rest.planned \(time)") } else { Text(verbatim: time) }
                }
                .pickerStyle(.menu)
                Button { Task { await model.addWarmups(to: card.id) } } label: {
                    Label("warmup.add", systemImage: "flame")
                }
                .disabled(model.warmupPreview(forExercise: card.id).isEmpty)
                if let next = model.supersetCandidate(for: card.id) {
                    Button { Task { await model.supersetWithNext(card.id) } } label: {
                        Label("workout.superset.make \(next)", systemImage: "arrow.triangle.swap")
                    }
                }
                if model.partnerNames(of: card.id) != nil {
                    Button { Task { await model.leaveSuperset(card.id) } } label: {
                        Label("routine.superset.leave", systemImage: "arrow.triangle.branch")
                    }
                }
                if model.cards.count > 1 {
                    Button { reordering = true } label: { Label("workout.exercise.reorder", systemImage: "arrow.up.arrow.down") }
                }
            }
            Section {
                Button(role: .destructive) { Task { await model.removeExercise(card.id) } } label: {
                    Label("workout.exercise.remove", systemImage: "trash")
                }
                .tint(DSColor.error)  // the bin takes the app's white tint otherwise, beside a red word
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: HitTarget.minimum, height: HitTarget.minimum)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("workout.exercise.menu")
        .accessibilityIdentifier("workout-exercise-menu")
    }

    private func restChoice(_ card: ActiveWorkoutModel.ExerciseCard) -> Binding<Int> {
        Binding(get: { model.restSeconds(forExercise: card.id) }, set: { seconds in Task { await model.setRest(card.id, seconds: seconds) } })
    }

    /// The usual steps, and the current time when it is none of them.
    private func restChoices(_ card: ActiveWorkoutModel.ExerciseCard) -> [Int] {
        Set(RestTimes.choices).union([model.restSeconds(forExercise: card.id)]).sorted()
    }

    static func typeName(_ type: SetType) -> LocalizedStringKey {
        switch type {
        case .warmup: "workout.type.warmup"
        case .working: "workout.type.working"
        case .drop: "workout.type.drop"
        case .failure: "workout.type.failure"
        }
    }

    static func ref(_ id: String) -> ExerciseRef {
        UUID(uuidString: id).map(ExerciseRef.custom) ?? .catalog(id)
    }
}

extension ActiveWorkoutView {
    // MARK: Sheets

    private func replaceSheet(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        let similar = model.similarExercises(to: card.ref)
        return NavigationStack {
            List {
                if !similar.isEmpty {
                    Section("workout.replace.similar") {
                        ForEach(similar) { item in
                            Button(item.name(languageCode: model.languageCode)) {
                                replacing = nil
                                Task { await model.replaceExercise(card.id, with: Self.ref(item.id)) }
                            }
                        }
                    }
                }
                Section {
                    NavigationLink("workout.replace.browse") {
                        LibraryView(onAdd: { ids in
                            replacing = nil
                            if let id = ids.first { Task { await model.replaceExercise(card.id, with: Self.ref(id)) } }
                        }, singleSelection: true)
                    }
                }
            }
            .navigationTitle("workout.exercise.replace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { DSToolbarItem(placement: .topBarLeading) { Button("workout.cancel.keep") { replacing = nil } } }
        }
    }

    private func historySheet(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        let last = model.session.previous[card.id] ?? []
        return NavigationStack {
            List {
                if last.isEmpty {
                    Text("workout.history.empty").foregroundStyle(DSColor.textSecondary)
                } else {
                    Section("workout.history.last") {
                        ForEach(Array(last.enumerated()), id: \.offset) { index, input in
                            HStack {
                                Text(verbatim: "\(index + 1)").foregroundStyle(DSColor.textSecondary)
                                Spacer()
                                Text(verbatim: model.targetText(input)).monospacedDigit()
                            }
                        }
                    }
                }
            }
            .navigationTitle(Text(verbatim: card.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { DSToolbarItem(placement: .topBarTrailing, role: .primary) { Button("workout.ok") { history = nil } } }
        }
        .flatSheet([.medium])
    }

    private func applyKeepAwake() { WorkoutPreferences.setIdleTimerDisabled(keepAwake) }
}

extension ActiveWorkoutView {
    // MARK: Finishing

    private func finish() {
        guard !isClosing else { return }
        isClosing = true
        Task {
            // As long as `DSMotion.state`: the log is dark by the time the open sets go.
            try? await Task.sleep(for: .milliseconds(200))
            guard let result = await model.finish() else { return isClosing = false }
            await presenter.finished(result, model: model, container: container)
        }
    }

    private func discard() {
        Task {
            await model.cancel()
            presenter.ended()
        }
    }

    // MARK: Toolbar

    /// One mark per set, grouped by exercise: full when done, half lit for the one to do now.
    private var progressLine: some View {
        HStack(spacing: Spacing.sm) {
            ForEach(model.cards) { card in
                HStack(spacing: 3) {
                    ForEach(card.rows) { row in
                        Capsule().fill(row.isCompleted ? DSColor.success : (row.id == nextSetId ? DSColor.accent.opacity(0.5) : DSColor.surfaceOverlay))
                    }
                }
            }
        }
        .frame(height: 5)
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.xs)
        .padding(.bottom, Spacing.sm)
        .background(DSColor.background)
        .dsAnimation(DSMotion.move, value: model.completedSetCount)
        .accessibilityHidden(true)
    }

    /// Everything is logged: the last step gets the thumb's place. Finishing early stays in the corner.
    private var showsFinishBar: Bool { model.isActive && model.allSetsAreDone && model.editing == nil && !model.rest.isRunning }

    private var finishBar: some View {
        WorkoutActionButton("workout.finish.full", systemImage: "checkmark") { finishPrompt = model.finishPrompt() }
            .accessibilityIdentifier("workout-finish-all")
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .dockGround(DSColor.background)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        DSToolbarItem(placement: .topBarLeading) {
            Button { presenter.isPresented = false } label: { Image(systemName: "chevron.down") }
                .disabled(isClosing)
                .accessibilityLabel("workout.minimize")
                .accessibilityIdentifier("workout-minimize")
        }
        // At the leading edge in every state: centred, it was pushed aside by the two controls on the right.
        ToolbarItem(placement: .topBarLeading) {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if model.title.isEmpty { Text("workout.title.default") } else { Text(verbatim: model.title) }
                }
                .font(DSFont.headline).lineLimit(1)
                HStack(spacing: Spacing.xs) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(verbatim: ActiveWorkoutFormat.clock(model.session.elapsed(at: context.date)))
                            .accessibilityIdentifier("workout-elapsed")
                    }
                    if model.totalSetCount > 0 {
                        Text(verbatim: "·").accessibilityHidden(true)
                        Text("workout.mini.sets \(model.completedSetCount) \(model.totalSetCount)")
                            .contentTransition(.numericText())
                            .dsAnimation(DSMotion.state, value: model.completedSetCount)
                    }
                }
                .font(DSFont.footnote).monospacedDigit().foregroundStyle(DSColor.textSecondary)
            }
            .fixedSize()
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Toggle("settings.workout.keepAwake", isOn: $keepAwake)
                Button("workout.cancel.action", role: .destructive) { confirmsCancel = true }
            } label: { MenuGlyph() }
                .confirmationDialog("workout.cancel.confirm", isPresented: $confirmsCancel, titleVisibility: .visible) {
                    Button("workout.cancel.action", role: .destructive) { discard() }
                }
                .accessibilityLabel("workout.more")
                .accessibilityIdentifier("workout-more")
        }
        .sharedBackgroundVisibility(.hidden)
        DSToolbarItem(placement: .topBarTrailing, role: .primary) {
            Button("workout.finish.action") { finishPrompt = model.finishPrompt() }
                .fontWeight(.semibold)
                .accessibilityIdentifier("workout-finish")
        }
    }
}
