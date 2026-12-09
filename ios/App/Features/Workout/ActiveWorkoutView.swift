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
    @Environment(\.scenePhase) private var scenePhase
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

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.cards) { card in
                    Section {
                        ForEach(card.rows) { row in
                            setRow(row, card: card)
                                .listRowInsets(EdgeInsets(top: 2, leading: Spacing.md, bottom: 2, trailing: Spacing.md))
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        Task { await model.removeSet(row.id) }
                                    } label: { Label("workout.set.delete", systemImage: "trash") }
                                }
                        }
                        Button { Task { await model.addSet(to: card.id) } } label: {
                            Label("workout.set.add", systemImage: "plus")
                        }
                        .accessibilityIdentifier("workout-add-set")
                    } header: {
                        header(card)
                    }
                }
                Section {
                    Button { adding = true } label: { Label("workout.exercise.add", systemImage: "plus.circle.fill") }
                        .accessibilityIdentifier("workout-add-exercise")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .workoutScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    RestTimerView(timer: model.rest)
                    if let editing = model.editing { WorkoutKeypadView(model: model, editing: editing) }
                }
            }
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
        .onChange(of: scenePhase) {
            Task { await model.rest.scenePhaseChanged(active: scenePhase == .active) }
        }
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
        .accessibilityIdentifier("active-workout-root")
    }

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
        ToolbarItem(placement: .principal) {
            VStack(spacing: 0) {
                Group {
                    if model.title.isEmpty { Text("workout.title.default") } else { Text(verbatim: model.title) }
                }
                .font(DSFont.headline)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(verbatim: ActiveWorkoutFormat.clock(model.session.elapsed(at: context.date)))
                        .font(DSFont.caption).monospacedDigit().foregroundStyle(DSColor.textSecondary)
                        .accessibilityIdentifier("workout-elapsed")
                }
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
    }

    // MARK: Exercise header

    private func header(_ card: ActiveWorkoutModel.ExerciseCard) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack {
                if card.supersetGroup != nil {
                    Image(systemName: "link").foregroundStyle(DSColor.accent).accessibilityLabel("workout.superset")
                }
                Text(verbatim: card.name).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    .textCase(nil)
                Spacer()
                Menu {
                    NavigationLink(value: WorkoutRoute.exerciseDetail(id: ActiveWorkoutModel.id(of: card.ref))) {
                        Label("workout.exercise.detail", systemImage: "info.circle")
                    }
                    Button { Task { await model.addWarmups(to: card.id) } } label: {
                        Label("warmup.add", systemImage: "flame")
                    }
                    .disabled(model.warmupPreview(forExercise: card.id).isEmpty)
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
            if let notes = card.notes {
                Text(verbatim: notes).font(DSFont.caption).foregroundStyle(DSColor.textSecondary).textCase(nil)
            }
            if let text = card.suggestionText {
                Label { Text(verbatim: text) } icon: { Image(systemName: "chart.line.uptrend.xyaxis") }
                    .font(DSFont.caption).foregroundStyle(DSColor.accent).textCase(nil)
                    .accessibilityIdentifier("workout-suggestion")
            }
            if !typeSize.isAccessibilitySize { columnHeads }
        }
    }

    private var columnHeads: some View {
        HStack(spacing: Spacing.sm) {
            Text("workout.col.set").frame(width: 44)
            // The column only gets what the fixed-width fields leave over: too narrow for a word, so a symbol stands in.
            Image(systemName: "clock.arrow.circlepath")
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text("workout.col.previous"))
            Text(verbatim: model.unit.symbol.uppercased()).frame(width: 72)
            Text("workout.col.reps").frame(width: 56)
            if showsRir { Text("RIR").frame(width: 44) }
            Color.clear.frame(width: HitTarget.button)
        }
        .font(DSFont.overline).foregroundStyle(DSColor.textTertiary).textCase(nil)
    }

    // MARK: Set row

    private func setRow(_ row: ActiveWorkoutModel.SetRow, card: ActiveWorkoutModel.ExerciseCard) -> some View {
        let editingWeight = model.editing?.setId == row.id && model.editing?.keypad.field == .weight
        let editingReps = model.editing?.setId == row.id && model.editing?.keypad.field == .reps
        let tint = row.isCompleted ? DSColor.textPrimary : DSColor.textSecondary
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return layout {
            typeMenu(row)
            if let record = row.record {
                recordBadge(record, celebrations: model.recordCelebrations)
            } else {
                Text(verbatim: row.previousText ?? "—")
                    .font(DSFont.callout).foregroundStyle(DSColor.textTertiary).monospacedDigit()
                    .frame(maxWidth: .infinity)
            }
            labeled(model.unit.symbol) { field(editingWeight ? liveText(model.editing) : row.weightText, active: editingWeight, tint: tint, width: 72)
                .onTapGesture { Task { await model.beginEditing(row.id, field: .weight) } }
                .onLongPressGesture(minimumDuration: 0.4) {
                    Haptics.play(.medium)
                    plateTarget = PlateTarget(setId: row.id, weight: model.unit.value(fromKilograms: model.currentWeightKg(row.id)))
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("workout.field.weight \(model.unit.symbol)")
                .accessibilityValue(row.weightText)
                .accessibilityIdentifier("set-weight-\(card.rows.firstIndex(of: row) ?? 0)") }
            labeled(nil) { field(editingReps ? liveText(model.editing) : row.repsText, active: editingReps, tint: tint, width: 56)
                .onTapGesture { Task { await model.beginEditing(row.id, field: .reps) } }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("workout.field.reps")
                .accessibilityValue(row.repsText)
                .accessibilityIdentifier("set-reps-\(card.rows.firstIndex(of: row) ?? 0)") }
            if showsRir { rirMenu(row) }
            Button {
                Haptics.play(row.isCompleted ? .light : .success)
                Task { await model.toggleComplete(row.id) }
            } label: {
                Image(systemName: row.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title)
                    .foregroundStyle(row.isCompleted ? DSColor.success : DSColor.textTertiary)
                    .frame(width: HitTarget.button, height: HitTarget.button)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.isCompleted ? "workout.set.undo" : "workout.set.complete")
            .accessibilityIdentifier("set-complete-\(card.rows.firstIndex(of: row) ?? 0)")
        }
        .frame(minHeight: HitTarget.button)
        .listRowBackground(row.isCompleted ? DSColor.success.opacity(0.12) : nil)
        // VoiceOver: complete/undo and delete are reachable from the rotor without finding the small controls.
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text(row.isCompleted ? "workout.set.undo" : "workout.set.complete")) {
            Task { await model.toggleComplete(row.id) }
        }
        .accessibilityAction(named: Text("workout.set.delete")) { Task { await model.removeSet(row.id) } }
    }

    /// At accessibility text sizes the column heads are hidden, so each field carries its own visible caption.
    @ViewBuilder
    private func labeled<Content: View>(_ unitSymbol: String?, @ViewBuilder content: () -> Content) -> some View {
        if typeSize.isAccessibilitySize {
            HStack(spacing: Spacing.sm) {
                if let unitSymbol {
                    Text(verbatim: unitSymbol.uppercased()).font(DSFont.overline).foregroundStyle(DSColor.textTertiary)
                } else {
                    Text("workout.col.reps").font(DSFont.overline).foregroundStyle(DSColor.textTertiary).textCase(nil)
                }
                content()
            }
        } else {
            content()
        }
    }

    private func liveText(_ editing: ActiveWorkoutModel.Editing?) -> String {
        editing?.keypad.displayText(decimalSeparator: model.decimalSeparator) ?? ""
    }

    private func field(_ text: String, active: Bool, tint: Color, width: CGFloat) -> some View {
        Text(verbatim: text)
            .font(DSFont.numericMedium)
            .foregroundStyle(active ? DSColor.onAccent : tint)
            .frame(minWidth: width, minHeight: HitTarget.button - 8)
            .fixedSize(horizontal: true, vertical: false)
            .background(active ? DSColor.accentFill : DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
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
                .frame(minWidth: 44, minHeight: HitTarget.minimum)
        }
        .accessibilityLabel("workout.set.type")
        .accessibilityIdentifier("set-type-\(row.badge)")
    }

    private func rirMenu(_ row: ActiveWorkoutModel.SetRow) -> some View {
        Menu {
            Button("workout.rir.none") { Task { await model.setRir(row.id, nil) } }
            ForEach(0...5, id: \.self) { value in
                Button(String(value)) { Task { await model.setRir(row.id, value) } }
            }
        } label: {
            Text(verbatim: row.rir.map(String.init) ?? "–")
                .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                .frame(minWidth: 44, minHeight: HitTarget.minimum)
        }
        .accessibilityLabel("RIR")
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
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("workout.cancel.keep") { replacing = nil } } }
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
                                Text(verbatim: "\(model.previousText(input)) \(model.unit.symbol)").monospacedDigit()
                            }
                        }
                    }
                }
            }
            .navigationTitle(Text(verbatim: card.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("workout.ok") { history = nil } } }
        }
        .presentationDetents([.medium])
    }

    private func applyKeepAwake() { WorkoutPreferences.setIdleTimerDisabled(keepAwake) }
}
