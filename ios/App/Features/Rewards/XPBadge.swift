import DataKit
import DesignSystem
import SwiftUI
import UIKit

/// The XP of the person beside the streak: a blue bolt in a ring that fills towards the next rank, and the total.
///
/// XP the person just earned flies into the bolt, the ring grows and the number rolls; a new rank is named for a moment.
/// All of it waits until the header can be seen. A sync or a deletion only changes the number.
struct XPBadge: View {
    let rewards: RewardCenter
    /// Nothing lies over the header.
    let isUncovered: Bool
    let action: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What the badge says; behind the real total while XP is on its way. Nil until the first total is known.
    @State private var shownXP: Int?
    /// How much of `rewards.earnedXP` was already played.
    @State private var playedXP = 0
    /// The gain on its way into the bolt, and how many there were.
    @State private var arrivingXP: Int?
    @State private var arrivals = 0
    @State private var landings = 0
    /// The ring closes once before a new rank starts it again.
    @State private var closesRing = false
    @State private var namedRank: Int?
    @ScaledMetric(relativeTo: .headline) private var ringSize: CGFloat = 24

    private struct Moment: Hashable {
        let isReady: Bool
        let total: Int
        let earned: Int
    }

    private var total: Int { rewards.snapshot.ledger.total }
    private var isReady: Bool { isUncovered && rewards.isLoaded && !rewards.coversHeader }
    private var rank: XPRank { XPRank(xp: shownXP ?? total) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                ring
                    .modifier(ArrivalPulse(trigger: landings))
                    .overlay { Sparks(trigger: landings, count: 8, reach: ringSize * 1.1, colors: [DSColor.xpFill, DSColor.xp]) }
                label
            }
            .fixedSize()
            .padding(.leading, Spacing.xs)
            .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .overlay(alignment: .leading) { if let arrivingXP { ArrivingXP(xp: arrivingXP) { self.arrivingXP = nil }.id(arrivals) } }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text("rewards.badge.a11y \(total) \(rewards.snapshot.rank.rank)"))
        .accessibilityHint(Text("rewards.chip.hint"))
        .accessibilityAction { action() }
        .accessibilityIdentifier("nutrition-xp")
        .task(id: Moment(isReady: isReady, total: total, earned: rewards.earnedXP)) { await catchUp() }
        .onChange(of: rewards.current) { old, _ in
            if case .rankUp(let rank)? = old, isUncovered { withMotion(DSMotion.celebrate) { namedRank = rank } }
        }
        .task(id: namedRank) {
            guard namedRank != nil else { return }
            landings += 1
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            withMotion(DSMotion.move) { namedRank = nil }
        }
    }

    // MARK: Parts

    private var ring: some View {
        ZStack {
            Circle().stroke(DSColor.xpFill.opacity(0.24), lineWidth: 3)
            Circle()
                .trim(from: 0, to: closesRing ? 1 : rank.fraction)
                .stroke(DSColor.xpFill, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "bolt.fill")
                .font(DSFont.fitted(ringSize * 0.5))
                .foregroundStyle(DSColor.xpFill)
        }
        .padding(1.5)
        .frame(width: ringSize, height: ringSize)
    }

    @ViewBuilder private var label: some View {
        if let namedRank {
            Text("rewards.rank \(namedRank)").font(DSFont.headline.monospacedDigit()).foregroundStyle(DSColor.xp)
                .dsTransition(.push(from: .bottom).combined(with: .opacity))
        } else {
            // In full: rounded to thousands, ten more would not show.
            Text(shownXP ?? total, format: .number.locale(locale))
                .font(DSFont.headline.monospacedDigit()).foregroundStyle(DSColor.textPrimary)
                .contentTransition(.numericText(value: Double(shownXP ?? total)))
                .dsTransition(.push(from: .bottom).combined(with: .opacity))
        }
    }

    // MARK: Catching up

    private func catchUp() async {
        guard isReady else { return }
        let gained = rewards.earnedXP - playedXP
        playedXP = rewards.earnedXP
        guard let before = shownXP, gained > 0, total > before else {
            closesRing = false
            shownXP = total
            return
        }
        // The toast says it out loud when it is the one that shows the XP.
        if rewards.gainedInPlace {
            UIAccessibility.post(notification: .announcement, argument: LocalizedText.text("rewards.a11y.gained \(gained)", locale: locale))
        }
        if !reduceMotion {
            arrivingXP = gained
            arrivals += 1
            try? await Task.sleep(for: .milliseconds(740))
            // Overtaken by the next log, which counts from here.
            guard !Task.isCancelled else { return }
            landings += 1
            if XPRank(xp: total).rank > XPRank(xp: before).rank {
                withMotion(DSMotion.draw) { closesRing = true }
                try? await Task.sleep(for: .milliseconds(700))
                closesRing = false
            }
        }
        withMotion(DSMotion.draw) { shownXP = total }
    }
}

/// "+10", rising from below the bolt and into it. Only there while it moves: unseen, the accessibility audit still found it.
private struct ArrivingXP: View {
    let xp: Int
    let onEnd: () -> Void
    @State private var isMoving = false

    var body: some View {
        Text(verbatim: "+\(xp)")
            .font(DSFont.headline.monospacedDigit()).foregroundStyle(DSColor.xp)
            .shadow(color: DSColor.background, radius: 4)
            .fixedSize()
            .keyframeAnimator(initialValue: Step(), trigger: isMoving) { view, step in
                view.scaleEffect(step.scale).opacity(step.opacity).offset(y: step.y)
            } keyframes: { _ in
                KeyframeTrack(\.y) {
                    CubicKeyframe(30, duration: 0.2)
                    LinearKeyframe(28, duration: 0.35)
                    CubicKeyframe(0, duration: 0.25)
                }
                KeyframeTrack(\.scale) {
                    SpringKeyframe(1.15, duration: 0.55, spring: .bouncy)
                    CubicKeyframe(0.4, duration: 0.25)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1, duration: 0.1)
                    LinearKeyframe(1, duration: 0.58)
                    LinearKeyframe(0, duration: 0.12)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { isMoving = true }
            .task {
                // The keyframes above take 0.8 s.
                try? await Task.sleep(for: .milliseconds(850))
                if !Task.isCancelled { onEnd() }
            }
    }

    private struct Step {
        var y = 38.0
        var scale = 0.5
        var opacity = 0.0
    }
}
