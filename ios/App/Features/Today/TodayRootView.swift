import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The overall 0–100 strength score that opens the Workout tab: the dial and the number, nothing else (KARARLAR 16o). Only a
/// score that is not settled yet, or missing, says in a line what it needs.
/// Its model belongs to `WorkoutRootView`, which also feeds the week strip and today's day from it.
struct StrengthScoreDial: View {
    let model: TodayModel
    @Environment(\.isTabSelected) private var isTabSelected

    var body: some View {
        VStack(spacing: Spacing.md) {
            if let overall = model.overall {
                ScoreGauge(score: overall.score, isOnScreen: isTabSelected) { EmptyView() }
                    .frame(maxWidth: 300)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("today.score.title"))
                    .accessibilityValue(spoken(overall.score))
                    .accessibilityIdentifier("today-score-ring")
                if case .provisional = model.status { provisionalHint }
            } else {
                noScore
            }
        }
        .frame(maxWidth: .infinity)
        .screenIdentifier("today-root")
    }

    private func spoken(_ score: Double) -> Text {
        Text(verbatim: "\(Int(score.rounded())), \(ScoreLevel(score: score).localizedName(locale: model.context.locale))")
    }

    private var provisionalHint: some View {
        VStack(spacing: Spacing.xs) {
            Label("today.score.provisional", systemImage: "hourglass").foregroundStyle(DSColor.warning)
            if let name = model.hintName {
                Text("today.score.hint \(name)").foregroundStyle(DSColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("today-score-hint")
            }
        }
        .font(DSFont.footnote)
    }

    private var noScore: some View {
        VStack(spacing: Spacing.md) {
            ScoreGauge(score: nil) {
                Image(systemName: "lock.fill").font(DSFont.icon(.huge, weight: .regular)).foregroundStyle(DSColor.textTertiary)
                    .padding(.bottom, Spacing.lg)
            }
            .frame(maxWidth: 260)
            Text(noScoreMessage).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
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
