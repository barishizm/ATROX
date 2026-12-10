import Charts
import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The Progress section of the Analysis tab (P068): one range switch for the whole section, then a glass card per
/// chart. Each card leads with its number; scrubbing a chart moves that number to the point under the finger.
struct ProgressChartsView: View {
    let model: ProgressModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            TextTabs(
                items: ChartRange.allCases, selection: Binding(get: { model.range }, set: { model.range = $0 }),
                title: { LocalizedStringKey.dynamic("progress.range.\($0.rawValue)") }
            ) { "progress-range-\($0.rawValue)" }
                .padding(.horizontal, Spacing.xs)
                .accessibilityLabel(Text("progress.range"))
                .accessibilityIdentifier("progress-range-picker")
            if model.hasData {
                E1RMCard(model: model)
                ScoreSeriesCard(model: model)
                VolumeCard(model: model)
                FrequencyCard(model: model)
                BodyweightCard(model: model)
            } else {
                Card {
                    HStack(alignment: .top, spacing: Spacing.sm) {
                        Image(systemName: "chart.xyaxis.line").foregroundStyle(DSColor.accent).accessibilityHidden(true)
                        Text(emptyMessage).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("progress-empty")
            }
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

/// Estimated 1RM of one exercise: sessions, trend, plateau stretches and the Pro outlook; the pace verdict underneath.
private struct E1RMCard: View {
    let model: ProgressModel
    @Environment(AppContainer.self) private var container
    @State private var selection: Date?

    private struct Row: Identifiable {
        let date: Date
        let mid: Double
        let low: Double
        let high: Double
        var id: Date { date }
    }

    var body: some View {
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
            if let point = selectedPoint ?? model.e1rmPoints.last {
                AnalysisReadout(
                    value: model.weightText(point.e1rmKg), caption: model.dateText(point.date),
                    note: point.isRecord ? "progress.record" : nil
                )
            }
            if model.e1rmPoints.count >= 2 {
                chart
                legend
                if isLocked && hasProContent { LockedFeatureCard(feature: .forecast) }
            } else {
                AnalysisEmptyText(key: "progress.e1rm.empty")
            }
            Divider().overlay(DSColor.separator)
            PaceFooter(model: model)
        }
    }

    private var selectedPoint: ProgressPoint? {
        selection.flatMap { ProgressModel.nearest(model.e1rmPoints, to: $0, at: \.date) }
    }

    /// Forecast and plateau analysis are Pro (P091); the e1RM line, trend and records stay free.
    private var isLocked: Bool { FeatureGate.isLocked(.forecast, isPro: container.purchases.isPro) }

    private var hasProContent: Bool { model.progress?.forecast.isEmpty == false || !model.plateauZones.isEmpty }

    private var forecastRows: [Row] {
        guard !isLocked, let last = model.e1rmPoints.last, let progress = model.progress, !progress.forecast.isEmpty else { return [] }
        let anchor = Row(date: last.date, mid: last.e1rmKg, low: last.e1rmKg, high: last.e1rmKg)
        return [anchor] + progress.forecast.map { Row(date: $0.date, mid: $0.e1rmKg, low: $0.low, high: $0.high) }
    }

    private var xDomain: ClosedRange<Date> {
        let start = model.rangeStartDate ?? model.e1rmPoints.first?.date ?? Date()
        let end = max(forecastRows.last?.date ?? .distantPast, model.e1rmPoints.last?.date ?? Date())
        return start...max(end, start.addingTimeInterval(86_400))
    }

    private var chart: some View {
        Chart {
            ForEach(Array((isLocked ? [] : model.plateauZones).enumerated()), id: \.offset) { _, zone in
                RectangleMark(
                    xStart: .value("start", ScoreCalculator.date(ofDay: zone.startDay)), xEnd: .value("end", ScoreCalculator.date(ofDay: zone.endDay))
                )
                .foregroundStyle(DSColor.warning.opacity(0.12))
            }
            ForEach(forecastRows) { row in
                AreaMark(
                    x: .value("date", row.date), yStart: .value("low", model.displayWeight(row.low)),
                    yEnd: .value("high", model.displayWeight(row.high)), series: .value("s", "band")
                )
                .foregroundStyle(DSColor.accent.opacity(0.16))
                LineMark(x: .value("date", row.date), y: .value("e1RM", model.displayWeight(row.mid)), series: .value("s", "forecast"))
                    .foregroundStyle(DSColor.accent.opacity(0.7)).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 4]))
            }
            ForEach(model.progress?.trendLine ?? []) { point in
                LineMark(x: .value("date", point.date), y: .value("e1RM", model.displayWeight(point.e1rmKg)), series: .value("s", "trend"))
                    .foregroundStyle(DSColor.textTertiary).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            ForEach(model.e1rmPoints) { point in
                LineMark(x: .value("date", point.date), y: .value("e1RM", model.displayWeight(point.e1rmKg)), series: .value("s", "sessions"))
                    .foregroundStyle(DSColor.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                if point.isRecord {
                    PointMark(x: .value("date", point.date), y: .value("e1RM", model.displayWeight(point.e1rmKg)))
                        .foregroundStyle(DSColor.highlight).symbolSize(44)
                }
            }
            if let point = selectedPoint {
                RuleMark(x: .value("date", point.date)).foregroundStyle(DSColor.textTertiary).lineStyle(StrokeStyle(lineWidth: 1))
                PointMark(x: .value("date", point.date), y: .value("e1RM", model.displayWeight(point.e1rmKg)))
                    .foregroundStyle(DSColor.textPrimary).symbolSize(60)
            }
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXSelection(value: $selection)
        .scrubFeedback(selectedPoint?.date)
        .analysisAxes()
        .frame(height: 220)
        .accessibilityLabel(Text("progress.e1rm.title"))
        .accessibilityValue(Text(verbatim: model.e1rmPoints.last.map { model.weightText($0.e1rmKg) } ?? ""))
    }

    private var legend: some View {
        HStack(spacing: Spacing.md) {
            LegendKey(title: "progress.legend.record", tint: DSColor.highlight, shape: .dot)
            if !isLocked, !model.plateauZones.isEmpty { LegendKey(title: "progress.legend.plateau", tint: DSColor.warning, shape: .block) }
            if !isLocked, model.progress?.forecast.isEmpty == false { LegendKey(title: "progress.legend.forecast", tint: DSColor.accent, shape: .dash) }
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
                Text("progress.pace.unknown").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .faster, .onTrack, .slower:
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Image(systemName: icon).foregroundStyle(color).accessibilityHidden(true)
                    Text(headline).font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let observed = model.observedPercentText, let expected = model.expectedPercentText {
                    Text("progress.pace.detail \(observed) \(expected)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("progress.pace.explain").font(DSFont.caption).foregroundStyle(DSColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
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

private struct LegendKey: View {
    enum Shape { case dot, block, dash }
    let title: LocalizedStringKey
    let tint: Color
    let shape: Shape

    var body: some View {
        HStack(spacing: Spacing.xxs) {
            switch shape {
            case .dot: Circle().fill(tint).frame(width: 7, height: 7)
            case .block: RoundedRectangle(cornerRadius: 2).fill(tint.opacity(0.4)).frame(width: 10, height: 8)
            case .dash: Capsule().fill(tint).frame(width: 10, height: 2)
            }
            Text(title).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
        }
    }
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
        .scrubFeedback(selectedPoint?.date)
        .analysisAxes()
        .frame(height: 180)
        .accessibilityLabel(Text("progress.score.title"))
        .dsChartDescriptor(ChartAccessibility.descriptor(
            title: String(localized: "progress.score.title", locale: model.locale),
            points: model.scorePoints.map { ChartSeriesPoint(date: $0.date, value: $0.score) },
            yTitle: String(localized: "progress.score.title", locale: model.locale), locale: model.locale))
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
                Picker("progress.volume.mode", selection: $stacked.animation(.snappy)) {
                    Text("progress.volume.mode.total").tag(false)
                    Text("progress.volume.mode.muscle").tag(true)
                }
            }
            .accessibilityLabel(Text("progress.volume.mode"))
        } content: {
            if let week = selectedWeek ?? model.volume.last {
                AnalysisReadout(
                    value: "\(week.totalSets)",
                    caption: String(localized: "progress.volume.caption", locale: model.locale) + " · " + model.dateText(week.date)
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
                        .foregroundStyle(isPicked(week) ? DSColor.textPrimary : DSColor.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                }
            }
            if stacked, let week = selectedWeek {
                RuleMark(x: .value("week", week.date, unit: .weekOfYear)).foregroundStyle(DSColor.textTertiary)
            }
        }
        .chartXSelection(value: $selection)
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
                    Text(LocalizedStringKey.dynamic("progress.bucket.\(bucket.rawValue)")).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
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
                    HStack(spacing: Spacing.xxs) {
                        Text("analysis.legend.less").font(DSFont.caption).foregroundStyle(DSColor.textTertiary)
                        ForEach([0, 1, 2], id: \.self) { count in
                            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(color(count)).frame(width: 9, height: 9)
                        }
                        Text("analysis.legend.moreDays").font(DSFont.caption).foregroundStyle(DSColor.textTertiary)
                    }
                    .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text("progress.frequency.summary \(workoutCount) \(activeDays)"))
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
            }
        }
        .aspectRatio((weeks + (weeks - 1) * gapRatio) / (7 + 6 * gapRatio), contentMode: .fit)
        .accessibilityHidden(true)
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
