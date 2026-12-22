import DataKit
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers

/// Import of a Strong or Hevy export, as a sheet. `file` skips the first page when the app was opened with one.
struct ImportView: View {
    var file: URL?
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var model: ImportModel?
    @State private var picksFile = false
    @State private var picking: ImportModel.NameRow?

    var body: some View {
        NavigationStack {
            Group {
                if let model { page(model) } else { LoadingState() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .workoutScreen()
            .navigationTitle("import.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isBusy, !isDone {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("common.cancel") { dismiss() }.accessibilityIdentifier("import-cancel")
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
        .fileImporter(isPresented: $picksFile, allowedContentTypes: [.commaSeparatedText, .plainText, .tabSeparatedText]) { result in
            if case .success(let url) = result { Task { await model?.read(url) } }
        }
        .sheet(item: $picking) { row in
            NavigationStack {
                LibraryView(onAdd: { ids in
                    if let id = ids.first { model?.pick(id, for: row.name) }
                    picking = nil
                }, singleSelection: true)
            }
        }
        .task {
            guard model == nil else { return }
            let made = await container.makeImportModel()
            model = made
            if let file { await made?.read(file) }
        }
        .screenIdentifier("import-root")
    }

    private var isBusy: Bool { model?.phase == .adding }
    private var isDone: Bool { if case .done? = model?.phase { true } else { false } }

    @ViewBuilder
    private func page(_ model: ImportModel) -> some View {
        switch model.phase {
        case .pick: start(model)
        case .reading: LoadingState("import.reading")
        case .adding: LoadingState("import.adding")
        case .failed(let error):
            ErrorState(title: "import.failed.title", message: error == .empty ? "import.failed.empty" : "import.failed.format") { model.startOver() }
        case .review: review(model)
        case .done(let receipt): done(receipt, model: model)
        }
    }

    // MARK: Start

    private func start(_ model: ImportModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("import.start.title").dsHero(size: 40).foregroundStyle(DSColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("import.start.body").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 0) {
                    steps("Strong", "import.steps.strong")
                    WorkoutHairline()
                    steps("Hevy", "import.steps.hevy")
                    WorkoutHairline()
                }
                WorkoutActionButton("import.choose", systemImage: "doc") { picksFile = true }
                    .accessibilityIdentifier("import-choose")
                Text("import.privacy").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                if let last = model.lastReceipt { lastImport(last, model: model) }
            }
            .padding(Spacing.md)
        }
    }

    private func steps(_ app: String, _ text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: app).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            Text(text).font(DSFont.callout).foregroundStyle(DSColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Spacing.md)
        .accessibilityElement(children: .combine)
    }

    private func lastImport(_ receipt: ImportReceipt, model: ImportModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("import.last \(receipt.workoutIds.count) \(receipt.date.formatted(.dateTime.day().month().year().locale(locale)))")
                .font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
            undoButton(model)
        }
        .padding(.top, Spacing.sm)
    }

    private func undoButton(_ model: ImportModel) -> some View {
        Button { Task { await model.undoLast() } } label: {
            Text("import.undo").font(DSFont.headline).foregroundStyle(DSColor.error)
                .frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("import-undo")
    }

    // MARK: Review

    private func review(_ model: ImportModel) -> some View {
        List {
            Section {
                summary(model).listRowBackground(Color.clear).listRowSeparator(.hidden)
                if model.needsUnit { unitQuestion(model).listRowBackground(Color.clear).listRowSeparator(.hidden) }
            }
            if !model.toCheck.isEmpty {
                Section {
                    ForEach(model.toCheck) { nameRow($0, model: model) }
                } header: {
                    header("import.check.title", detail: "import.check.detail")
                }
            }
            if !model.matched.isEmpty {
                Section {
                    DisclosureGroup {
                        ForEach(model.matched) { nameRow($0, model: model) }
                    } label: {
                        Text("import.matched \(model.matched.count)").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                            .frame(minHeight: HitTarget.minimum)
                    }
                    .tint(DSColor.textSecondary)
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(DSColor.separator)
                    .accessibilityIdentifier("import-matched")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkoutActionButton(verbatim: addTitle(model)) { Task { await model.add() } }
                .disabled(!model.canAdd)
                .opacity(model.canAdd ? 1 : 0.5)
                .accessibilityIdentifier("import-add")
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.xl)
                .padding(.bottom, Spacing.sm)
                .background { WorkoutBottomFade() }
        }
    }

    private func addTitle(_ model: ImportModel) -> Text {
        if model.newWorkouts == 0 { return Text("import.add.nothing") }
        return model.unsettled > 0 ? Text("import.add.unsettled \(model.unsettled)") : Text("import.add \(model.newWorkouts)")
    }

    private func summary(_ model: ImportModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("import.found \(model.history?.workouts.count ?? 0)").dsHero(size: 40).foregroundStyle(DSColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let first = model.history?.workouts.first?.start, let last = model.history?.workouts.last?.start {
                Text(verbatim: "\(month(first)) – \(month(last))").font(DSFont.numericMedium).foregroundStyle(DSColor.textSecondary)
            }
            if model.alreadyHere > 0 {
                Text("import.alreadyHere \(model.alreadyHere)").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            }
            if let skipped = model.history?.skippedRows, skipped > 0 {
                Text("import.skipped \(skipped)").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            }
        }
        .padding(.vertical, Spacing.sm)
    }

    private func month(_ date: Date) -> String { date.formatted(.dateTime.month(.abbreviated).year().locale(locale)) }

    private func unitQuestion(_ model: ImportModel) -> some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("import.unit.question").font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
            Picker("import.unit.question", selection: $model.unit) {
                ForEach(WeightUnit.allCases, id: \.self) { Text(verbatim: $0.symbol).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("import-unit")
        }
        .padding(.bottom, Spacing.sm)
    }

    private func header(_ title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            Text(detail).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .textCase(nil)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
        .background(DSColor.background)
        .listRowInsets(EdgeInsets())
    }

    private func nameRow(_ row: ImportModel.NameRow, model: ImportModel) -> some View {
        Menu {
            Button { picking = row } label: { Label("import.pick", systemImage: "magnifyingglass") }
            Menu {
                ForEach(Muscle.allCases, id: \.self) { muscle in
                    Button(muscle.localizedName(locale: locale)) { model.choose(.own(muscle: muscle.rawValue), for: row.name) }
                }
            } label: { Label("import.own", systemImage: "plus") }
            if model.countsOneSide(row) {
                Picker("import.sides", selection: Binding(get: { row.isBothSides }, set: { model.setBothSides($0, for: row.name) })) {
                    Text("import.sides.both").tag(true)
                    Text("import.sides.one").tag(false)
                }
            }
            Button { model.choose(.leaveOut, for: row.name) } label: { Label("import.leaveOut", systemImage: "minus.circle") }
        } label: {
            HStack(spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: row.name).font(DSFont.body.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                        .multilineTextAlignment(.leading)
                    result(row, model: model).font(DSFont.callout).multilineTextAlignment(.leading)
                    if model.countsOneSide(row) {
                        Text(row.isBothSides ? "import.sides.both.result" : "import.sides.one.result")
                            .font(DSFont.callout).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
            }
            .frame(minHeight: HitTarget.button)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(DSColor.separator)
        .accessibilityIdentifier("import-row-\(row.name)")
    }

    private func result(_ row: ImportModel.NameRow, model: ImportModel) -> some View {
        switch row.choice {
        case .catalog(let id): Text(verbatim: "→ " + model.exerciseName(id)).foregroundStyle(DSColor.textSecondary)
        case .existing(let id): Text(verbatim: "→ " + model.exerciseName(id.uuidString)).foregroundStyle(DSColor.textSecondary)
        case .own(let muscle): Text("import.own.result \(Muscle(rawValue: muscle)?.localizedName(locale: locale) ?? muscle)")
            .foregroundStyle(DSColor.textSecondary)
        case .leaveOut: Text("import.leaveOut.result").foregroundStyle(DSColor.textTertiary)
        case nil: Text("import.unsettled").foregroundStyle(DSColor.warning)
        }
    }

    // MARK: Done

    private func done(_ receipt: ImportReceipt, model: ImportModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("import.done \(receipt.workoutIds.count)").dsHero(size: 44).foregroundStyle(DSColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("import.done.body").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            WorkoutActionButton("import.done.analysis") {
                dismiss()
                container.requestedTab = .analysis
            }
            .accessibilityIdentifier("import-analysis")
            WorkoutQuietButton(title: "import.done.close") { dismiss() }
                .accessibilityIdentifier("import-close")
            if !receipt.workoutIds.isEmpty { undoButton(model) }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
    }
}
