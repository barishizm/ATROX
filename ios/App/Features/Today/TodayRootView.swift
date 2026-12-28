import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The overall 0–100 strength score on the Workout tab (P067): the number, what changed, and the
/// crowd of one hundred it is measured against.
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
        .screenIdentifier("today-root")
    }

    private func scored(provisional: Bool, missing: [String]) -> some View {
        Card {
            VStack(spacing: Spacing.md) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text("today.score.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if let overall = model.overall, !provisional {
                        OverallShareButton(score: overall.score, population: model.population)
                            .foregroundStyle(DSColor.textSecondary)
                    }
                }
                if let overall = model.overall {
                    let level = ScoreLevel(score: overall.score)
                    ScoreGauge(score: overall.score) {
                        VStack(spacing: Spacing.xxs) {
                            Text(verbatim: level.localizedName(locale: model.context.locale))
                                .font(DSFont.headline).foregroundStyle(DSColor.level(level))
                            changeText
                        }
                    }
                    .frame(maxWidth: 300)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("today-score-ring")
                    Text(model.population == .gym ? "today.score.crowd.gym" : "today.score.crowd")
                        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if provisional {
                    Label("today.score.provisional", systemImage: "hourglass")
                        .font(DSFont.footnote).foregroundStyle(DSColor.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    provisionalHint
                }
                WorkoutQuietButton(title: "workout.score.open", action: onOpenAnalysis)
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
            Text("today.score.change \(value > 0 ? "+\(value)" : "−\(abs(value))")")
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
            VStack(spacing: Spacing.md) {
                Text("today.score.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ScoreGauge(score: nil) {
                    Image(systemName: "lock.fill").font(DSFont.icon(.huge, weight: .regular)).foregroundStyle(DSColor.textTertiary)
                        .padding(.bottom, Spacing.lg)
                }
                    .frame(maxWidth: 260)
                Text(noScoreMessage).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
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
    var score: Double?
}
