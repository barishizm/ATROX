import DataKit
import DesignSystem
import SwiftUI

/// A finished workout (P042): exercises, sets, records, notes; edit mode for set values, adding and removing; delete
/// (with undo in the list), repeat and convert to a program.
struct WorkoutDetailView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let workoutId: UUID
    @Environment(AppContainer.self) private var container
    @Environment(ActiveWorkoutPresenter.self) private var presenter
    @Environment(\.dismiss) private var dismiss
    @State private var model: WorkoutDetailModel?
    @State private var unavailable = false
    @State private var editingSet: SetEdit?
    @State private var nameText = ""
    @State private var notesText = ""
    @State private var confirmsDelete = false
    @State private var naming = false
    @State private var programName = ""
    @State private var adding = false
    @State private var notice: LocalizedStringKey?
    @State private var repeatBlocked = false
    /// The exercise whose removal is being asked about: it takes its sets and records along.
    @State private var removing: WorkoutExerciseSnapshot?
    @State private var items: [String: ExerciseListItem] = [:]
    @State private var dayPictures: [UUID: TrainingArt] = [:]
    @State private var shift = ScrollShift()
    /// Bottom edge of the header on the screen before any scrolling: how tall the photograph is.
    @State private var heroHeight: CGFloat = 480
    @Environment(\.locale) private var locale

    struct SetEdit: Identifiable {
        let setId: UUID
        let weightText: String
        let repsText: String
        let type: SetType
        let isTimed: Bool
        var id: UUID { setId }
    }

    var body: some View {
        Group {
            if let model {
                content(model)
            } else if unavailable {
                ErrorState(message: "history.error") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .navigationTitle("history.detail.title")
        .toolbar(removing: .title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .screenIdentifier("workout-detail-root")
    }

    private func prepare() async {
        guard model == nil else { return }
        guard let context = await container.makeHistoryContext() else {
            unavailable = true
            return
        }
        unavailable = false
        let created = WorkoutDetailModel(id: workoutId, context: context, events: container.historyEvents)
        model = created
        items = await container.exerciseItems()
        dayPictures = await container.dayPictures(items: items)
        await created.load()
        nameText = created.workout?.name ?? ""
        notesText = created.workout?.notes ?? ""
    }

    @ViewBuilder
    private func content(_ model: WorkoutDetailModel) -> some View {
        if model.isLoading {
            LoadingState()
        } else if let workout = model.workout {
            loaded(workout, model: model)
        } else {
            EmptyState(systemImage: "questionmark.circle", title: "history.detail.missing.title", message: "history.detail.missing.message")
        }
    }

    /// The photograph and the log under it.
    private func page(_ workout: WorkoutSnapshot, model: WorkoutDetailModel) -> some View {
        List {
            heroSection(workout, model: model)
            Group {
                headerSection(workout, model: model)
                ForEach(workout.exercises) { exercise in exerciseSection(exercise, model: model) }
                if model.isEditing {
                    Section { Button("history.addExercise", systemImage: "plus") { adding = true }.accessibilityIdentifier("history-add-exercise") }
                }
                actionsSection(workout, model: model)
            }
            .workoutListRow()
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Spacing.lg)
        .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, y in shift.move(to: y, height: heroHeight) }
        .background(alignment: .top) {
            if !model.isEditing {
                ListHeroPicture(art: TrainingArt.of(workout, items: items, days: dayPictures), height: heroHeight, shift: shift).transition(.opacity)
            }
        }
        .barsOnPhoto(!model.isEditing && shift.isUnderBars)
        .photoScroll()
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
    }

    private func loaded(_ workout: WorkoutSnapshot, model: WorkoutDetailModel) -> some View {
        page(workout, model: model)
        .toolbar {
            DSToolbarItem(placement: .topBarTrailing) {
                Button(model.isEditing ? "history.done" : "history.edit") {
                    if model.isEditing { Task { await model.saveDetails(name: nameText, notes: notesText) } }
                    model.isEditing.toggle()
                }
                .accessibilityIdentifier("history-edit-toggle")
            }
        }
        .onChange(of: model.wasDeleted) { if model.wasDeleted { dismiss() } }
        // Sets are saved as they are changed; going back without "Done" must not lose the name and the notes either.
        .onDisappear {
            guard model.isEditing, !model.wasDeleted else { return }
            Task { await model.saveDetails(name: nameText, notes: notesText) }
        }
        .confirmationDialog(
            "history.removeExercise.confirm \(removing.map { model.name(of: $0.ref) } ?? "")",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing
        ) { exercise in
            Button("history.removeExercise", role: .destructive) { Task { await model.removeExercise(exercise.id) } }
        } message: { exercise in
            Text("history.removeExercise.message \(exercise.sets.count)")
        }
        .sheet(item: $editingSet) { edit in
            SetEditSheet(edit: edit, unitSymbol: model.context.unit.symbol) { weight, reps, type in
                let saved = await model.saveSet(edit.setId, weightText: weight, repsText: reps, type: type, isTimed: edit.isTimed)
                if saved { editingSet = nil }
            } delete: {
                await model.removeSet(edit.setId)
                editingSet = nil
            }
        }
        .sheet(isPresented: $adding) {
            NavigationStack {
                LibraryView(onAdd: { ids in
                    adding = false
                    Task { for id in ids { await model.addExercise(ActiveWorkoutView.ref(id)) } }
                })
            }
        }
        .alert("history.convert.title", isPresented: $naming) {
            TextField("history.convert.placeholder", text: $programName)
            Button("history.convert.create") {
                Task {
                    let name = programName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }
                    if await model.convertToRoutine(name: name, dayName: LocalizedText.text("history.convert.day", locale: locale)) {
                        notice = "history.convert.done"
                    }
                }
            }
            Button("workout.cancel.keep", role: .cancel) {}
        }
        .alert("history.repeat.blocked", isPresented: $repeatBlocked) { Button("workout.ok", role: .cancel) {} }
        .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("workout.ok", role: .cancel) {}
        }
        .alert("workout.error.title", isPresented: Binding(get: { model.errorKey != nil }, set: { if !$0 { model.errorKey = nil } })) {
            Button("workout.ok", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(model.errorKey ?? "history.error"))
        }
    }

    // MARK: Sections

    /// Name, date and figures on the photograph; while editing, the fields below take over.
    @ViewBuilder
    private func heroSection(_ workout: WorkoutSnapshot, model: WorkoutDetailModel) -> some View {
        if !model.isEditing {
            Section {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text(verbatim: model.context.title(of: workout))
                        .dsHero(.title).foregroundStyle(DSColor.textPrimary)
                        .lineLimit(2).minimumScaleFactor(0.5)
                        .accessibilityAddTraits(.isHeader)
                    Text(workout.startedAt, format: .dateTime.weekday().day().month().year().hour().minute())
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    if workout.isTold {
                        Text("history.told.detail").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        AdaptiveRow(spacing: Spacing.sm) {
                            Group {
                                WorkoutFigure(value: model.durationText, label: "summary.duration")
                                WorkoutFigure(value: "\(model.setCount)", label: "summary.sets")
                                WorkoutFigure(value: model.workDone.value, label: model.workDone.isRepetitions ? "summary.reps" : "summary.volume")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.top, Spacing.sm)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 168)
                // The row's rounded corner would cut into the last line.
                .padding(.bottom, Spacing.md)
                .environment(\.colorScheme, .dark)
                .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).maxY }) { [shift] bottom in
                    heroHeight = bottom + shift.y
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private func headerSection(_ workout: WorkoutSnapshot, model: WorkoutDetailModel) -> some View {
        Section {
            if model.isEditing {
                TextField("summary.name.placeholder", text: $nameText).textLimit(TextLimit.name, $nameText)
                    .accessibilityIdentifier("history-name")
                TextField("summary.notes.placeholder", text: $notesText, axis: .vertical).lineLimit(2...6)
                    .textLimit(TextLimit.workoutNotes, $notesText)
                    .accessibilityIdentifier("history-notes")
            } else if let notes = workout.notes {
                Text(verbatim: notes).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
            if !workout.isTold { feelingRow(workout, model: model) }
        }
    }

    private func feelingRow(_ workout: WorkoutSnapshot, model: WorkoutDetailModel) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return layout {
            Text("summary.feeling")
            if !typeSize.isAccessibilitySize { Spacer() }
            HStack(spacing: 0) { ForEach(1...5, id: \.self) { value in
                let isOn = (workout.rating ?? 0) >= value
                Button {
                    Haptics.play(.light)
                    Task { await model.setRating(workout.rating == value ? nil : value) }
                } label: {
                    Image(systemName: isOn ? "star.fill" : "star")
                        .foregroundStyle(isOn ? DSColor.accent : DSColor.textTertiary)
                        .frame(width: 36, height: HitTarget.minimum)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("summary.feeling.value \(value)")
                .accessibilityAddTraits(workout.rating == value ? .isSelected : [])
            } }
        }
        // Said here: a list hands its rows a font of its own, which does not follow the limit below.
        .font(DSFont.body)
        // Five stars are one line; larger they are wider than the card.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        // The stars bring the height of a finger; the last one ends where the other rows do.
        .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Spacing.md + 4, bottom: Spacing.xs, trailing: Spacing.sm + 4))
    }

    private func exerciseSection(_ exercise: WorkoutExerciseSnapshot, model: WorkoutDetailModel) -> some View {
        Section {
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                // Working sets are counted; the others carry their letter.
                let number = exercise.sets.prefix(index + 1).count { $0.input.setType == .working }
                setRow(set, number: number, model: model)
            }
            if model.isEditing {
                Button("history.addSet", systemImage: "plus.circle") { Task { await model.addSet(to: exercise.id) } }
                    .accessibilityIdentifier("history-add-set")
            }
        } header: {
            HStack {
                WorkoutLink(route: .exerciseHistory(id: HistoryContext.id(of: exercise.ref))) {
                    HStack(spacing: Spacing.sm + 4) {
                        ExerciseThumbnail(fileName: items[HistoryContext.id(of: exercise.ref)]?.thumbnailName, size: 52, radius: Radius.md)
                        Text(verbatim: model.name(of: exercise.ref)).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                            .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                if model.isEditing {
                    Button(role: .destructive) {
                        if exercise.sets.isEmpty { Task { await model.removeExercise(exercise.id) } } else { removing = exercise }
                    } label: {
                        Image(systemName: "trash").frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum, alignment: .trailing)
                    }
                    .accessibilityLabel("history.removeExercise")
                    .accessibilityIdentifier("history-remove-exercise")
                }
            }
            .textCase(nil)
            .padding(.bottom, Spacing.xs)
        }
    }

    private func setRow(_ set: SetSnapshot, number: Int, model: WorkoutDetailModel) -> some View {
        let working = set.input.setType == .working
        return Button {
            guard model.isEditing else { return }
            Haptics.play(.light)
            editingSet = SetEdit(
                setId: set.id, weightText: model.editableWeight(set.input.weightKg),
                repsText: "\(set.input.durationSeconds ?? set.input.reps)", type: set.input.setType,
                isTimed: set.input.isTimed
            )
        } label: {
            HStack {
                Text(verbatim: working ? "\(number)" : set.input.setType.letter(locale)).font(DSFont.numericSmall)
                    .foregroundStyle(DSColor.textSecondary).frame(minWidth: 24, alignment: .leading)
                AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                    FigureText(model.context.setText(set.input)).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(set.input.isCompleted ? DSColor.textPrimary : DSColor.textTertiary)
                    if let kind = model.recordKinds[set.id]?.first { recordMark(kind) }
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    if let rir = set.input.repsLeft {
                        Text("history.rir \(RirScale.label(rir, locale: locale))").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if model.isEditing {
                    Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // A set opens only while the page is being edited; until then it is a line to read, not a button that does nothing.
        .allowsHitTesting(model.isEditing)
        .accessibilityRemoveTraits(model.isEditing ? [] : .isButton)
        // Two steps on purpose: a full swipe would delete the set with no way back.
        .swipeActions(allowsFullSwipe: false) {
            if model.isEditing {
                SwipeDeleteButton("history.delete") { Task { await model.removeSet(set.id) } }
            }
        }
        .accessibilityIdentifier("history-set-row")
    }

    /// The trophy, and what was beaten where the line has room for the words.
    private func recordMark(_ kind: RecordKind) -> some View {
        let label = Label(ActiveWorkoutView.recordName(kind), systemImage: "trophy.fill").lineLimit(1)
        return ViewThatFits(in: .horizontal) {
            label
            label.labelStyle(.iconOnly)
        }
        .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.highlight)
        .accessibilityIdentifier("history-set-record")
    }

    private func actionsSection(_ workout: WorkoutSnapshot, model: WorkoutDetailModel) -> some View {
        Section {
            if !workout.isTold {
                Button("history.repeat", systemImage: "arrow.counterclockwise") {
                    Task {
                        if await presenter.startRepeating(workout, container: container) == false { repeatBlocked = true }
                    }
                }
                .accessibilityIdentifier("history-repeat")
                Button("history.convert", systemImage: "list.bullet.rectangle") {
                    programName = workout.name ?? ""
                    naming = true
                }
                .accessibilityIdentifier("history-convert")
            }
            Button(role: .destructive) { confirmsDelete = true } label: {
                Label {
                    Text("history.delete")
                } icon: {
                    Image(systemName: "trash").foregroundStyle(DSColor.error)
                }
            }
            .confirmationDialog("history.delete.confirm", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("history.delete", role: .destructive) {
                    Task { await model.delete(title: model.context.title(of: workout)) }
                }
            } message: {
                Text("history.delete.message")
            }
            .accessibilityIdentifier("history-delete")
        }
    }
}

/// Edits one set: weight, reps and type; can also remove it.
private struct SetEditSheet: View {
    let edit: WorkoutDetailView.SetEdit
    let unitSymbol: String
    let save: (String, String, SetType) async -> Void
    let delete: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var weight: String
    @State private var reps: String
    @State private var type: SetType
    @FocusState private var focus: String?

    init(
        edit: WorkoutDetailView.SetEdit, unitSymbol: String, save: @escaping (String, String, SetType) async -> Void,
        delete: @escaping () async -> Void
    ) {
        self.edit = edit
        self.unitSymbol = unitSymbol
        self.save = save
        self.delete = delete
        _weight = State(initialValue: edit.weightText)
        _reps = State(initialValue: edit.repsText)
        _type = State(initialValue: edit.type)
    }

    var body: some View {
        NavigationStack {
            WorkoutForm {
                HStack {
                    Text("history.set.weight \(unitSymbol)")
                    TextField("0", text: $weight).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        .focused($focus, equals: "weight")
                        .accessibilityIdentifier("history-set-weight")
                }
                .contentShape(Rectangle())
                .onTapGesture { focus = "weight" }
                HStack {
                    Text(edit.isTimed ? "workout.field.seconds" : "history.set.reps")
                    TextField("0", text: $reps).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        .focused($focus, equals: "reps")
                        .accessibilityIdentifier("history-set-reps")
                }
                .contentShape(Rectangle())
                .onTapGesture { focus = "reps" }
                Picker("history.set.type", selection: $type) {
                    Text("history.set.type.working").tag(SetType.working)
                    Text("history.set.type.warmup").tag(SetType.warmup)
                    Text("history.set.type.drop").tag(SetType.drop)
                    Text("history.set.type.failure").tag(SetType.failure)
                }
                Button("history.delete", role: .destructive) { Task { await delete() } }
            }
            .keyboardSteps(["weight", "reps"], focus: $focus)
            .navigationTitle("history.set.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                DSToolbarItem(placement: .cancellationAction) { Button("workout.cancel.keep") { dismiss() } }
                DSToolbarItem(placement: .confirmationAction, role: .primary) {
                    Button("workout.note.save") { Task { await save(weight, reps, type) } }
                        .accessibilityIdentifier("history-set-save")
                }
            }
        }
        .flatSheet([.medium])
    }
}
