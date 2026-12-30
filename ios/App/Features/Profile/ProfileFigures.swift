import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// What the training adds up to: the workouts by month, the hours, the weight moved, and the strength score inside its level.
/// Only for someone who has trained; what is not known is left out.
struct ProfileFigures: View {
    let totals: TrainingTotals
    let score: Double?
    let context: HistoryContext
    let onHistory: () -> Void
    let onScore: () -> Void

    var body: some View {
        if totals.workouts > 0 {
            VStack(alignment: .leading, spacing: Spacing.sm + 4) {
                WorkoutSectionTitle("profile.figures.title")
                TilePair {
                    Button(action: onHistory) {
                        FigureTile(title: "profile.stat.workouts", value: number(Double(totals.workouts))) {
                            MiniBars(totals.months.map(Double.init), current: totals.months.count - 1).tilePicture()
                        }
                    }
                    .accessibilityIdentifier("profile-stat-workouts")
                    Button(action: onHistory) {
                        let time = Self.time(totals.duration)
                        let unit = Text(time.isHours ? "profile.stat.hours" : "profile.stat.minutes")
                        FigureTile(title: "profile.stat.time", value: number(time.value), unit: unit) {
                            perWorkout(context.durationText(totals.duration / Double(totals.workouts)))
                        }
                    }
                    .accessibilityIdentifier("profile-stat-time")
                }
                if totals.volumeKg > 0 || score != nil {
                    TilePair {
                        if totals.volumeKg > 0 { liftedTile }
                        if let score { scoreTile(score) }
                    }
                }
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("profile-figures")
        }
    }

    private var liftedTile: some View {
        Button(action: onHistory) {
            FigureTile(
                title: "profile.stat.lifted", value: number(context.unit.value(fromKilograms: totals.volumeKg)),
                unit: Text(verbatim: context.unit.symbol)
            ) {
                perWorkout(WeightFormat.total(kilograms: totals.volumeKg / Double(totals.workouts), unit: context.unit, locale: context.locale))
            }
        }
        .accessibilityIdentifier("profile-stat-lifted")
    }

    private func scoreTile(_ score: Double) -> some View {
        let level = ScoreLevel(score: score)
        return Button(action: onScore) {
            FigureTile(title: "profile.stat.score", value: "\(Int(score.rounded()))", unit: Text(verbatim: level.localizedName(locale: context.locale))) {
                MiniRange(score, usual: LevelProgress.band(level), scale: 0...100, tint: DSColor.levelFill(level)).tilePicture()
            }
        }
        .accessibilityIdentifier("profile-stat-score")
    }

    private func perWorkout(_ value: String) -> some View {
        TileWords(title: value, note: LocalizedText.string("profile.stat.perWorkout", locale: context.locale))
    }

    private func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0)).locale(context.locale)) }

    /// Whole hours; minutes before the first one is full.
    nonisolated static func time(_ seconds: TimeInterval) -> (value: Double, isHours: Bool) {
        seconds >= 3_600 ? ((seconds / 3_600).rounded(), true) : ((max(seconds, 0) / 60).rounded(), false)
    }
}
