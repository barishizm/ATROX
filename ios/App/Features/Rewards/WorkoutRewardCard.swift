import DataKit
import DesignSystem
import SwiftUI

/// What the workout earned: once the page reaches it the coach reacts, the XP counts up and the rank meter fills.
struct WorkoutRewardCard: View {
    let change: ProgressionChange
    let rank: XPRank
    let hasRecords: Bool

    @State private var hop = 0
    @State private var isRevealed = false

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.md) {
            MascotView(pose: hasRecords ? .flex : .lift, size: 96, breathes: true, hopTrigger: hop, popsIn: true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                CountUpText(to: isRevealed ? change.gainedXP : 0, duration: 0.9) { "+\($0) XP" }
                    .font(.system(.largeTitle, weight: .heavy).width(.condensed).monospacedDigit())
                    .foregroundStyle(DSColor.accent)
                Text("rewards.rank \(rank.rank)").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                GlintMeter(fraction: isRevealed ? rank.fraction : 0, tint: DSColor.accent, height: 9)
                HStack(spacing: Spacing.sm) {
                    Text("rewards.rank.next \(rank.remaining)").font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                    if let days = change.streakExtendedTo {
                        Label { Text(verbatim: "\(days)") } icon: { FlickerFlame(size: 11) }
                            .font(DSFont.caption.weight(.bold))
                            .foregroundStyle(DSColor.highlight)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.md)
        .dsChromeSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("summary-reward")
        .onScrollVisibilityChange(threshold: 0.5) { visible in
            guard visible, !isRevealed else { return }
            isRevealed = true
            hop += 1
        }
    }
}
