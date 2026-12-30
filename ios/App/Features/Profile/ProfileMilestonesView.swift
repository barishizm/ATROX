import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The ladders a profile climbs, each with the way to its next rung. Tapping one shows the whole ladder.
struct MilestoneLadderKind: Identifiable, Hashable {
    enum Kind: String { case workouts, streak, weighIns }
    let kind: Kind
    let value: Int
    var id: String { kind.rawValue }

    var ladder: [Int] {
        switch kind {
        case .workouts: Milestone.Ladder.workouts
        case .streak: Milestone.Ladder.streakWeeks
        case .weighIns: Milestone.Ladder.weighIns
        }
    }

    var milestone: Milestone { Milestone.progress(value, ladder: ladder) }

    var title: LocalizedStringKey {
        switch kind {
        case .workouts: "profile.milestone.workouts"
        case .streak: "profile.milestone.streak"
        case .weighIns: "profile.milestone.weighins"
        }
    }

    var systemImage: String {
        switch kind {
        case .workouts: "dumbbell.fill"
        case .streak: "calendar"
        case .weighIns: "scalemass.fill"
        }
    }

    func rungLabel(_ rung: Int) -> LocalizedStringKey {
        switch kind {
        case .workouts: "profile.milestone.rung.workouts \(rung)"
        case .streak: "profile.milestone.rung.streak \(rung)"
        case .weighIns: "profile.milestone.rung.weighins \(rung)"
        }
    }
}

/// One milestone: a badge with the rungs reached, the title, "7 / 10" and the meter to the next rung.
struct MilestoneRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: MilestoneLadderKind
    @Environment(\.locale) private var locale

    var body: some View {
        let milestone = item.milestone
        let earned = milestone.tier > 0
        HStack(spacing: Spacing.md) {
            MilestoneBadge(systemImage: item.systemImage, tier: milestone.tier, earned: earned)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(item.title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if milestone.isComplete {
                        Text("profile.milestone.complete").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.highlight)
                    } else {
                        Text(verbatim: "\(milestone.value.formatted(.number.locale(locale))) / \(milestone.target.formatted(.number.locale(locale)))")
                            .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                    }
                }
                MeterBar(fraction: milestone.fraction, tint: DSColor.highlightFill, height: 6)
            }
            ProfileChevron()
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm + 2)
        .frame(minHeight: HitTarget.button)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A rounded badge: the ladder's symbol and, once earned, the rung number in a corner. Grey until the first rung.
struct MilestoneBadge: View {
    let systemImage: String
    let tier: Int
    let earned: Bool
    var size: CGFloat = 44

    var body: some View {
        let tint = earned ? DSColor.highlight : DSColor.textTertiary
        Image(systemName: systemImage)
            .font(DSFont.fitted(size * 0.42))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(earned ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if earned {
                    Text(verbatim: "\(tier)")
                        .font(DSFont.axis.weight(.bold))
                        .foregroundStyle(DSColor.onHighlight)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(DSColor.highlightFill, in: Circle())
                        .overlay(Circle().strokeBorder(DSColor.background, lineWidth: 2))
                        .offset(x: 5, y: 5)
                }
            }
            .accessibilityHidden(true)
    }
}

/// The strength score as a level to climb: current level, the meter through it and the points to the next.
struct LevelRow: View {
    let progress: LevelProgress?
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: Spacing.md) {
            let tint = progress.map { DSColor.level($0.level) } ?? DSColor.textTertiary
            Image(systemName: "bolt.fill")
                .font(DSFont.icon(.regular, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if let progress {
                    AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text(verbatim: progress.level.localizedName(locale: locale))
                            .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let next = progress.next, let points = progress.pointsToNext {
                            Text("profile.level.toNext \(points) \(next.localizedName(locale: locale))")
                                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
                        } else {
                            Text("profile.level.max").font(DSFont.footnote.weight(.semibold)).foregroundStyle(tint)
                        }
                    }
                    MeterBar(fraction: progress.next == nil ? 1 : progress.fraction, tint: DSColor.levelFill(progress.level), height: 6)
                } else {
                    Text("profile.level.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Text("profile.level.none").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // It opens nothing, but its bar ends where the bars under it end.
            if progress != nil { ProfileChevron().hidden() }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm + 2)
        .frame(minHeight: HitTarget.button)
        .accessibilityElement(children: .combine)
    }
}

/// The whole ladder of one milestone: every rung, ticked once reached, and how far the next one is.
struct MilestoneSheet: View {
    let item: MilestoneLadderKind
    var streak: WeekStreak?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        let milestone = item.milestone
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.lg) {
                    VStack(spacing: Spacing.sm) {
                        MilestoneBadge(systemImage: item.systemImage, tier: milestone.tier, earned: milestone.tier > 0, size: 72)
                        Text(verbatim: milestone.value.formatted(.number.locale(locale)))
                            .font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                        Text(item.title).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    if item.kind == .streak { RestWeeksCard(streak: streak ?? WeekStreak()) }
                    ProfileGroup {
                        ForEach(Array(item.ladder.enumerated()), id: \.offset) { index, rung in
                            if index > 0 { ProfileDivider(inset: 56) }
                            rungRow(rung, milestone: milestone)
                        }
                    }
                }
                .padding(.horizontal, Spacing.md)
                .padding(.bottom, Spacing.xl)
                .profileColumn()
            }
            .workoutScreen()
            .navigationTitle(item.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                DSToolbarItem(placement: .confirmationAction, role: .primary) {
                    Button("common.done") { dismiss() }.accessibilityIdentifier("milestone-done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(DSColor.background)
        .screenIdentifier("milestone-sheet")
    }

    private func rungRow(_ rung: Int, milestone: Milestone) -> some View {
        let reached = milestone.value >= rung
        let isNext = !reached && rung == milestone.target
        return HStack(spacing: Spacing.md) {
            Image(systemName: reached ? "checkmark.circle.fill" : (isNext ? "circle.dashed" : "circle"))
                .font(DSFont.icon(.large, weight: .regular))
                .foregroundStyle(reached ? DSColor.highlight : (isNext ? DSColor.textPrimary : DSColor.textTertiary))
                .frame(width: 24)
                .accessibilityHidden(true)
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                Text(item.rungLabel(rung))
                    .font(isNext ? DSFont.headline : DSFont.body)
                    .foregroundStyle(reached || isNext ? DSColor.textPrimary : DSColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if reached {
                    Text("profile.milestone.reached").font(DSFont.footnote).foregroundStyle(DSColor.highlight)
                } else if isNext {
                    Text("profile.milestone.toGo \(rung - milestone.value)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
            }
        }
        .padding(.horizontal, Spacing.md)
        .frame(minHeight: HitTarget.minimum + 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(reached ? .isSelected : [])
    }
}

/// The rest weeks behind the weekly streak: how many are ready, when the next one comes and what they do.
private struct RestWeeksCard: View {
    let streak: WeekStreak

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.sm) {
                Text("streak.rest.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Spacer(minLength: Spacing.sm)
                ForEach(0..<WeekStreak.maxRestWeeks, id: \.self) { index in
                    let ready = index < streak.restWeeks
                    Image(systemName: ready ? "moon.fill" : "moon")
                        .font(DSFont.subheadline.weight(.semibold))
                        .foregroundStyle(ready ? DSColor.highlight : DSColor.textTertiary)
                }
                .accessibilityHidden(true)
            }
            Group {
                let ready = streak.restWeeks > 0 ? Text("streak.rest.ready \(streak.restWeeks)") : Text("streak.rest.none")
                if let weeks = streak.weeksToNextRest {
                    Text("\(ready) · \(Text("streak.rest.next \(weeks)"))")
                } else { ready }
            }
            .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
            Text("streak.rest.explain \(WeekStreak.weeksPerRest) \(WeekStreak.maxRestWeeks)")
                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("streak-rest-weeks")
    }
}
