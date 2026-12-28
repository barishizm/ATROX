import DataKit
import DesignSystem
import SwiftUI

/// History tab section (P042): a month calendar with totals above the chronological list of finished workouts.
struct HistoryView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppContainer.self) private var container
    @State private var model: HistoryModel?
    @State private var unavailable = false
    @State private var items: [String: ExerciseListItem] = [:]
    @State private var dayPictures: [UUID: TrainingArt] = [:]
    @State private var newRecords: Int?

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
        .navigationTitle("history.title")
        .task { await prepare() }
        .task(id: container.dataRevision) { await container.loadCardio() }
        .screenIdentifier("history-root")
    }

    private func prepare() async {
        guard model == nil else { return }
        guard let context = await container.makeHistoryContext() else {
            unavailable = true
            return
        }
        unavailable = false
        let created = HistoryModel(context: context, events: container.historyEvents, stats: container.modelContainer.map { TrainingStats(modelContainer: $0) })
        model = created
        items = await container.exerciseItems()
        dayPictures = await container.dayPictures(items: items)
        await created.load()
        newRecords = await container.newRecordCount()
    }

    @ViewBuilder
    private func content(_ model: HistoryModel) -> some View {
        List {
            Section { calendarCard(model) }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            if !container.cardio.sessions.isEmpty {
                Section { CardioMonthRow(month: model.month, calendar: model.calendar) }.workoutListRow()
            }
            if let newRecords {
                Section {
                    NavigationLink(value: WorkoutRoute.records) {
                        HStack(spacing: Spacing.sm + 4) {
                            Image(systemName: "trophy.fill").font(DSFont.icon(.regular)).foregroundStyle(DSColor.highlight)
                                .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                                .background(DSColor.surfaceOverlay, in: Circle()).accessibilityHidden(true)
                            Text("records.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if newRecords > 0 { Text("records.newCount \(newRecords)").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .accessibilityIdentifier("history-records")
                }
                .workoutListRow()
            }
            if model.workouts.isEmpty, model.didLoad {
                Section {
                    MascotState(pose: .lift, title: "history.empty.title", message: "history.empty.message")
                        .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    ForEach(model.workouts) { workout in
                        NavigationLink(value: WorkoutRoute.workoutDetail(id: workout.id)) { row(workout, model: model) }
                            .task { await model.loadMoreIfNeeded(current: workout) }
                            .swipeActions {
                                Button("history.delete", role: .destructive) {
                                    Task { await model.delete(workout, title: model.context.title(of: workout)) }
                                }
                            }
                    }
                    if model.hasMore { ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear) }
                } header: {
                    Text("history.list").font(DSFont.title).foregroundStyle(DSColor.textPrimary).textCase(nil)
                        .listRowInsets(EdgeInsets(top: 0, leading: Spacing.xs, bottom: Spacing.sm, trailing: Spacing.xs))
                }
                .workoutListRow()
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .overlay(alignment: .bottom) { undoBanner(model) }
        .task(id: container.historyEvents.version) {
            guard model.didLoad else { return }
            await model.refresh()
            newRecords = await container.newRecordCount()
        }
        .accessibilityIdentifier("history-list")
    }

    private func calendarCard(_ model: HistoryModel) -> some View {
        Card {
            VStack(spacing: Spacing.sm) {
                HStack {
                    Button { Task { await model.shiftMonth(by: -1) } } label: { Image(systemName: "chevron.left") }
     .buttonStyle(.dsGlass(.clear, size: .icon))
                        .accessibilityLabel("history.month.previous")
                        .accessibilityIdentifier("history-month-previous")
                    Spacer()
                    Text(model.month, format: .dateTime.month(.wide).year()).font(DSFont.headline)
                    Spacer()
                    Button { Task { await model.shiftMonth(by: 1) } } label: { Image(systemName: "chevron.right") }
     .buttonStyle(.dsGlass(.clear, size: .icon))
                        .disabled(!model.canShowNextMonth)
                        .accessibilityLabel("history.month.next")
                        .accessibilityIdentifier("history-month-next")
                }
                MonthCalendarView(month: model.month, trainedDays: model.monthSummary.trainedDays, calendar: WeekPeriod.mondayCalendar(model.calendar))
                Divider().overlay(DSColor.separator)
                // Nothing rather than a zero while the month is read.
                monthTotals(model).opacity(model.didLoad ? 1 : 0)
                RecapButtons(month: model.month, trainedDays: model.trainedDays).padding(.top, Spacing.xs)
            }
        }
        // The list already supplies the side margin the rows below use.
        .padding(.vertical, Spacing.xs)
    }

    private func monthTotals(_ model: HistoryModel) -> some View {
        let summary = model.monthSummary
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm)) : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: Spacing.md))
        return layout {
            totalCell("history.month.workouts", value: "\(summary.workoutCount)")
            totalCell("history.month.time", value: model.context.durationText(summary.totalDuration))
            if summary.totalVolumeKg > 0 || summary.totalRepetitions == 0 {
                totalCell("history.month.volume", value: model.context.totalText(summary.totalVolumeKg))
            } else {
                totalCell("summary.reps", value: "\(summary.totalRepetitions)")
            }
        }
        .accessibilityIdentifier("history-month-totals")
    }

    private func totalCell(_ title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: value).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func row(_ workout: WorkoutSnapshot, model: HistoryModel) -> some View {
        HStack(spacing: Spacing.sm + 4) {
            // The largest text needs the width for the words.
            if !typeSize.isAccessibilitySize { TrainingThumb(art: TrainingArt.of(workout, items: items, days: dayPictures)) }
            rowText(workout, model: model)
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("history-row")
    }

    private func rowText(_ workout: WorkoutSnapshot, model: HistoryModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                Text(verbatim: model.context.title(of: workout)).font(DSFont.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(workout.startedAt, format: .dateTime.day().month(.abbreviated))
                    .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
            }
            Text(verbatim: model.exerciseNames(of: workout)).font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            Group {
                if workout.isTold {
                    Text("history.told")
                } else {
                    Text(verbatim: "\(model.context.durationText(workout.duration ?? 0)) · \(model.volumeText(of: workout))")
                }
            }
            .font(DSFont.footnote.monospacedDigit()).foregroundStyle(DSColor.textSecondary)
        }
    }

    @ViewBuilder
    private func undoBanner(_ model: HistoryModel) -> some View {
        if let pending = container.historyEvents.undo {
            HStack {
                Text("history.deleted \(pending.title)").font(DSFont.subheadline).lineLimit(1)
                Spacer()
                Button("history.undo") { Task { await model.undoDelete() } }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("history-undo")
            }
            .padding(Spacing.md)
            .dsSurface(Capsule())
            .padding(Spacing.md)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: pending.id) {
                try? await Task.sleep(for: .seconds(8))
                if container.historyEvents.undo?.id == pending.id { container.historyEvents.undo = nil }
            }
        }
    }
}
