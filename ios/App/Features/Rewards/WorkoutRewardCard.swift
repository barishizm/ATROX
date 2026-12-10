import DataKit
import DesignSystem
import SwiftUI

/// The top of the workout summary: the coach reacts, the XP counts up and the rank meter fills. With a record the
/// coach flexes and confetti falls once.
struct WorkoutRewardCard: View {
    let change: ProgressionChange
    let rank: XPRank
    let hasRecords: Bool

    @State private var burst = 0
    @State private var hop = 0

    var body: some View {
        ZStack(alignment: .top) {
            HStack(alignment: .center, spacing: Spacing.md) {
                MascotView(pose: hasRecords ? .flex : .lift, size: 96, breathes: true, hopTrigger: hop, popsIn: true)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    CountUpText(to: change.gainedXP, duration: 0.9, delay: 0.35) { "+\($0) XP" }
                        .font(.system(.largeTitle, design: .rounded, weight: .heavy).monospacedDigit())
                        .foregroundStyle(DSColor.accent)
                    Text("rewards.rank \(rank.rank)").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    GlintMeter(fraction: rank.fraction, tint: DSColor.accent, height: 9)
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
            .glassEffect(Glass.regular.tint(dsGlassDim), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            if hasRecords {
                ConfettiBurst(trigger: burst, origin: UnitPoint(x: 0.2, y: 0.6), count: 70, duration: 2.4)
                    .frame(height: 420)
                    .offset(y: -40)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("summary-reward")
        .task {
            try? await Task.sleep(for: .milliseconds(450))
            hop += 1
            Haptics.play(.success)
            if hasRecords {
                try? await Task.sleep(for: .milliseconds(300))
                burst += 1
            }
        }
    }
}
