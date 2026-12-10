import Charts
import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// One exercise across all workouts: a Weight / Volume Load / Estimated 1RM chart with a range switch, "Add Set",
/// and every session as a dated list of sets.
struct ExerciseHistoryView: View {
    let exerciseID: String
    /// False inside a running workout, where a logged set would land in a different, finished workout.
    var allowsLogging = true
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var model: ExerciseHistoryModel?
    @State private var unavailable = false
    @State private var adding = false
    /// The date under the finger while scrubbing the chart.
    @State private var scrubbed: Date?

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
        .navigationTitle(model?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .sheet(isPresented: $adding) {
            if let model { AddSetSheet(model: model) { container.historyEvents.changed() } }
        }
        .accessibilityIdentifier("exercise-history-root")
    }

    private func prepare() async {
        guard model == nil else { return }
        guard let context = await container.makeHistoryContext() else {
            unavailable = true
            return
        }
        unavailable = false
        let created = ExerciseHistoryModel(ref: ActiveWorkoutView.ref(exerciseID), context: context)
        model = created
        await created.load()
    }

    @ViewBuilder
    private func content(_ model: ExerciseHistoryModel) -> some View {
        if model.isLoading {
            LoadingState()
        } else if model.failed {
            ErrorState(message: "history.error") { Task { await model.load() } }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    tabs(model)
                    Card {
                        VStack(alignment: .leading, spacing: Spacing.md) {
                            summary(model)
                            chart(model)
                            rangePicker(model)
                        }
                    }
                    if allowsLogging { addSetButton }
                    sessionsSection(model)
                }
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.sm)
            }
        }
    }

    // MARK: Tabs, numbers, chart

    private func tabs(_ model: ExerciseHistoryModel) -> some View {
        CapsulePicker(items: ProgressMetric.allCases, selection: Bindable(model).metric, title: title(of:)) { "exercise-metric-\($0)" }
    }

    private func title(of metric: ProgressMetric) -> LocalizedStringKey {
        switch metric {
        case .weight: "exprogress.tab.weight"
        case .volume: "exprogress.tab.volume"
        case .e1rm: "exprogress.tab.e1rm"
        }
    }

    private func descriptorTitle(of metric: ProgressMetric) -> String {
        switch metric {
        case .weight: String(localized: "exprogress.tab.weight", locale: locale)
        case .volume: String(localized: "exprogress.tab.volume", locale: locale)
        case .e1rm: String(localized: "exprogress.tab.e1rm", locale: locale)
        }
    }

    private func summary(_ model: ExerciseHistoryModel) -> some View {
        let unit = model.metric == .volume ? "" : model.context.unit.symbol
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .top, spacing: Spacing.xl) {
                figure("exprogress.current", value: model.currentValue, unit: unit, signed: false)
                figure("exprogress.difference", value: model.difference, unit: unit, signed: true)
            }
            if let dates = model.windowDates {
                Group {
                    if Calendar.current.isDate(dates.from, inSameDayAs: dates.to) {
                        Text(dates.to, format: .dateTime.day().month(.abbreviated).year())
                    } else {
                        Text("\(dates.from.formatted(.dateTime.day().month(.abbreviated))) – \(dates.to.formatted(.dateTime.day().month(.abbreviated).year()))")
                    }
                }
                .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func figure(_ title: LocalizedStringKey, value: Double?, unit: String, signed: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(verbatim: value.map { Self.number($0, signed: signed, locale: locale) } ?? "—")
                    .font(DSFont.display).foregroundStyle(DSColor.textPrimary)
                if value != nil, !unit.isEmpty {
                    Text(verbatim: unit).font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                }
            }
        }
    }

    static func number(_ value: Double, signed: Bool, locale: Locale) -> String {
        let style = FloatingPointFormatStyle<Double>.number.locale(locale).precision(.fractionLength(0...1))
        let text = value.formatted(style)
        return signed && value > 0 ? "+" + text : text
    }

    /// The chart is always there: empty axes before the first log, one dot after it, a line from the second on.
    /// One hue, a 2 pt line, a quiet grid; scrubbing shows the value of the nearest session.
    private func chart(_ model: ExerciseHistoryModel) -> some View {
        let points = model.visiblePoints
        let domain = Self.xDomain(points, days: model.range.days ?? 30, now: model.now())
        let scale = Self.yScale(max: points.map(\.value).max() ?? 0)
        let picked = scrubbed.flatMap { date in points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } }
        let unit = model.metric == .volume ? "" : " " + model.context.unit.symbol
        return Chart {
            ForEach(points, id: \.date) { point in
                AreaMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .foregroundStyle(DSColor.accent.opacity(0.10))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .foregroundStyle(DSColor.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                if points.count <= 14 || point.date == points.last?.date {
                    PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                        .foregroundStyle(DSColor.accent)
                        .symbolSize(48)
                }
            }
            if let picked {
                RuleMark(x: .value("Date", picked.date))
                    .foregroundStyle(DSColor.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: Spacing.xs, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text(verbatim: Self.number(picked.value, signed: false, locale: locale) + unit)
                                .font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                            Text(picked.date, format: .dateTime.day().month(.abbreviated).year())
                                .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                        }
                        .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
                        .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
                    }
                PointMark(x: .value("Date", picked.date), y: .value("Value", picked.value))
                    .foregroundStyle(DSColor.textPrimary)
                    .symbolSize(70)
            }
        }
        .chartXScale(domain: domain)
        .chartYScale(domain: 0...scale.top)
        .chartXSelection(value: $scrubbed)
        .scrubFeedback(picked?.date)
        .chartYAxis {
            AxisMarks(position: .trailing, values: Array(stride(from: 0, through: scale.top, by: scale.step))) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(DSColor.separator)
                AxisValueLabel().font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated)).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
            }
        }
        .frame(height: 230)
        .accessibilityLabel(title(of: model.metric))
        .dsChartDescriptor(ChartAccessibility.descriptor(
            title: descriptorTitle(of: model.metric),
            points: points.map { ChartSeriesPoint(date: $0.date, value: $0.value) },
            yTitle: descriptorTitle(of: model.metric),
            unit: model.metric == .volume ? "" : model.context.unit.symbol, locale: locale))
        .accessibilityIdentifier("exercise-e1rm-chart")
    }

    /// A y scale that ends on a round gridline above the highest value, so the top point never floats past the last
    /// labelled line: four steps of 1, 2, 2.5 or 5 times a power of ten.
    static func yScale(max value: Double) -> (top: Double, step: Double) {
        guard value > 0 else { return (100, 25) }
        let rough = value * 1.05 / 4
        let power = pow(10, floor(log10(rough)))
        let step = [1, 2, 2.5, 5, 10].map { $0 * power }.first { $0 >= rough } ?? 10 * power
        return (step * ceil(value * 1.05 / step), step)
    }

    /// The date span the chart shows: the points' own span, padded around a single point, or the range window
    /// ending today when there is nothing logged yet.
    static func xDomain(_ points: [ExerciseHistoryModel.ChartPoint], days: Int, now: Date) -> ClosedRange<Date> {
        let day: TimeInterval = 86_400
        guard let first = points.first?.date, let last = points.last?.date else {
            return now.addingTimeInterval(-Double(days) * day)...now
        }
        if first == last { return first.addingTimeInterval(-3 * day)...last.addingTimeInterval(3 * day) }
        return first...last
    }

    private func rangePicker(_ model: ExerciseHistoryModel) -> some View {
        CapsulePicker(items: ProgressRange.allCases, selection: Bindable(model).range, title: label(of:)) { "exercise-range-\($0)" }
            .accessibilityIdentifier("exercise-range")
    }

    private func label(of range: ProgressRange) -> LocalizedStringKey {
        switch range {
        case .month: "exprogress.range.month"
        case .quarter: "exprogress.range.quarter"
        case .all: "exprogress.range.all"
        }
    }

    // MARK: Add set, sessions

    private var addSetButton: some View {
        WorkoutQuietButton(title: "exprogress.addSet", systemImage: "plus") { adding = true }
            .accessibilityIdentifier("exercise-add-set")
    }

    private func sessionsSection(_ model: ExerciseHistoryModel) -> some View {
        LazyVStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(model.sessions, id: \.workoutId) { session in
                Card(padding: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        NavigationLink(value: WorkoutRoute.workoutDetail(id: session.workoutId)) {
                            HStack {
                                Text(session.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
                                    .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold))
                                    .foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
                            }
                            .padding(.horizontal, Spacing.md)
                            .frame(minHeight: HitTarget.minimum + Spacing.xs)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        let sets = model.visibleSets(of: session)
                        ForEach(sets, id: \.id) { set in
                            Divider().overlay(DSColor.separator).padding(.leading, Spacing.md)
                            setRow(set, session: session, model: model)
                        }
                    }
                }
            }
        }
        .padding(.bottom, Spacing.xl)
        .accessibilityIdentifier("exercise-sessions")
    }

    private func setRow(_ set: SetSnapshot, session: ExerciseSession, model: ExerciseHistoryModel) -> some View {
        HStack(spacing: Spacing.sm) {
            if let tag = set.input.tag { Circle().fill(tag.color).frame(width: 10, height: 10).accessibilityHidden(true) }
            Text(verbatim: model.setLine(set, locale: locale))
                .font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
            Spacer(minLength: Spacing.sm)
            if let time = set.updatedAt, Calendar.current.isDate(time, inSameDayAs: session.date) {
                Text(time, format: .dateTime.hour().minute())
                    .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
        }
        .padding(.horizontal, Spacing.md)
        .frame(minHeight: HitTarget.minimum)
        .accessibilityElement(children: .combine)
    }
}

/// Heaviest set, best e1RM, last trained, session count and the standing records.
struct ExerciseStatsGrid: View {
    let model: ExerciseHistoryModel

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Spacing.sm) {
            StatTile("exercise.detail.bestSet", value: model.heaviestText ?? "—")
            StatTile("exercise.detail.e1rm", value: model.bestE1rmText ?? "—")
            StatTile(
                "exercise.detail.lastPerformed",
                value: model.progress.lastDate.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? "—"
            )
            StatTile("exercisehistory.sessions", value: "\(model.progress.sessionCount)")
            if let volume = model.recordText(.volume) { StatTile("workout.record.volume", value: volume) }
            if let weight = model.recordText(.weight) { StatTile("workout.record.weight", value: weight) }
        }
        .accessibilityIdentifier("exercise-stats")
    }
}
