import DataKit
import DesignSystem
import SwiftUI

/// One program (P033): name, active choice, days, weekly plan and the live weekly set count per muscle.
struct RoutineEditorView: View {
    let routineId: UUID
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var model: RoutineEditorModel?
    @State private var failed = false
    @State private var name = ""
    @State private var addingDay = false
    @State private var newDayName = ""
    @State private var editMode: EditMode = .inactive
    @State private var shift = ScrollShift()
    @State private var heroHeight: CGFloat = 320
    @FocusState private var nameFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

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
        .navigationTitle("routine.editor.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .screenIdentifier("routine-editor-root")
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
        name = made.routine?.name ?? ""
    }

    @ViewBuilder
    private func content(_ model: RoutineEditorModel) -> some View {
        switch model.loadState {
        case .loading: OpeningState()
        case .failed: ErrorState(message: "routine.error.load") { Task { await model.load() } }
        case .missing:
            EmptyState(systemImage: "questionmark.circle", title: "routine.missing.title", message: "routine.missing.message")
        case .loaded:
            if let routine = model.routine { editor(routine, model: model) }
        }
    }

    private func editor(_ routine: RoutineSnapshot, model: RoutineEditorModel) -> some View {
        List {
            Section { header(routine, model: model) }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            Group {
                if !model.emptyDays.isEmpty {
                    Section {
                        ForEach(model.emptyDays) { day in
                            Label("routine.warning.emptyDay \(day.name)", systemImage: "exclamationmark.triangle.fill")
                                .font(DSFont.subheadline).foregroundStyle(DSColor.warning)
                        }
                    }
                    .accessibilityIdentifier("routine-empty-day-warning")
                }
                daysSection(routine, model: model)
                weekSection(routine, model: model)
                Section {
                    Toggle("routine.editor.active", isOn: Binding(get: { model.isActive }, set: { model.setActive($0) }))
                        .accessibilityIdentifier("routine-active-toggle")
                }
                volumeSection(model)
            }
            .workoutListRow()
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, y in shift.move(to: y, height: heroHeight) }
        .background(alignment: .top) { ListHeroPicture(art: art(of: routine, model: model), height: heroHeight, shift: shift) }
        .barsOnPhoto(shift.isUnderBars)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, $editMode)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task {
                        await model.undo()
                        // The field keeps its own text; left as it was, it would save the undone name again.
                        name = model.routine?.name ?? name
                    }
                } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(!model.canUndo)
                    .accessibilityLabel("routine.action.undo")
                    .accessibilityIdentifier("routine-undo")
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .topBarTrailing) {
                Button(editMode.isEditing ? "routine.action.finishEdit" : "routine.action.reorder") {
                    editMode = editMode.isEditing ? .inactive : .active
                }
                .accessibilityIdentifier("routine-reorder")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .alert("routine.day.newTitle", isPresented: $addingDay) {
            TextField("routine.day.namePrompt", text: $newDayName)
            Button("routine.action.cancel", role: .cancel) {}
            Button("routine.day.add") { addDay(model, routine: routine) }
        }
        .alert("routine.error.save", isPresented: Bindable(model).errorOccurred) {
            Button("routine.action.ok", role: .cancel) {}
        }
        // Return ends the editing too; saving there as well took two steps of Undo.
        .onChange(of: nameFocused) { _, focused in if !focused { commitName(model) } }
        .onDisappear { commitName(model) }
        .task { await model.load() }
    }

    // MARK: Header

    /// The program's name on the photograph of its first day; tapping the name changes it.
    private func header(_ routine: RoutineSnapshot, model: RoutineEditorModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                TextField("routine.new.namePrompt", text: $name, axis: .vertical)
                    .dsHero(.title).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(1...2)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .textLimit(TextLimit.name, $name)
                    // Return in a field of several lines breaks the line instead of ending the entry.
                    .onChange(of: name) { _, new in
                        guard new.contains(where: \.isNewline) else { return }
                        name = new.filter { !$0.isNewline }
                        nameFocused = false
                    }
                    .accessibilityIdentifier("routine-name-field")
                if !nameFocused {
                    Image(systemName: "pencil").font(DSFont.headline).foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
                }
            }
            Text(verbatim: [
                LocalizedText.text("template.chip.days \(routine.days.count)", locale: locale),
                LocalizedText.text("routine.day.exerciseCount \(routine.exerciseCount)", locale: locale),
            ].joined(separator: " · ")).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 150)
        .padding(.bottom, Spacing.lg)
        .environment(\.colorScheme, .dark)
        .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).maxY }) { [shift] bottom in
            heroHeight = bottom + shift.y
        }
    }

    private func art(of routine: RoutineSnapshot, model: RoutineEditorModel) -> TrainingArt {
        guard let first = routine.days.first else { return .full }
        return TrainingArt.assign(routine.days) { model.item(for: $0) }[first.id] ?? .full
    }

    private func title(_ key: LocalizedStringKey) -> some View {
        Text(key).font(DSFont.title).foregroundStyle(DSColor.textPrimary).textCase(nil)
            .listRowInsets(EdgeInsets(top: Spacing.md, leading: 0, bottom: Spacing.sm, trailing: 0))
    }

    // MARK: Sections

    private func daysSection(_ routine: RoutineSnapshot, model: RoutineEditorModel) -> some View {
        let art = TrainingArt.assign(routine.days) { model.item(for: $0) }
        return Section {
            ForEach(routine.days) { day in
                NavigationLink {
                    RoutineDayView(routineId: routine.id, dayId: day.id)
                } label: {
                    HStack(spacing: Spacing.sm + 4) {
                        // The largest text needs the width for the words.
                        if !typeSize.isAccessibilitySize { TrainingThumb(art: art[day.id] ?? .full) }
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(verbatim: day.name).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                            if day.exercises.isEmpty {
                                Label { Text("routine.day.empty") } icon: {
                                    // The largest text needs the width for the words.
                                    if !typeSize.isAccessibilitySize { Image(systemName: "exclamationmark.triangle.fill") }
                                }
                                .font(DSFont.footnote).foregroundStyle(DSColor.warning)
                            } else {
                                Text("routine.day.exerciseCount \(day.exercises.count)")
                                    .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                            }
                        }
                    }
                    .padding(.vertical, Spacing.xs)
                }
                .accessibilityIdentifier("routine-day-\(day.name)")
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { Task { await model.deleteDay(day.id) } } label: {
                        Label("routine.action.delete", systemImage: "trash")
                    }
                }
                .swipeActions(edge: .leading) {
                    Button { Task { await model.duplicateDay(day.id, name: "\(day.name) 2") } } label: {
                        Label("routine.action.duplicate", systemImage: "plus.square.on.square")
                    }
                    .tint(DSColor.accent)
                }
            }
            .onMove { source, destination in Task { await model.moveDays(from: source, to: destination) } }
            Button {
                newDayName = ""
                addingDay = true
            } label: {
                Label("routine.day.add", systemImage: "plus")
            }
            .accessibilityIdentifier("routine-add-day")
        } header: {
            title("routine.section.days")
        }
    }

    /// The week as one strip, a photograph on every training day. With very large text it is a list of seven menus.
    private func weekSection(_ routine: RoutineSnapshot, model: RoutineEditorModel) -> some View {
        let art = TrainingArt.assign(routine.days) { model.item(for: $0) }
        return Section {
            if typeSize.isAccessibilitySize {
                ForEach(weekdayOrder, id: \.self) { weekday in
                    weekdayPicker(weekday, routine: routine, model: model) { Text(verbatim: weekdayName(weekday)) }
                        .accessibilityIdentifier("routine-weekday-\(weekday)")
                }
            } else {
                HStack(alignment: .top, spacing: Spacing.xs) {
                    ForEach(weekdayOrder, id: \.self) { weekday in
                        weekdayCell(weekday, routine: routine, model: model, art: art)
                    }
                }
                .padding(.vertical, Spacing.sm)
                .listRowInsets(EdgeInsets(top: 0, leading: Spacing.sm, bottom: 0, trailing: Spacing.sm))
            }
        } header: {
            title("routine.section.week")
        } footer: {
            Text("routine.week.footer")
        }
    }

    private func weekdayPicker<Label: View>(
        _ weekday: Int, routine: RoutineSnapshot, model: RoutineEditorModel, @ViewBuilder label: () -> Label
    ) -> some View {
        Picker(selection: Binding(
            get: { model.weekdayPlan(weekday) },
            set: { choice in
                switch choice {
                case .rest: model.assign(dayId: nil, toWeekday: weekday)
                case .day(let id): model.assign(dayId: id, toWeekday: weekday)
                case .elsewhere: break
                }
            }
        )) {
            Text("routine.week.rest").tag(RoutineEditorModel.WeekdayPlan.rest)
            ForEach(routine.days) { day in Text(verbatim: day.name).tag(RoutineEditorModel.WeekdayPlan.day(day.id)) }
            if model.weekdayPlan(weekday) == .elsewhere {
                Text("routine.week.elsewhere").tag(RoutineEditorModel.WeekdayPlan.elsewhere)
            }
        } label: { label() }
    }

    private func weekdayCell(
        _ weekday: Int, routine: RoutineSnapshot, model: RoutineEditorModel, art: [UUID: TrainingArt]
    ) -> some View {
        let plan = model.weekdayPlan(weekday)
        let day = routine.days.first { plan == .day($0.id) }
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        let planText = day.map { Text(verbatim: $0.name) } ?? Text(plan == .elsewhere ? "routine.week.elsewhere" : "routine.week.rest")
        return Menu {
            weekdayPicker(weekday, routine: routine, model: model) { EmptyView() }.pickerStyle(.inline)
        } label: {
            VStack(spacing: Spacing.xs) {
                Text(verbatim: weekdayName(weekday, short: true)).font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                ZStack {
                    if let day {
                        Color.black.overlay { FocusedPicture(art: art[day.id] ?? .full) }
                    } else {
                        DSColor.field
                        Image(systemName: plan == .elsewhere ? "ellipsis" : "moon.zzz").font(DSFont.subheadline).foregroundStyle(DSColor.textTertiary)
                    }
                }
                .frame(height: 64)
                .clipShape(shape)
                .overlay(shape.strokeBorder(DSColor.separator, lineWidth: 1))
                if weekdayOrder.contains(where: { model.weekdayPlan($0) != .rest && model.weekdayPlan($0) != .elsewhere }) {
                    Text(verbatim: day?.name ?? " ").font(DSFont.footnote).foregroundStyle(DSColor.textPrimary)
                        .lineLimit(2, reservesSpace: true).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: weekdayName(weekday)))
        .accessibilityValue(planText)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("routine-weekday-\(weekday)")
    }

    private func volumeSection(_ model: RoutineEditorModel) -> some View {
        Section {
            if model.weeklySets.isEmpty {
                Text("routine.volume.empty").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            } else {
                let peak = model.weeklySets.map(\.sets).max() ?? 1
                ForEach(model.weeklySets) { count in
                    AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                        Text(verbatim: muscleName(count.muscle)).font(DSFont.subheadline)
                            .frame(width: typeSize.isAccessibilitySize ? nil : 110, alignment: .leading)
                        GeometryReader { proxy in
                            Capsule().fill(DSColor.accentFill)
                                .frame(width: max(4, proxy.size.width * count.sets / peak), height: 8)
                                .frame(maxHeight: .infinity, alignment: .center)
                        }
                        .frame(height: 16)
                        Text(verbatim: count.sets.formatted(.number.precision(.fractionLength(0...1))))
                            .font(DSFont.subheadline.monospacedDigit()).foregroundStyle(DSColor.textSecondary)
                            .frame(minWidth: 32, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("routine-volume-\(count.muscle)")
                }
            }
        } header: {
            title("routine.section.volume")
        } footer: {
            Text("routine.volume.footer")
        }
    }

    // MARK: Helpers

    private var weekdayOrder: [Int] {
        // Monday first, like the strip of the week the days land in.
        (0..<7).map { ($0 + 1) % 7 + 1 }
    }

    private func weekdayName(_ weekday: Int, short: Bool = false) -> String {
        var calendar = Calendar.current
        calendar.locale = locale
        return (short ? calendar.shortWeekdaySymbols : calendar.weekdaySymbols)[weekday - 1]
    }

    private func muscleName(_ raw: String) -> String {
        Muscle(rawValue: raw)?.localizedName(locale: locale) ?? raw
    }

    private func commitName(_ model: RoutineEditorModel) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            name = model.routine?.name ?? ""
            return
        }
        Task { await model.rename(trimmed, notes: model.routine?.notes) }
    }

    private func addDay(_ model: RoutineEditorModel, routine: RoutineSnapshot) {
        let typed = newDayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let dayName = typed.isEmpty
            ? RoutineEditorModel.defaultDayName(routine.days.count + 1, languageCode: languageCode) : typed
        Task { _ = await model.addDay(name: dayName) }
    }
}
