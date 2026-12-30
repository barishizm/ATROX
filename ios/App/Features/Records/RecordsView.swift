import DataKit
import DesignSystem
import SwiftUI

/// The record book: the latest record as the page's photograph, then the ones broken in the last 30 days and the best of every
/// other exercise. A row opens the exercise's history.
struct RecordsView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: RecordBookModel?
    @State private var items: [String: ExerciseListItem] = [:]
    @State private var unavailable = false
    /// Status and navigation bar: the photograph starts behind them.
    @State private var topInset: CGFloat = 0

    var body: some View {
        Group {
            if let model, !model.isLoading {
                if model.failed {
                    ErrorState(message: "history.error") { Task { await model.load() } }
                } else if model.isEmpty {
                    ScrollView {
                        MascotState(pose: .lift, title: "records.empty.title", message: "records.empty.message")
                            .padding(.top, Spacing.xl)
                            .accessibilityIdentifier("records-empty")
                    }
                } else {
                    page(model)
                }
            } else if unavailable {
                ErrorState(message: "history.error") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .navigationTitle("records.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .onChange(of: container.dataRevision) { Task { await model?.load() } }
        .onChange(of: container.historyEvents.version) { Task { await model?.load() } }
        .screenIdentifier("records-root")
    }

    private func prepare() async {
        guard model == nil else { return }
        guard let created = await container.makeRecordBookModel() else {
            unavailable = true
            return
        }
        unavailable = false
        items = await container.exerciseItems()
        await created.load()
        model = created
    }

    private func page(_ model: RecordBookModel) -> some View {
        let new = model.new, others = model.others
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if let latest = new.first {
                    PhotoHero(art: TrainingArt.ranking(load: [(items[latest.id]?.primaryMuscles ?? [], 1)])[0], topInset: topInset, opening: 170) {
                        hero(latest)
                    }
                }
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    CapsulePicker(items: RecordBookModel.Kind.allCases, selection: Bindable(model).kind, title: title(of:)) { "records-kind-\($0.rawValue)" }
                    if !new.isEmpty {
                        section("records.new", rows: new, identifier: "records-new")
                    }
                    if !others.isEmpty {
                        section(new.isEmpty ? "records.all" : "records.others", rows: others, identifier: "records-others")
                    }
                }
                .padding(.horizontal, Spacing.md)
            }
            .padding(.top, new.isEmpty ? Spacing.sm : 0)
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.hidden)
        .photoScroll()
        .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.top }) { topInset = $0 }
    }

    private func title(of kind: RecordBookModel.Kind) -> LocalizedStringKey {
        switch kind {
        case .weight: "exprogress.tab.weight"
        case .e1rm: "exprogress.tab.e1rm"
        }
    }

    // MARK: The latest one

    private func hero(_ row: RecordBookModel.Row) -> some View {
        HStack(alignment: .bottom, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Label { Text("records.latest") } icon: { Image(systemName: "trophy.fill").foregroundStyle(DSColor.highlight) }
                    .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                Text(verbatim: row.name).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(verbatim: row.value).dsHero(.stage).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.5)
                    if let detail = row.detail { Text(verbatim: detail).font(DSFont.title).foregroundStyle(DSColor.textSecondary) }
                }
                .contentTransition(.numericText())
                RecordDay(row: row)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            RecordShareButton(exercise: row.name, kind: row.kind, value: [row.value, row.detail].compactMap(\.self).joined(separator: " "))
                .accessibilityIdentifier("records-share")
        }
        .screenIdentifier("records-latest")
    }

    // MARK: Rows

    private func section(_ title: LocalizedStringKey, rows: [RecordBookModel.Row], identifier: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle(title) {
                Text(verbatim: "\(rows.count)").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
            }
            ProfileGroup {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { ProfileDivider(inset: typeSize.isAccessibilitySize ? Spacing.md : 76) }
                        WorkoutLink(route: .exerciseHistory(id: row.id)) { RecordRow(row: row, thumbnail: items[row.id]?.thumbnailName) }
                            .buttonStyle(RowPressStyle())
                            .accessibilityIdentifier("record-\(row.id)")
                    }
                }
            }
        }
        .screenIdentifier(identifier)
    }
}

/// One record: the exercise and its picture, what it gained and when, the figure itself.
struct RecordRow: View {
    let row: RecordBookModel.Row
    let thumbnail: String?
    /// What was beaten, where the figure alone does not say it.
    var note: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Spacing.md) {
            // The largest text needs the width for the words.
            if !typeSize.isAccessibilitySize { ExerciseThumbnail(fileName: thumbnail, size: 44) }
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: row.name).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.leading)
                    RecordDay(row: row, note: note)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(verbatim: row.value).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                    if let detail = row.detail { Text(verbatim: detail).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary) }
                }
                .monospacedDigit().lineLimit(1).fixedSize()
            }
            ProfileChevron()
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: HitTarget.button)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// "+2.5 kg · 27 Dec", the year only where it is not this one.
private struct RecordDay: View {
    let row: RecordBookModel.Row
    var note: String?
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: Spacing.xs) {
            if let gain = row.gain {
                Text(verbatim: gain).fontWeight(.semibold).foregroundStyle(DSColor.success)
                Text(verbatim: "·").accessibilityHidden(true)
            }
            Text(row.date, format: day)
            if let note { Text(verbatim: "· \(note)") }
        }
        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
    }

    private var day: Date.FormatStyle {
        let style = Date.FormatStyle().day().month(.abbreviated).locale(locale)
        return Calendar.current.isDate(row.date, equalTo: .now, toGranularity: .year) ? style : style.year()
    }
}

/// The way into the record book, with how many were broken lately. Nothing until something was logged.
struct RecordsRowLabel: View {
    let newCount: Int
    var showsChevron = true

    var body: some View {
        ProfileRowLabel("records.title", systemImage: "trophy.fill", tint: DSColor.highlight, showsChevron: showsChevron) {
            if newCount > 0 { Text("records.newCount \(newCount)") }
        }
    }
}

/// Reads the book for a row that leads to it; `row` gets the number of new records.
struct RecordsEntry<Row: View>: View {
    @ViewBuilder let row: (Int) -> Row
    @Environment(AppContainer.self) private var container
    @State private var newCount: Int?

    private struct Trigger: Equatable {
        let data: AppContainer.DataRevision
        let history: Int
    }

    var body: some View {
        Group {
            if let newCount { row(newCount) } else { Color.clear.frame(height: 0).accessibilityHidden(true) }
        }
        .task(id: Trigger(data: container.dataRevision, history: container.historyEvents.version)) {
            newCount = await container.newRecordCount()
        }
    }
}
