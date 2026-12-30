import Charts
import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The Progress section of the Analysis tab (P068): one range switch for the whole section, then a card per
/// chart. Each card leads with its number; scrubbing a chart moves that number to the point under the finger.
struct ProgressChartsView: View {
    let model: ProgressModel
    var onAddWeight: @MainActor () -> Void = {}
    @Environment(AppContainer.self) private var container

    var body: some View {
        if model.hasData || model.isLoading { charts } else { empty }
    }

    private var charts: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            TextTabs(
                items: ChartRange.allCases, selection: Binding(get: { model.range }, set: { model.range = $0 }),
                title: { LocalizedStringKey.dynamic("progress.range.\($0.rawValue)") }
            ) { "progress-range-\($0.rawValue)" }
                .accessibilityLabel(Text("progress.range"))
                .accessibilityIdentifier("progress-range-picker")
            if model.hasData {
                RecordsEntry { newCount in
                    ProfileGroup {
                        NavigationLink(value: AnalysisRoute.records) { RecordsRowLabel(newCount: newCount) }
                            .buttonStyle(RowPressStyle())
                            .accessibilityIdentifier("progress-records")
                    }
                }
                E1RMCard(model: model)
                ScoreSeriesCard(model: model)
                VolumeCard(model: model)
                FrequencyCard(model: model)
                BodyweightCard(model: model)
            } else {
                // Not "log a few workouts" to someone whose workouts are still being read.
                LoadingState().frame(minHeight: 240)
            }
        }
    }

    /// Without a workout there is no range to choose either.
    private var empty: some View {
        PageOutline(
            message: emptyMessage, title: "progress.outline.title",
            rows: [
                .init(symbol: "chart.line.uptrend.xyaxis", title: "progress.e1rm.title", note: "progress.outline.e1rm"),
                .init(symbol: "gauge.with.dots.needle.67percent", title: "progress.score.title", note: "progress.outline.score"),
                .init(symbol: "chart.bar.fill", title: "progress.volume.title", note: "progress.outline.volume"),
                .init(symbol: "calendar", title: "progress.frequency.title", note: "progress.outline.calendar"),
            ],
            action: emptyAction
        )
        .accessibilityIdentifier("progress-empty")
    }

    private var emptyAction: PageOutline.Action? {
        switch model.unavailable {
        case nil:
            .init(title: "insight.action.start_workout", identifier: "progress-start") {
                Haptics.play(.light)
                container.requestedTab = .workout
            }
        case .noBodyweight: .init(title: "body.weight.add", identifier: "progress-add-weight", perform: onAddWeight)
        case .noModel, .noProfile: nil
        }
    }

    private var emptyMessage: LocalizedStringKey {
        switch model.unavailable {
        case nil: "progress.empty"
        case .noModel: "score.unavailable.model"
        case .noProfile, .noBodyweight: "progress.unavailable"
        }
    }
}

// MARK: - e1RM

/// Estimated 1RM of one exercise, charted like Apple Health: the range's average on top (or the touched point), a
/// point per day, week or month, the Pro 12-week outlook in a row under the chart; the pace verdict underneath.
private struct E1RMCard: View {
    let model: ProgressModel
    @Environment(AppContainer.self) private var container
    @State private var selection: Date?

    var body: some View {
        let series = model.e1rmChart
        AnalysisCard("progress.e1rm.title", identifier: "progress-e1rm") {
            ChipMenu(label: Text(verbatim: model.exerciseName)) {
                Picker("progress.exercise", selection: Binding(get: { model.exerciseId ?? "" }, set: { model.exerciseId = $0 })) {
                    ForEach(model.exercises) { option in Text(verbatim: option.name).tag(option.id) }
                }
            }
            .accessibilityLabel(Text("progress.exercise"))
            .accessibilityValue(Text(verbatim: model.exerciseName))
            .accessibilityIdentifier("progress-exercise-picker")
        } content: {
            if !series.points.isEmpty {
                readout(series)
                chart(series)
                outlook
            } else {
                AnalysisEmptyText(key: "progress.e1rm.empty")
            }
            Divider().overlay(DSColor.separator)
            PaceFooter(model: model)
        }
    }

    private func selectedPoint(_ series: ProgressChartSeries) -> ProgressPoint? {
        selection.flatMap { ProgressModel.nearest(series.points, to: $0, at: \.date) }
    }

    /// The range's average and its dates; while a point is touched, that point and its day, week or month.
    @ViewBuilder private func readout(_ series: ProgressChartSeries) -> some View {
        let averaged = model.range.bucket != .day
        if let point = selectedPoint(series) {
            AnalysisReadout(
                value: model.weightText(point.e1rmKg), caption: spanText(of: point.date), eyebrow: averaged ? "progress.average" : nil
            )
        } else if let average = series.average {
            AnalysisReadout(
                value: model.weightText(average), caption: intervalText(series.window.start, series.window.end), eyebrow: "progress.average"
            )
        }
    }

    private func chart(_ series: ProgressChartSeries) -> some View {
        let point = { (item: ProgressPoint) in DGLineChart.Point(date: item.date, value: model.displayWeight(item.e1rmKg)) }
        return DGLineChart(
            content: DGLineChart.Content(
                points: series.points.map(point),
                lead: series.lead.map(point),
                window: series.window.start...series.window.end,
                ticks: model.range.ticks(in: series.window, calendar: model.calendar),
                tickStyle: tickStyle,
                locale: model.locale
            ),
            selection: $selection
        )
        .scrubFeedback(selectedPoint(series)?.date)
        .frame(height: 240)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("progress.e1rm.title"))
        .accessibilityValue(Text(verbatim: series.average.map { model.weightText($0) } ?? ""))
    }

    private var tickStyle: DGLineChart.TickStyle {
        switch model.range {
        case .week: .weekday
        case .month: .dayOfMonth
        case .quarter, .halfYear: .month
        case .year: .monthInitial
        }
    }

    /// Forecast is Pro (P091): unlocked, the 12-week outlook sits in a row like Health's Trend row.
    @ViewBuilder private var outlook: some View {
        if isLocked {
            if hasProContent { LockedFeatureCard(feature: .forecast) }
        } else {
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                Text("progress.forecast.row").font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                let value = model.progress?.forecast.last.map { model.weightText($0.e1rmKg) }
                Text(verbatim: value ?? LocalizedText.text("progress.forecast.none", locale: model.locale))
                    .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).stroke(DSColor.separator, lineWidth: 1))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("progress-forecast")
        }
    }

    /// Forecast and plateau analysis are Pro (P091); the e1RM line and records stay free.
    private var isLocked: Bool { FeatureGate.isLocked(.forecast, isPro: container.purchases.isPro) }

    private var hasProContent: Bool { model.progress?.forecast.isEmpty == false || model.progress?.plateauZones.isEmpty == false }

    /// "15–21 Dec 2026" for a half-open span.
    private func intervalText(_ start: Date, _ end: Date) -> String {
        (start..<end.addingTimeInterval(-1)).formatted(.interval.day().month(.abbreviated).year().locale(model.locale))
    }

    /// The day, week or month a point stands for.
    private func spanText(of date: Date) -> String {
        switch model.range.bucket {
        case .day: return model.dateText(date)
        case .week:
            guard let week = WeekPeriod.mondayCalendar(model.calendar).dateInterval(of: .weekOfYear, for: date) else { return model.dateText(date) }
            return intervalText(week.start, week.end)
        case .month: return date.formatted(.dateTime.month(.wide).year().locale(model.locale))
        }
    }
}

/// How fast the exercise is moving for the user's level: a verdict, the two monthly rates, and what it is based on.
private struct PaceFooter: View {
    let model: ProgressModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("progress.pace.title").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
            switch model.pace {
            case .unknown:
                Text("progress.pace.unknown").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .faster, .onTrack, .slower:
                AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Image(systemName: icon).foregroundStyle(color).accessibilityHidden(true)
                    Text(headline).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let observed = model.observedPercentText, let expected = model.expectedPercentText {
                    Text("progress.pace.detail \(observed) \(expected)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progress-pace")
    }

    private var headline: LocalizedStringKey {
        switch model.pace {
        case .faster: "progress.pace.faster"
        case .slower: "progress.pace.slower"
        default: "progress.pace.onTrack"
        }
    }

    private var icon: String {
        switch model.pace {
        case .faster: "arrow.up.right"
        case .slower: "arrow.down.right"
        default: "arrow.right"
        }
    }

    private var color: Color { model.pace == .faster ? DSColor.success : (model.pace == .slower ? DSColor.warning : DSColor.accent) }
}

// MARK: - Score over time

private struct ScoreSeriesCard: View {
    let model: ProgressModel
    @State private var selection: Date?

    var body: some View {
        AnalysisCard("progress.score.title", identifier: "progress-score") {
            ChipMenu(label: Text(scopeTitle(model.scoreScope))) {
                Picker("progress.score.scope", selection: Binding(get: { model.scoreScope }, set: { model.scoreScope = $0 })) {
                    ForEach(ProgressModel.ScoreScope.allCases) { scope in Text(scopeTitle(scope)).tag(scope) }
                }
            }
            .accessibilityLabel(Text("progress.score.scope"))
        } content: {
            // The muscle choice gets its own line so the header never holds a title and two chips.
            if model.scoreScope == .muscle, !model.muscles.isEmpty {
                ChipMenu(label: Text(verbatim: muscleName(model.muscle ?? ""))) {
                    Picker("progress.score.muscle", selection: Binding(get: { model.muscle ?? "" }, set: { model.muscle = $0 })) {
                        ForEach(model.muscles, id: \.self) { key in Text(verbatim: muscleName(key)).tag(key) }
                    }
                }
                .accessibilityLabel(Text("progress.score.muscle"))
            }
            if let point = selectedPoint ?? model.scorePoints.last {
                AnalysisReadout(value: "\(Int(point.score.rounded()))", unit: "/ 100", caption: model.dateText(point.date))
            }
            if model.scorePoints.count >= 2 {
                chart
            } else if let only = model.scorePoints.last {
                // One score is no curve yet: where it stands.
                MiniRange(only.score, usual: LevelProgress.band(ScoreLevel(score: only.score)), scale: 0...100)
                AnalysisEmptyText(key: "progress.score.empty")
            } else {
                AnalysisEmptyText(key: "progress.score.empty")
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(model.scorePoints, id: \.date) { point in
                AreaMark(x: .value("date", point.date), y: .value("score", point.score))
                    .foregroundStyle(ChartFill.under(DSColor.accent))
                    .interpolationMethod(.monotone)
                    .accessibilityHidden(true)
                LineMark(x: .value("date", point.date), y: .value("score", point.score))
                    .foregroundStyle(DSColor.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let point = selectedPoint {
                RuleMark(x: .value("date", point.date)).foregroundStyle(DSColor.textTertiary)
                PointMark(x: .value("date", point.date), y: .value("score", point.score)).foregroundStyle(DSColor.textPrimary).symbolSize(60)
            }
        }
        .chartYScale(domain: 0...100)
        .chartXSelection(value: $selection)
        .chartDrawsIn([model.range.rawValue, "\(model.scoreScope)", model.muscle ?? ""])
        .scrubFeedback(selectedPoint?.date)
        .analysisAxes()
        .frame(height: 180)
        .accessibilityLabel(Text("progress.score.title"))
        .dsChartDescriptor(ChartAccessibility.descriptor(
            title: LocalizedText.text("progress.score.title", locale: model.locale),
            points: model.scorePoints.map { ChartSeriesPoint(date: $0.date, value: $0.score) },
            yTitle: LocalizedText.text("progress.score.title", locale: model.locale), locale: model.locale))
    }

    private var selectedPoint: ScorePoint? {
        selection.flatMap { ProgressModel.nearest(model.scorePoints, to: $0, at: \.date) }
    }

    private func scopeTitle(_ scope: ProgressModel.ScoreScope) -> LocalizedStringKey {
        switch scope {
        case .overall: "progress.score.scope.overall"
        case .exercise: "progress.score.scope.exercise"
        case .muscle: "progress.score.scope.muscle"
        }
    }

    private func muscleName(_ key: String) -> String { Muscle(rawValue: key)?.localizedName(locale: model.locale) ?? key }
}

// MARK: - Volume

private struct VolumeCard: View {
    let model: ProgressModel
    @State private var stacked = false
    @State private var selection: Date?

    /// One hue in six steps, darkest for the biggest groups, so the stack reads as one colour.
    private static let shades: [VolumeBucket: Double] = [.chest: 1, .back: 0.8, .shoulders: 0.62, .arms: 0.46, .legs: 0.32, .core: 0.2]

    var body: some View {
        AnalysisCard("progress.volume.title", identifier: "progress-volume") {
            ChipMenu(label: Text(stacked ? "progress.volume.mode.muscle" : "progress.volume.mode.total")) {
                Picker("progress.volume.mode", selection: $stacked.motion()) {
                    Text("progress.volume.mode.total").tag(false)
                    Text("progress.volume.mode.muscle").tag(true)
                }
            }
            .accessibilityLabel(Text("progress.volume.mode"))
        } content: {
            if let week = selectedWeek ?? model.volume.last {
                AnalysisReadout(
                    value: "\(week.totalSets)",
                    caption: LocalizedText.text("progress.volume.caption", locale: model.locale) + " · " + model.dateText(week.date)
                )
            }
            if model.volume.contains(where: { $0.totalSets > 0 }) {
                chart
                if stacked { legend }
            } else {
                AnalysisEmptyText(key: "progress.volume.empty")
            }
        }
    }

    private var selectedWeek: WeekVolume? { selection.flatMap { ProgressModel.nearest(model.volume, to: $0, at: \.date) } }

    private var chart: some View {
        Chart {
            ForEach(model.volume) { week in
                if stacked {
                    ForEach(VolumeBucket.allCases) { bucket in
                        BarMark(x: .value("week", week.date, unit: .weekOfYear), y: .value("sets", week.buckets[bucket] ?? 0))
                            .foregroundStyle(DSColor.accent.opacity(Self.shades[bucket] ?? 0.5))
                    }
                } else {
                    BarMark(x: .value("week", week.date, unit: .weekOfYear), y: .value("sets", week.totalSets))
                        .foregroundStyle(selectedWeek == nil || isPicked(week) ? DSColor.accent : DSColor.accent.opacity(0.4))
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                }
            }
            if stacked, let week = selectedWeek {
                RuleMark(x: .value("week", week.date, unit: .weekOfYear)).foregroundStyle(DSColor.textTertiary)
            }
        }
        .chartXSelection(value: $selection)
        .chartDrawsIn(model.range)
        .scrubFeedback(selectedWeek?.date)
        .analysisAxes()
        .frame(height: 180)
        .accessibilityLabel(Text("progress.volume.title"))
        .accessibilityValue(Text(verbatim: model.volume.last.map { "\($0.totalSets)" } ?? ""))
    }

    private func isPicked(_ week: WeekVolume) -> Bool { selectedWeek?.id == week.id }

    private var legend: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), alignment: .leading)], alignment: .leading, spacing: Spacing.xs) {
            ForEach(VolumeBucket.allCases) { bucket in
                HStack(spacing: Spacing.xxs) {
                    RoundedRectangle(cornerRadius: 2).fill(DSColor.accent.opacity(Self.shades[bucket] ?? 0.5)).frame(width: 10, height: 10)
                    Text(LocalizedStringKey.dynamic("progress.bucket.\(bucket.rawValue)")).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Calendar

/// Six months of training days as a grid of rounded cells, one column per week.
private struct FrequencyCard: View {
    let model: ProgressModel
    /// The day that was tapped; its cell is looked up, so a workout finished later counts.
    @State private var pickedDay: Int?
    private var picked: CalendarCell? { pickedDay.flatMap { day in model.calendarCells.first { $0.day == day } } }

    var body: some View {
        AnalysisCard("progress.frequency.title", identifier: "progress-frequency") {
            if workoutCount > 0 {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    HStack(spacing: Spacing.lg) {
                        WorkoutFigure(value: "\(workoutCount)", label: workoutCount == 1 ? "analysis.frequency.workout" : "analysis.frequency.workouts")
                        WorkoutFigure(value: "\(activeDays)", label: activeDays == 1 ? "analysis.frequency.day" : "analysis.frequency.days")
                        WorkoutFigure(value: perWeek, label: "analysis.frequency.perWeek")
                    }
                    grid
                    if let picked { detail(picked) }
                    HStack(spacing: Spacing.xs) {
                        Text("analysis.legend.less").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                        ForEach([0, 1, 2], id: \.self) { count in
                            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(color(count)).frame(width: 9, height: 9)
                        }
                        Text("analysis.legend.moreDays").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                    }
                    .accessibilityHidden(true)
                }
            } else {
                AnalysisEmptyText(key: "progress.frequency.empty")
            }
        }
    }

    /// Cells sized from the card's width; the grid keeps the shape of 7 rows by the number of weeks shown.
    private var grid: some View {
        let weeks = CGFloat((model.calendarCells.map(\.week).max() ?? 0) + 1)
        let gapRatio: CGFloat = 0.3
        return Canvas { context, size in
            let side = size.width / (weeks + (weeks - 1) * gapRatio)
            let gap = side * gapRatio
            for cell in model.calendarCells {
                let rect = CGRect(x: CGFloat(cell.week) * (side + gap), y: CGFloat(cell.weekday) * (side + gap), width: side, height: side)
                context.fill(Path(roundedRect: rect, cornerRadius: side * 0.28), with: .color(color(cell.workouts)))
                if cell.day == picked?.day {
                    context.stroke(
                        Path(roundedRect: rect.insetBy(dx: -1.5, dy: -1.5), cornerRadius: side * 0.36), with: .color(DSColor.textPrimary), lineWidth: 1.5
                    )
                }
            }
        }
        .overlay {
            GeometryReader { proxy in
                Color.clear.contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap in
                        let step = proxy.size.width / (weeks + (weeks - 1) * gapRatio) * (1 + gapRatio)
                        let week = Int(tap.location.x / step), weekday = Int(tap.location.y / step)
                        let cell = model.calendarCells.first { $0.week == week && $0.weekday == weekday }
                        withMotion(DSMotion.state) { pickedDay = cell?.day == pickedDay ? nil : cell?.day }
                    })
            }
        }
        .haptic(.selection, trigger: pickedDay)
        .aspectRatio((weeks + (weeks - 1) * gapRatio) / (7 + 6 * gapRatio), contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(Text("progress.frequency.summary \(workoutCount) \(activeDays)"))
        .accessibilityValue(picked.map { Text($0.date, format: .dateTime.weekday(.wide).day().month(.wide)) } ?? Text(verbatim: ""))
        .accessibilityAdjustableAction { step($0) }
    }

    /// Day by day for who cannot tap a cell; begins at the last one.
    private func step(_ direction: AccessibilityAdjustmentDirection) {
        let days = model.calendarCells.map(\.day).sorted()
        guard let last = days.last else { return }
        guard let pickedDay, let index = days.firstIndex(of: pickedDay) else { return self.pickedDay = last }
        self.pickedDay = days[min(max(index + (direction == .increment ? 1 : -1), 0), days.count - 1)]
    }

    private func detail(_ cell: CalendarCell) -> some View {
        HStack(spacing: Spacing.sm) {
            Text(cell.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
            Spacer(minLength: 0)
            Text(cell.workouts == 0 ? "progress.day.rest" : "progress.day.workouts \(cell.workouts)").font(DSFont.subheadline)
                .foregroundStyle(cell.workouts == 0 ? DSColor.textSecondary : DSColor.accent)
        }
        .padding(.horizontal, Spacing.sm + 4)
        .frame(minHeight: HitTarget.minimum)
        .background(DSColor.surfaceOverlay, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
        .dsTransition(.opacity)
    }

    private var workoutCount: Int { model.calendarCells.reduce(0) { $0 + $1.workouts } }
    private var activeDays: Int { model.calendarCells.filter { $0.workouts > 0 }.count }

    private var perWeek: String {
        (FrequencyCalendar.workoutsPerWeek(model.calendarCells) ?? 0).formatted(.number.precision(.fractionLength(1)).locale(model.locale))
    }

    private func color(_ count: Int) -> Color {
        switch count {
        case 0: DSColor.textPrimary.opacity(0.07)
        case 1: DSColor.accent.opacity(0.55)
        default: DSColor.accent
        }
    }
}

// MARK: - Bodyweight and relative strength

private struct BodyweightCard: View {
    let model: ProgressModel
    @State private var selection: Date?

    var body: some View {
        AnalysisCard("progress.body.title", identifier: "progress-body") {
            if let point = selectedWeight ?? model.bodyweightPoints.last {
                AnalysisReadout(value: model.weightText(point.weightKg), caption: model.dateText(point.date))
            }
            if model.bodyweightPoints.count >= 2 {
                chart
                relative
            } else {
                AnalysisEmptyText(key: "progress.body.empty")
            }
        }
    }

    private var selectedWeight: BodyweightPoint? { selection.flatMap { ProgressModel.nearest(model.bodyweightPoints, to: $0, at: \.date) } }

    private var chart: some View {
        Chart {
            ForEach(model.bodyweightPoints) { point in
                LineMark(x: .value("date", point.date), y: .value("weight", model.displayWeight(point.weightKg)))
                    .foregroundStyle(DSColor.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let point = selectedWeight {
                RuleMark(x: .value("date", point.date)).foregroundStyle(DSColor.textTertiary)
                PointMark(x: .value("date", point.date), y: .value("weight", model.displayWeight(point.weightKg)))
                    .foregroundStyle(DSColor.textPrimary).symbolSize(60)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXSelection(value: $selection)
        .chartDrawsIn(0)
        .scrubFeedback(selectedWeight?.date)
        .analysisAxes()
        .frame(height: 150)
    }

    @ViewBuilder private var relative: some View {
        if model.relativePoints.count >= 2 {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Divider().overlay(DSColor.separator)
                HStack(alignment: .firstTextBaseline) {
                    Text("progress.body.relative \(model.exerciseName)").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                    Spacer(minLength: Spacing.sm)
                    if let last = model.relativePoints.last {
                        Text(verbatim: "× " + last.ratio.formatted(.number.precision(.fractionLength(2)).locale(model.locale)))
                            .font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                    }
                }
                Chart(model.relativePoints) { point in
                    LineMark(x: .value("date", point.date), y: .value("ratio", point.ratio))
                        .foregroundStyle(DSColor.success)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartDrawsIn([model.range.rawValue, model.exerciseName])
                .analysisAxes()
                .frame(height: 110)
                .accessibilityLabel(Text("progress.body.relative \(model.exerciseName)"))
                .dsChartDescriptor(ChartAccessibility.descriptor(
                    title: model.exerciseName,
                    points: model.relativePoints.map { ChartSeriesPoint(date: $0.date, value: $0.ratio) },
                    yTitle: model.exerciseName, locale: model.locale))
            }
        }
    }
}
