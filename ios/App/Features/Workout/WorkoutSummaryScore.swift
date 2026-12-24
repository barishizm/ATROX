import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// What the workout did to the Strength Score: the overall number and the lifts that were trained.
struct ScoreChange: Equatable {
    struct Lift: Identifiable, Equatable {
        let id: String
        let name: String
        let before: Double?
        let after: Double
        var delta: Double? { before.map { after - $0 } }
    }

    let before: Double?
    let after: Double?
    /// Too few movement patterns yet, as the Today page says too.
    let isProvisional: Bool
    let population: ReferencePopulation
    /// The trained lifts that have a score, the ones that moved most first.
    let lifts: [Lift]

    init(before: ScoreOverview?, after: ScoreOverview, workout: WorkoutSnapshot, names: [ExerciseRef: String]) {
        // Another reference group or model measures differently: that is no progress.
        let before = before?.population == after.population && before?.modelVersion == after.modelVersion ? before : nil
        // A movement trained for the first time changes what the number is made of: that is neither progress nor a loss.
        let isComparable = before?.overall?.patterns == after.overall?.patterns
        self.before = isComparable ? before?.overall?.score : nil
        self.after = after.overall?.score
        isProvisional = after.overall?.provisional ?? false
        population = after.population
        var seen: Set<String> = []
        lifts = workout.exercises.compactMap { exercise -> Lift? in
            guard case .catalog(let id) = exercise.ref, exercise.sets.contains(where: \.input.isCompleted) else { return nil }
            let scored = ScoreCalculator.scoringId(id)
            guard let score = after.exercises[scored]?.score.score, seen.insert(scored).inserted else { return nil }
            return Lift(id: scored, name: names[exercise.ref] ?? "—", before: before?.exercises[scored]?.score.score, after: score)
        }
        .sorted { ($0.delta ?? 0) > ($1.delta ?? 0) }
    }

    var isEmpty: Bool { after == nil && lifts.isEmpty }
    /// The workout moved the person into a higher level.
    var levelUp: ScoreLevel? {
        guard let before, let after, after > before else { return nil }
        let level = ScoreLevel(score: after)
        return level == ScoreLevel(score: before) ? nil : level
    }
}

/// The score before the workout stands there first; when the page reaches it the light runs on to the new one.
struct WorkoutScoreSection: View {
    let change: ScoreChange
    @Environment(\.locale) private var locale
    @State private var isRevealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            WorkoutSectionTitle("summary.score")
            if let after = change.after { overall(after) }
            VStack(spacing: 0) {
                ForEach(change.lifts.prefix(5)) { row($0) }
            }
        }
        .onScrollVisibilityChange(threshold: 0.35) { if $0 { isRevealed = true } }
        .accessibilityIdentifier("summary-score")
    }

    private func overall(_ after: Double) -> some View {
        let shown = isRevealed ? after : change.before
        let level = ScoreLevel(score: shown ?? after)
        return VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                CountUpText(from: Int((change.before ?? 0).rounded()), to: Int((shown ?? 0).rounded()), duration: 0.7)
                    .dsHero(.stage).foregroundStyle(DSColor.textPrimary)
                Text(verbatim: level.localizedName(locale: locale)).font(DSFont.title).foregroundStyle(DSColor.level(level))
                    .contentTransition(.opacity)
                Spacer(minLength: Spacing.sm)
                if let before = change.before { delta(after - before, font: DSFont.headline) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            PopulationField(score: shown)
            if let reached = change.levelUp, isRevealed {
                Text("summary.score.level \(reached.localizedName(locale: locale))").font(DSFont.headline)
                    .foregroundStyle(DSColor.level(reached))
            } else {
                Text(change.population == .gym ? "onboarding.lifts.stronger \(PopulationField.passed(after))" : "today.score.crowd")
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
            if change.isProvisional {
                Label("today.score.provisional", systemImage: "hourglass").font(DSFont.footnote).foregroundStyle(DSColor.warning)
            }
        }
        .dsAnimation(DSMotion.state, value: isRevealed)
        .accessibilityElement(children: .combine)
    }

    private func row(_ lift: ScoreChange.Lift) -> some View {
        HStack(spacing: Spacing.sm) {
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                Text(verbatim: lift.name).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let change = lift.delta { delta(change, font: DSFont.footnote.weight(.semibold)) }
            }
            Text(verbatim: "\(Int(lift.after.rounded()))").font(DSFont.numericMedium)
                .foregroundStyle(DSColor.level(ScoreLevel(score: lift.after)))
                .frame(minWidth: 34, alignment: .trailing)
        }
        .padding(.vertical, Spacing.sm + 2)
        .overlay(alignment: .bottom) { WorkoutHairline() }
        .accessibilityElement(children: .combine)
    }

    /// "+1.4" where it rose. A score that eased off is not celebrated and not scolded.
    @ViewBuilder private func delta(_ value: Double, font: Font) -> some View {
        if abs(value) >= 0.05 {
            let text = abs(value).formatted(.number.precision(.fractionLength(1)).locale(locale))
            Text(verbatim: (value > 0 ? "+" : "−") + text).font(font).monospacedDigit()
                .foregroundStyle(value > 0 ? DSColor.success : DSColor.textSecondary)
        }
    }
}
