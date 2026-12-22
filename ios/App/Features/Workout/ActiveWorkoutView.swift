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
    @AppStorage(WorkoutPreferences.showRirKey) private var showsRir = true
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppContainer.self) private var container
    @State private var finishPrompt: FinishPrompt?
    @State private var confirmsCancel = false
    @State private var adding = false
    @State private var replacing: ActiveWorkoutModel.ExerciseCard?
    @State private var noting: ActiveWorkoutModel.ExerciseCard?
    @State private var noteText = ""
    @State private var history: ActiveWorkoutModel.ExerciseCard?
    @State private var plateTarget: PlateTarget?
    @State private var reordering = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                list
                    .allowsHitTesting(model.isActive)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        VStack(spacing: 0) {
                            if let undo = model.undo {
                                WorkoutUndoBar(undo: undo, model: model).dsTransition(.move(edge: .bottom).combined(with: .opacity))
                            }
                            if model.rest.isRunning { RestTimerView(timer: model.rest).dsTransition(.move(edge: .bottom)) }
                            if let editing = model.editing { WorkoutKeypadView(model: model, editing: editing) }
                        }
                        .dsAnimation(.snappy, value: model.undo?.id)
                        .dsAnimation(.snappy, value: model.rest.isRunning)
                    }
                    // The keypad takes half the screen; the set being edited moves into what is left.
                    .onChange(of: model.editing?.setId) { _, setId in
                        guard let setId else { return }
                        Task {
                            try? await Task.sleep(for: .milliseconds(120))
                            withMotion(.snappy) { proxy.scrollTo(setId, anchor: .center) }
                        }
                    }
                    // Back from the bar above the tabs, or after a restart: open where the workout is.
                    .task {
                        guard let next = nextSetId, model.exerciseId(ofSet: next) != model.cards.first?.id else { return }
                        proxy.scrollTo(next, anchor: .center)
                    }
                    // The next set of a superset, or of the next exercise, can be off the screen.
                    .onChange(of: nextSetId) { old, new in
                        guard let old, let new, model.exerciseId(ofSet: old) != model.exerciseId(ofSet: new) else { return }
                        withMotion(.snappy) { proxy.scrollTo(new, anchor: .center) }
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
        .task { await model.load() }
        .sheet(isPresented: Binding(
            get: { model.rest.showsPermissionPrimer }, set: { if !$0 { model.rest.declinePrimer() } }
        )) { RestNotificationPrimerView(timer: model.rest) }
        .onAppear { applyKeepAwake() }
        .onChange(of: keepAwake) { applyKeepAwake() }
        .onDisappear { WorkoutPreferences.setIdleTimerDisabled(false) }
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
        .sensoryFeedback(.success, trigger: model.recordCelebrations)
        .dsAnimation(.snappy, value: model.recordCelebrations)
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
                    Text("workout.empty.live.title").dsHero(size: 40).foregroundStyle(DSColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("workout.empty.live.message").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Spacing.lg)
                .workoutLiveRow()
            }
            ForEach(model.cards) { card in
                Section {
                    if let text = card.suggestionText {
                        Text(verbatim: text)
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .workoutLiveRow()
                            .accessibilityIdentifier("workout-suggestion")
                    }
                    columnHeads(card).workoutLiveRow()
                    ForEach(card.rows) { row in
                        setRow(row, card: card, isNext: row.id == next)
                            .workoutLiveRow()
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    Task { await model.removeSet(row.id) }
                                } label: { Label("workout.set.delete", systemImage: "trash") }
                            }
                    }
                    Button { Task { await model.addSet(to: card.id) } } label: {
                        HStack(spacing: Spacing.sm) {
                            Image(systemName: "plus").accessibilityHidden(true)
                            Text("workout.set.add")
                        }
                            .font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.accent)
                            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .workoutLiveRow()
                    .accessibilityIdentifier("workout-add-set")
                } header: {
                    header(card)
                }
            }
            Section {
                Button { adding = true } label: {
                    HStack(spacing: Spacing.sm) {
                        Image(systemName: "plus").accessibilityHidden(true)
                        Text("workout.exercise.add")
                    }
                        .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                        .background(model.cards.isEmpty ? DSColor.accentFill : .clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(model.cards.isEmpty ? .clear : DSColor.separator, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .workoutLiveRow()
                .accessibilityIdentifier("workout-add-exercise")
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 1)
        .scrollContentBackground(.hidden)
    }

    /// The set to do now.
    private var nextSetId: UUID? { model.currentSetId }

    // MARK: Exercise header

    private func header(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack {
                Text(verbatim: card.name).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2).textCase(nil)
                Spacer()
                Menu {
                    NavigationLink(value: WorkoutRoute.exerciseDetail(id: ActiveWorkoutModel.id(of: card.ref))) {
                        Label("workout.exercise.detail", systemImage: "info.circle")
                    }
                    Button { Task { await model.addWarmups(to: card.id) } } label: {
                        Label("warmup.add", systemImage: "flame")
                    }
                    .disabled(model.warmupPreview(forExercise: card.id).isEmpty)
                    Picker(selection: restChoice(card)) {
                        ForEach(restChoices(card), id: \.self) { Text(verbatim: RoutineDayView.clock($0)).tag($0) }
                    } label: {
                        Label("routine.field.rest", systemImage: "timer")
                        let time = RoutineDayView.clock(model.restSeconds(forExercise: card.id))
                        if model.restIsPlanned(card.id) { Text("workout.rest.planned \(time)") } else { Text(verbatim: time) }
                    }
                    .pickerStyle(.menu)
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
                    Divider()
                    Button { history = card } label: { Label("workout.exercise.history", systemImage: "clock.arrow.circlepath") }
                    Button { replacing = card } label: { Label("workout.exercise.replace", systemImage: "arrow.triangle.2.circlepath") }
                    Button {
                        noteText = card.notes ?? ""
                        noting = card
                    } label: { Label("workout.exercise.note", systemImage: "note.text") }
                    Button(role: .destructive) { Task { await model.removeExercise(card.id) } } label: {
                        Label("workout.exercise.remove", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: HitTarget.minimum, height: HitTarget.minimum)
                }
                .accessibilityLabel("workout.exercise.menu")
                .accessibilityIdentifier("workout-exercise-menu")
            }
            if let partners = model.partnerNames(of: card.id) {
                Label("workout.superset.with \(partners)", systemImage: "arrow.triangle.2.circlepath")
                    .font(DSFont.caption.weight(.semibold)).foregroundStyle(DSColor.accent).textCase(nil)
                    .lineLimit(2)
                    .accessibilityIdentifier("workout-superset")
            }
            if let notes = card.notes {
                Text(verbatim: notes).font(DSFont.caption).foregroundStyle(DSColor.textSecondary).textCase(nil)
            }
        }
        .padding(.bottom, Spacing.xs)
        .padding(.horizontal, Spacing.md)
        // Opaque: the header stays pinned while the sets scroll under it.
        .background(DSColor.background)
        .listRowInsets(EdgeInsets())
    }

    /// Fixed columns of a set row; what they leave over goes to "last time", which needs room for "102,5 × 12".
    private enum Column {
        static let badge = HitTarget.minimum
        static let weight: CGFloat = 70
        static let reps: CGFloat = 50
        static let rir = HitTarget.minimum
        static let gap: CGFloat = 4
    }

    private func restChoice(_ card: ActiveWorkoutModel.ExerciseCard) -> Binding<Int> {
        Binding(get: { model.restSeconds(forExercise: card.id) }, set: { seconds in Task { await model.setRest(card.id, seconds: seconds) } })
    }

    /// The usual steps, and the current time when it is none of them.
    private func restChoices(_ card: ActiveWorkoutModel.ExerciseCard) -> [Int] {
        Set(RestTimes.choices).union([model.restSeconds(forExercise: card.id)]).sorted()
    }

    /// The unit, and what is weighed where that is not the whole load: the score counts one dumbbell, and one side of a
    /// plate-loaded leg press.
    private func weightHead(_ card: ActiveWorkoutModel.ExerciseCard) -> Text {
        let unit = model.unit.symbol.uppercased()
        return switch model.item(of: card.ref)?.loadConvention {
        case "per_side": Text("workout.col.weight.side \(unit)")
        case "per_hand": Text("workout.col.weight.hand \(unit)")
        // Pull-ups, dips: only what hangs on the belt.
        case "bodyweight_plus": Text(verbatim: "+\(unit)")
        default: Text(verbatim: unit)
        }
    }

    @ViewBuilder
    private func columnHeads(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        if typeSize.isAccessibilitySize {
            Text("\(weightHead(card)) × \(Text("workout.col.reps"))").font(DSFont.overline).foregroundStyle(DSColor.textSecondary)
                .padding(.leading, HitTarget.minimum + Spacing.sm)
        } else {
            columnRow(card)
        }
    }

    private func columnRow(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        HStack(spacing: Column.gap) {
            Text("workout.col.set").frame(width: Column.badge)
            Text("workout.col.previous").frame(maxWidth: .infinity)
            weightHead(card).frame(width: Column.weight)
            Text("workout.col.reps").frame(width: Column.reps)
            if showsRir { Text("RIR").frame(width: Column.rir) }
            Color.clear.frame(width: HitTarget.minimum, height: 1)
        }
        .font(DSFont.overline).foregroundStyle(DSColor.textSecondary).textCase(nil)
        .lineLimit(1).minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    // MARK: Set row

    /// One line of the log. An open set shows its planned numbers in boxes; completing it drops the boxes, so the
    /// numbers read as written down. The set to do now has the bright check circle.
    private func setRow(_ row: ActiveWorkoutModel.SetRow, card: ActiveWorkoutModel.ExerciseCard, isNext: Bool) -> some View {
        let editingWeight = model.editing?.setId == row.id && model.editing?.keypad.field == .weight
        let editingReps = model.editing?.setId == row.id && model.editing?.keypad.field == .reps
        let index = card.rows.firstIndex(of: row) ?? 0
        return Group {
            if typeSize.isAccessibilitySize {
                // Two lines: the numbers and the check in reach of each other, then what they are compared with.
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Spacing.sm) {
                        typeMenu(row)
                        weightField(row, index: index, isEditing: editingWeight)
                        Text(verbatim: "×").font(DSFont.numericMedium).foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
                        repsField(row, index: index, isEditing: editingReps)
                        Spacer(minLength: 0)
                        checkButton(row, index: index, isNext: isNext)
                    }
                    HStack(spacing: Spacing.md) {
                        previous(row).fixedSize()
                        if showsRir { rirMenu(row) }
                    }
                    .padding(.leading, HitTarget.minimum + Spacing.sm)
                }
            } else {
                HStack(spacing: Column.gap) {
                    typeMenu(row)
                    previous(row).frame(maxWidth: .infinity)
                    weightField(row, index: index, isEditing: editingWeight)
                    repsField(row, index: index, isEditing: editingReps)
                    if showsRir { rirMenu(row) }
                    checkButton(row, index: index, isNext: isNext)
                }
            }
        }
        .frame(minHeight: HitTarget.button)
        .dsAnimation(.snappy(duration: 0.2), value: row.isCompleted)
        // VoiceOver: complete/undo and delete are reachable from the rotor without finding the small controls.
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text(row.isCompleted ? "workout.set.undo" : "workout.set.complete")) {
            Task { await model.toggleComplete(row.id) }
        }
        .accessibilityAction(named: Text("workout.set.delete")) { Task { await model.removeSet(row.id) } }
    }

    /// What this set was last time, or the record it just broke.
    @ViewBuilder
    private func previous(_ row: ActiveWorkoutModel.SetRow) -> some View {
        if let record = row.record {
            recordBadge(record, celebrations: model.recordCelebrations)
        } else {
            Text(verbatim: row.previousText ?? "—")
                .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                // Read with the weight, which it is there to compare with.
                .accessibilityHidden(true)
        }
    }

    private func showPlates(_ row: ActiveWorkoutModel.SetRow) {
        Haptics.play(.medium)
        plateTarget = PlateTarget(setId: row.id, weight: model.unit.value(fromKilograms: model.currentWeightKg(row.id)))
    }

    private func weightField(_ row: ActiveWorkoutModel.SetRow, index: Int, isEditing: Bool) -> some View {
        field(isEditing ? liveText(model.editing) : row.weightText, active: isEditing, row: row, width: Column.weight)
            .onTapGesture { Task { await model.beginEditing(row.id, field: .weight) } }
            .onLongPressGesture(minimumDuration: 0.4) { showPlates(row) }
            .accessibilityAction(named: "plates.title") { showPlates(row) }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("workout.field.weight \(model.unit.symbol)")
            .accessibilityValue(row.weightText)
            .accessibilityHint(row.previousText.map { Text("workout.field.previous \($0)") } ?? Text(verbatim: ""))
            .accessibilityIdentifier("set-weight-\(index)")
    }

    private func repsField(_ row: ActiveWorkoutModel.SetRow, index: Int, isEditing: Bool) -> some View {
        field(isEditing ? liveText(model.editing) : row.repsText, active: isEditing, row: row, width: Column.reps)
            .onTapGesture { Task { await model.beginEditing(row.id, field: .reps) } }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("workout.field.reps")
            .accessibilityValue(row.repsText)
            .accessibilityIdentifier("set-reps-\(index)")
    }

    private func checkButton(_ row: ActiveWorkoutModel.SetRow, index: Int, isNext: Bool) -> some View {
        Button {
            Haptics.play(row.isCompleted ? .light : .success)
            Task { await model.toggleComplete(row.id) }
        } label: {
            Image(systemName: row.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.system(.title, weight: isNext ? .semibold : .regular))
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(row.isCompleted ? DSColor.success : (isNext ? DSColor.accent : DSColor.textTertiary))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: HitTarget.minimum, height: HitTarget.button)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(row.isCompleted ? "workout.set.undo" : "workout.set.complete")
        .accessibilityIdentifier("set-complete-\(index)")
    }

    private func liveText(_ editing: ActiveWorkoutModel.Editing?) -> String {
        editing?.keypad.displayText(decimalSeparator: model.decimalSeparator) ?? ""
    }

    private func field(_ text: String, active: Bool, row: ActiveWorkoutModel.SetRow, width: CGFloat) -> some View {
        Text(verbatim: text)
            .font(DSFont.numericMedium)
            .foregroundStyle(active ? DSColor.onAccent : DSColor.textPrimary)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: typeSize.isAccessibilitySize ? nil : width)
            .frame(minWidth: width, minHeight: HitTarget.minimum)
            .background(
                active ? DSColor.accentFill : (row.isCompleted ? .clear : DSColor.field),
                in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
            )
            .contentShape(Rectangle())
    }

    private func typeMenu(_ row: ActiveWorkoutModel.SetRow) -> some View {
        Menu {
            ForEach(SetType.allCases, id: \.self) { type in
                Button { Task { await model.setType(row.id, type) } } label: {
                    if type == row.type { Label(Self.typeName(type), systemImage: "checkmark") } else { Text(Self.typeName(type)) }
                }
            }
        } label: {
            Text(verbatim: row.badge)
                .font(DSFont.headline)
                .foregroundStyle(row.type == .working ? DSColor.textPrimary : DSColor.accent)
                .frame(minWidth: Column.badge, minHeight: HitTarget.minimum)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("workout.set.type")
        .accessibilityValue(row.type == .working ? Text(verbatim: row.badge) : Text(Self.typeName(row.type)))
        .accessibilityIdentifier("set-type-\(row.badge)")
    }

    private func rirMenu(_ row: ActiveWorkoutModel.SetRow) -> some View {
        Menu {
            Button("workout.rir.none") { Task { await model.setRir(row.id, nil) } }
            ForEach(0...5, id: \.self) { value in
                Button(String(value)) { Task { await model.setRir(row.id, value) } }
            }
        } label: {
            // Without the column head above it, the number says what it is.
            Text(verbatim: (typeSize.isAccessibilitySize ? "RIR " : "") + (row.rir.map(String.init) ?? "–"))
                .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                .frame(minWidth: Column.rir, minHeight: HitTarget.minimum)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("RIR")
        .accessibilityValue(row.rir.map { Text(verbatim: String($0)) } ?? Text("workout.rir.none"))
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

extension View {
    /// A row of the live workout's log: straight on the black ground, full width, no separators.
    fileprivate func workoutLiveRow() -> some View {
        listRowInsets(EdgeInsets(top: 3, leading: Spacing.md, bottom: 3, trailing: Spacing.md))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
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
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("workout.cancel.keep") { replacing = nil } }
            .sharedBackgroundVisibility(.hidden) }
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
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("workout.ok") { history = nil } }
            .sharedBackgroundVisibility(.hidden) }
        }
        .flatSheet([.medium])
    }

    private func applyKeepAwake() { WorkoutPreferences.setIdleTimerDisabled(keepAwake) }
}

extension ActiveWorkoutView {
    // MARK: Finishing

    private func finish() {
        Task {
            guard let result = await model.finish() else { return }
            await presenter.finished(result, model: model, container: container)
        }
    }

    @ViewBuilder
    private func finishButtons(_ prompt: FinishPrompt) -> some View {
        switch prompt {
        case .confirm:
            Button("workout.finish.action") { finish() }
        case .openSets:
            Button("workout.finish.deleteAndFinish") { finish() }
            Button("workout.finish.goBack", role: .cancel) {}
        case .short:
            Button("workout.finish.save") { finish() }
            Button("workout.finish.discard", role: .destructive) { discard() }
            Button("workout.finish.goBack", role: .cancel) {}
        case .empty:
            Button("workout.finish.discard", role: .destructive) { discard() }
            Button("workout.finish.goBack", role: .cancel) {}
        }
    }

    private func discard() {
        Task {
            await model.cancel()
            presenter.ended()
        }
    }

    private static func finishTitle(_ prompt: FinishPrompt?) -> LocalizedStringKey {
        switch prompt {
        case .openSets(let count): "workout.finish.openSets.title \(count)"
        case .short: "workout.finish.short.title"
        case .empty: "workout.finish.empty.title"
        case .confirm, nil: "workout.finish.confirm"
        }
    }

    private static func finishMessage(_ prompt: FinishPrompt, completed: Int, total: Int) -> Text {
        switch prompt {
        case .confirm: Text("workout.finish.message \(completed) \(total)")
        case .openSets: Text("workout.finish.openSets.message")
        case .short(let open):
            if open > 0 { Text("workout.finish.short.messageOpen \(open)") } else { Text("workout.finish.short.message") }
        case .empty: Text("workout.finish.empty.message")
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { presenter.isPresented = false } label: { Image(systemName: "chevron.down") }
                .accessibilityLabel("workout.minimize")
                .accessibilityIdentifier("workout-minimize")
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .principal) {
            VStack(spacing: 0) {
                Group {
                    if model.title.isEmpty { Text("workout.title.default") } else { Text(verbatim: model.title) }
                }
                .font(DSFont.headline)
                HStack(spacing: Spacing.xs) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(verbatim: ActiveWorkoutFormat.clock(model.session.elapsed(at: context.date)))
                            .accessibilityIdentifier("workout-elapsed")
                    }
                    if model.totalSetCount > 0 {
                        Text(verbatim: "·").accessibilityHidden(true)
                        Text("workout.mini.sets \(model.completedSetCount) \(model.totalSetCount)")
                    }
                }
                .font(DSFont.caption).monospacedDigit().foregroundStyle(DSColor.textSecondary)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Toggle("settings.workout.keepAwake", isOn: $keepAwake)
                Button("workout.cancel.action", role: .destructive) { confirmsCancel = true }
            } label: { Image(systemName: "ellipsis.circle") }
                .confirmationDialog("workout.cancel.confirm", isPresented: $confirmsCancel, titleVisibility: .visible) {
                    Button("workout.cancel.action", role: .destructive) {
                        Task {
                            await model.cancel()
                            presenter.ended()
                        }
                    }
                }
                .accessibilityLabel("workout.more")
                .accessibilityIdentifier("workout-more")
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) {
            Button("workout.finish.action") { finishPrompt = model.finishPrompt() }
                .fontWeight(.semibold)
                .confirmationDialog(
                    Self.finishTitle(finishPrompt), isPresented: Binding(get: { finishPrompt != nil }, set: { if !$0 { finishPrompt = nil } }),
                    titleVisibility: .visible, presenting: finishPrompt
                ) { prompt in
                    finishButtons(prompt)
                } message: { prompt in
                    Self.finishMessage(prompt, completed: model.completedSetCount, total: model.totalSetCount)
                }
                .accessibilityIdentifier("workout-finish")
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
