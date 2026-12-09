import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The overall 0–100 strength score on the Workout tab (P067): the ring on the left, what changed on the right.
/// Its model belongs to `WorkoutRootView`, which also feeds the week strip and today's day from it.
struct StrengthScoreCard: View {
    let model: TodayModel
    let onOpenAnalysis: () -> Void

    var body: some View {
        Group {
            switch model.status {
            case .noData: noScore
            case .provisional(let missing): scored(provisional: true, missing: missing)
            case .full: scored(provisional: false, missing: [])
            }
        }
        .accessibilityIdentifier("today-root")
    }

    private func scored(provisional: Bool, missing: [String]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(alignment: .center, spacing: Spacing.md) {
                    if let overall = model.overall {
                        ScoreRing(score: overall.score, diameter: 92, lineWidth: 9, showsLevel: false)
                            .accessibilityIdentifier("today-score-ring")
                    }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("today.score.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        if let overall = model.overall {
                            Text(verbatim: ScoreLevel(score: overall.score).localizedName(locale: model.context.locale))
                                .font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.level(ScoreLevel(score: overall.score)))
                        }
                        changeText
                        if provisional {
                            Label("today.score.provisional", systemImage: "hourglass")
                                .font(DSFont.footnote).foregroundStyle(DSColor.warning)
                        }
                    }
                    Spacer(minLength: 0)
                    if let overall = model.overall, !provisional {
                        OverallShareButton(score: overall.score, population: model.population)
                            .foregroundStyle(DSColor.textSecondary)
                    }
                }
                if provisional { provisionalHint }
                Button(action: onOpenAnalysis) {
                    HStack {
                        Text("workout.score.open")
                        Spacer()
                        Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).accessibilityHidden(true)
                    }
                    .font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.accent)
                    .frame(minHeight: HitTarget.minimum)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today-open-analysis")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-score-card")
    }

    @ViewBuilder
    private var changeText: some View {
        if let change = model.facts?.overallChange, abs(change) >= 0.5 {
            let value = Int(change.rounded())
            Text("today.score.change \(value > 0 ? "+\(value)" : "\(value)")")
                .font(DSFont.footnote).foregroundStyle(value > 0 ? DSColor.success : DSColor.textSecondary)
                .accessibilityIdentifier("today-score-change")
        }
    }

    private var provisionalHint: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("today.score.provisional.body").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let name = model.hintName {
                Label("today.score.hint \(name)", systemImage: "plus.circle")
                    .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.accent)
                    .accessibilityIdentifier("today-score-hint")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var noScore: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("today.score.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Text(noScoreMessage).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today-score-empty")
    }

    private var noScoreMessage: LocalizedStringKey {
        switch model.unavailable {
        case .noBodyweight: "today.score.none.weight"
        case .noProfile: "today.score.none.profile"
        case .noModel: "score.unavailable.model"
        default: "today.score.none"
        }
    }
}

/// What makes the Workout tab's score and plan reload: new data, or a changed active program or weekly plan.
struct TodayReload: Hashable {
    let data: AppContainer.DataRevision
    let plan: String?
}
