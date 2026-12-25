import DataKit
import DesignSystem
import SwiftUI

/// How many minutes of cardio a week the user aims for.
struct CardioGoalSheet: View {
    let center: CardioCenter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    /// The goal in steps of ten minutes.
    @State private var tick: Int

    private static let step = CardioCenter.goalStep
    private static let ticks = (CardioCenter.goalRange.lowerBound / step)...(CardioCenter.goalRange.upperBound / step)

    init(center: CardioCenter) {
        self.center = center
        _tick = State(initialValue: center.weeklyGoal / Self.step)
    }

    private var minutes: Int { tick * Self.step }
    private var text: String { CardioFormat(locale: locale, usesMiles: false).minutes(minutes) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: Spacing.md) {
                        Text(verbatim: text).dsHero(.number).foregroundStyle(DSColor.textPrimary)
                            .contentTransition(.numericText())
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                            .accessibilityHidden(true)
                        RulerDial(tick: $tick, in: Self.ticks, majorEvery: 5, value: text) { "\($0 * Self.step)" }
                            .accessibilityLabel("cardio.goal.title")
                            .accessibilityIdentifier("cardio-goal-minutes")
                        Text("cardio.goal.hint \(CardioMath.weeklyGoalMinutes)")
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(Spacing.md)
                }
                .scrollBounceBehavior(.basedOnSize)
                PrimaryButton("common.save") {
                    center.setWeeklyGoal(minutes)
                    Haptics.play(.success)
                    dismiss()
                }
                .accessibilityIdentifier("cardio-goal-save")
                .padding(Spacing.md)
            }
            .background(DSColor.surface.ignoresSafeArea())
            .navigationTitle("cardio.goal.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                    .sharedBackgroundVisibility(.hidden)
            }
        }
        .flatSheet([.medium])
        .screenIdentifier("cardio-goal-sheet")
    }
}
