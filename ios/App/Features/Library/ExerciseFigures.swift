import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The user's own numbers for one exercise: the curve of what they can lift, where that stands among others, and the best set.
struct ExerciseFigures: View {
    let exerciseID: String
    let history: ExerciseHistoryModel
    let score: Double?
    @ScaledMetric(relativeTo: .subheadline) private var curveHeight: CGFloat = 64

    private var locale: Locale { history.context.locale }

    var body: some View {
        VStack(spacing: Spacing.sm + 4) {
            if let curve = ExerciseCurve(history.progress, unit: history.context.unit, locale: locale) {
                WorkoutLink(route: .exerciseHistory(id: exerciseID)) { curveCard(curve) }
                    .accessibilityIdentifier("open-exercise-history")
            }
            TilePair {
                if let score { scoreTile(score) }
                if let best = history.progress.heaviest?.input {
                    WorkoutLink(route: .exerciseHistory(id: exerciseID)) { bestTile(best) }
                }
            }
        }
        .buttonStyle(PressScaleStyle())
    }

    private func curveCard(_ curve: ExerciseCurve) -> some View {
        FigureTile(title: curve.title, value: curve.value, unit: Text(verbatim: curve.unit)) {
            VStack(spacing: Spacing.xs) {
                if curve.points.count > 1 { MiniLine(curve.points, span: curve.span).frame(height: curveHeight) }
                HStack {
                    if curve.points.count > 1 { Text(verbatim: day(curve.first)) }
                    Spacer(minLength: 0)
                    Text(verbatim: day(curve.last))
                }
                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
        }
    }

    private func scoreTile(_ score: Double) -> some View {
        let level = ScoreLevel(score: score)
        return NavigationLink { ExerciseScoreView(exerciseID: exerciseID) } label: {
            FigureTile(title: "exercise.detail.score", value: "\(Int(score.rounded()))", unit: Text(verbatim: level.localizedName(locale: locale))) {
                MiniRange(score, usual: LevelProgress.band(level), scale: 0...100, tint: DSColor.levelFill(level)).tilePicture()
            }
        }
        .accessibilityIdentifier("open-exercise-score")
    }

    @ViewBuilder private func bestTile(_ best: SetInput) -> some View {
        if history.progress.isBodyweightOnly {
            // The most in one set leads the page already; what they add up to is the other half.
            let total = history.progress.points.reduce(0) { $0 + $1.totalReps }
            FigureTile(title: "exprogress.tab.totalReps", value: total.formatted(.number.locale(locale))) { foot(history.progress.lastDate) }
        } else {
            FigureTile(
                title: "exercise.detail.bestSet", value: WeightFormat.load(kilograms: best.weightKg, unit: history.context.unit, locale: locale),
                unit: Text(verbatim: "× \(best.reps)")
            ) { foot(history.bestSetDate) }
        }
    }

    @ViewBuilder private func foot(_ date: Date?) -> some View {
        if let date { Text(verbatim: day(date)).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary) }
    }

    /// "23 Dec", with the year when it was another one.
    private func day(_ date: Date) -> String {
        let style = Date.FormatStyle(locale: locale).day().month(.abbreviated)
        return date.formatted(Calendar.current.isDate(date, equalTo: .now, toGranularity: .year) ? style : style.year())
    }
}

/// What the curve of an exercise shows: the estimated 1RM of each session, or the most repetitions in a set where nothing was
/// ever loaded. The figure is the best there has been, the line the last half year.
struct ExerciseCurve {
    let title: LocalizedStringKey
    let value: String
    let unit: String
    /// What the height of the line stands for at least, so that an ordinary week is no mountain.
    let span: Double
    let points: [MiniLine.Point]
    let first: Date
    let last: Date

    init?(_ progress: HistoryMath.ExerciseProgress, unit weightUnit: WeightUnit, locale: Locale, now: Date = .now, calendar: Calendar = .current) {
        let isBodyweight = progress.isBodyweightOnly
        let all: [(date: Date, value: Double)] = progress.points.compactMap { point in
            let value = isBodyweight ? Double(point.bestReps) : point.e1rmKg.map(weightUnit.value(fromKilograms:))
            return value.map { (point.date, $0) }
        }
        guard let best = all.map(\.value).max(), let newest = all.last else { return nil }
        let since = calendar.date(byAdding: .month, value: -6, to: now) ?? now
        let recent = all.filter { $0.date >= since }
        // Someone who came back after a long break still sees where they were.
        let shown = recent.count > 1 ? recent : all
        title = isBodyweight ? "exercise.detail.bestSet" : "exercise.detail.e1rm"
        value = best.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
        unit = isBodyweight ? LocalizedText.string("recap.reps", locale: locale) : weightUnit.symbol
        span = isBodyweight ? 5 : weightUnit.value(fromKilograms: 10)
        points = shown.map { MiniLine.Point(x: $0.date.timeIntervalSinceReferenceDate, y: $0.value) }
        first = shown.first?.date ?? newest.date
        last = newest.date
    }
}
