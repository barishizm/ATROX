import DataKit
import DesignSystem
import SwiftUI

/// The three daily goals, with what each one looks like.
struct DailyGoalKind {
    let goal: ProgressionChange.Goal
    init(_ goal: ProgressionChange.Goal) { self.goal = goal }

    var title: LocalizedStringKey {
        switch goal {
        case .meals: "rewards.goal.meals"
        case .water: "rewards.goal.water"
        case .workout: "rewards.goal.workout"
        }
    }

    var systemImage: String {
        switch goal {
        case .meals: "fork.knife"
        case .water: "drop.fill"
        case .workout: "dumbbell.fill"
        }
    }

    var tint: Color {
        switch goal {
        case .meals: DSColor.nutritionGreen
        case .water: DSColor.nutritionWater
        case .workout: DSColor.accent
        }
    }

    func fraction(_ goals: DailyGoals) -> Double {
        switch goal {
        case .meals: goals.mealFraction
        case .water: goals.waterFraction
        case .workout: goals.workoutFraction
        }
    }

    func isDone(_ goals: DailyGoals) -> Bool {
        switch goal {
        case .meals: goals.mealsDone
        case .water: goals.waterDone
        case .workout: goals.workoutDone
        }
    }
}

// MARK: - Rank chip

/// The rank in a ring that fills with XP: a round glass button that opens the progress sheet. Bounces when the rank
/// or the XP changes.
struct RankChip: View {
    @Environment(AppContainer.self) private var container
    @State private var showsSheet = false
    var size: CGFloat = HitTarget.minimum

    var body: some View {
        let snapshot = container.rewards.snapshot
        Button { showsSheet = true } label: {
            ZStack {
                Circle().stroke(DSColor.textPrimary.opacity(0.14), lineWidth: 3.5)
                Circle()
                    .trim(from: 0, to: max(snapshot.rank.fraction, 0.02))
                    .stroke(DSColor.accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .dsAnimation(DSMotion.draw, value: snapshot.rank.fraction)
                Text(verbatim: "\(snapshot.rank.rank)")
                    .font(DSFont.fitted(size * 0.34))
                    .foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: Double(snapshot.rank.rank)))
            }
            .padding(5)
            .frame(width: size, height: size)
            .dsChromeSurface(Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .symbolEffect(.bounce, value: snapshot.ledger.total)
        .keyframeAnimator(initialValue: 1.0, trigger: snapshot.ledger.total) { content, scale in
            content.scaleEffect(scale)
        } keyframes: { _ in
            CubicKeyframe(1.18, duration: 0.14)
            SpringKeyframe(1.0, duration: 0.45, spring: .bouncy)
        }
        .accessibilityLabel(Text("rewards.chip.a11y \(snapshot.rank.rank) \(snapshot.ledger.total)"))
        .accessibilityHint(Text("rewards.chip.hint"))
        .accessibilityIdentifier("rewards-chip")
        .sheet(isPresented: $showsSheet) { RewardsSheet() }
    }
}

// MARK: - Progress card

/// The Profile's view of the game: the mascot's line for today, the rank meter and today's goals. Opens the sheet.
struct ProgressCard: View {
    @Environment(AppContainer.self) private var container
    @State private var showsSheet = false

    var body: some View {
        let snapshot = container.rewards.snapshot
        let line = CoachLine(snapshot, hour: Calendar.current.component(.hour, from: Date()))
        Button { showsSheet = true } label: {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(alignment: .center, spacing: Spacing.sm) {
                    MascotView(pose: line.pose, size: 64, reactsToTap: false)
                    line.text
                        .font(DSFont.subheadline)
                        .foregroundStyle(DSColor.textPrimary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(DSFont.icon(.small)).foregroundStyle(DSColor.textTertiary)
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text("rewards.rank \(snapshot.rank.rank)").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: "\(snapshot.rank.earned) / \(snapshot.rank.needed) XP")
                            .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                    }
                    GlintMeter(fraction: snapshot.rank.fraction, tint: DSColor.accent, height: 8)
                }
                DailyGoalsRow(goals: snapshot.goals).frame(maxWidth: .infinity)
            }
            .padding(Spacing.md)
            .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("rewards.chip.hint"))
        .accessibilityIdentifier("profile-progress")
        .sheet(isPresented: $showsSheet) { RewardsSheet() }
    }
}

// MARK: - Coach line

/// What the mascot says about today, and how it looks saying it. Plain rules on the day's state; no randomness, so
/// the line can be trusted.
struct CoachLine {
    let pose: MascotPose
    let text: Text

    init(_ snapshot: ProgressionSnapshot, hour: Int) {
        let goals = snapshot.goals
        if goals.isPerfect {
            pose = .trophy
            text = Text("rewards.line.perfect")
        } else if !snapshot.activeToday && snapshot.streak > 0 && hour >= 18 {
            pose = .worried
            text = Text("rewards.line.atRisk \(snapshot.streak)")
        } else if !snapshot.activeToday && snapshot.streak > 0 {
            pose = .streak
            text = Text("rewards.line.keepStreak \(snapshot.streak)")
        } else if !snapshot.activeToday {
            pose = hour < 11 ? .welcome : .happy
            text = Text("rewards.line.start")
        } else if hour >= 22 {
            // Late at night, after something was logged: no more nudging, just rest.
            pose = .sleep
            text = Text("rewards.line.rest")
        } else if !goals.mealsDone {
            pose = .eat
            text = Text("rewards.line.meals \(XPRules.mealGoal - goals.meals)")
        } else if !goals.waterDone {
            pose = .water
            let glasses = Int(((goals.waterGoalMl - goals.waterMl) / NutritionModel.glassMl).rounded(.up))
            text = Text("rewards.line.water \(max(glasses, 1))")
        } else if !goals.workoutDone {
            pose = .lift
            text = Text("rewards.line.workout")
        } else {
            pose = .cool
            text = Text("rewards.line.perfect")
        }
    }
}

// MARK: - Daily goals

/// Three rings for today's goals; each fills in its colour and pops with a check when done.
struct DailyGoalsRow: View {
    let goals: DailyGoals

    var body: some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
            ForEach(ProgressionChange.Goal.allCases, id: \.self) { goal in
                GoalRing(kind: DailyGoalKind(goal), goals: goals)
            }
        }
    }
}

private struct GoalRing: View {
    let kind: DailyGoalKind
    let goals: DailyGoals
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let done = kind.isDone(goals)
        // Three names do not fit side by side at the largest text: there each goal is a row, with its name beside the ring.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: Spacing.md)) : AnyLayout(VStackLayout(spacing: Spacing.xs))
        layout {
            ZStack {
                Circle().stroke(kind.tint.opacity(0.18), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: kind.fraction(goals))
                    .stroke(kind.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .dsAnimation(DSMotion.draw, value: kind.fraction(goals))
                Image(systemName: done ? "checkmark" : kind.systemImage)
                    .font(DSFont.icon(done ? .regular : .small, weight: .bold))
                    .foregroundStyle(done ? DSColor.background : kind.tint)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 34, height: 34)
                    .background(done ? kind.tint : .clear, in: Circle())
                    .dsAnimation(DSMotion.celebrate, value: done)
            }
            .frame(width: 50, height: 50)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .symbolEffect(.bounce, value: done)
            Text(kind.title).font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(kind.title))
        .accessibilityValue(Text(done ? "rewards.goal.done" : "rewards.goal.open"))
    }
}

// MARK: - Sheet

/// Everything about progress in one place: the coach's line, the rank and its meter, the streak week, today's goals
/// and where XP comes from.
struct RewardsSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var hop = 0

    var body: some View {
        let snapshot = container.rewards.snapshot
        let line = CoachLine(snapshot, hour: Calendar.current.component(.hour, from: Date()))
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    AdaptiveRow(alignment: .bottom, spacing: Spacing.sm) {
                        MascotView(pose: line.pose, size: 116, hopTrigger: hop, popsIn: true)
                        MascotBubble(text: line.text)
                            .padding(.bottom, 54)
                        Spacer(minLength: 0)
                    }
                    rankCard(snapshot)
                    streakCard(snapshot)
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text("rewards.goals.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        DailyGoalsRow(goals: snapshot.goals)
                            .padding(.vertical, Spacing.md)
                            .frame(maxWidth: .infinity)
                            .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                        Text("rewards.goals.perfect \(XPRules.perfectDay)").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                    }
                    earnList(snapshot)
                }
                .padding(Spacing.md)
            }
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("rewards.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("rewards.done") { dismiss() } }
            .sharedBackgroundVisibility(.hidden) }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task { await container.rewards.refreshQuietly() }
        .screenIdentifier("rewards-sheet")
    }

    private func rankCard(_ snapshot: ProgressionSnapshot) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text("rewards.rank \(snapshot.rank.rank)").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                CountUpText(to: snapshot.ledger.total, duration: 0.8) { "\($0) XP" }
                    .font(DSFont.numericMedium).foregroundStyle(DSColor.accent)
            }
            GlintMeter(fraction: snapshot.rank.fraction, tint: DSColor.accent, height: 12)
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                Text(verbatim: "\(snapshot.rank.earned) / \(snapshot.rank.needed) XP").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("rewards.rank.next \(snapshot.rank.remaining)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            if snapshot.ledger.today > 0 {
                Label { Text("rewards.today \(snapshot.ledger.today)") } icon: { Image(systemName: "bolt.fill") }
                    .font(DSFont.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.accent)
            }
        }
        .padding(Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func streakCard(_ snapshot: ProgressionSnapshot) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                FlickerFlame(size: 24, lit: snapshot.streak > 0)
                Text(verbatim: "\(snapshot.streak)").font(DSFont.numericLarge)
                    .foregroundStyle(snapshot.streak > 0 ? DSColor.highlight : DSColor.textTertiary)
                Text("rewards.streak.unit").font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                Spacer(minLength: Spacing.sm)
                Text("rewards.streak.longest \(snapshot.longestStreak)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.5)
            }
            WeekDots(week: snapshot.week.map(\.active), spread: true)
        }
        .padding(Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func earnList(_ snapshot: ProgressionSnapshot) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("rewards.earn.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            VStack(spacing: 0) {
                earnRow("dumbbell.fill", DSColor.accent, "rewards.earn.workout", XPRules.workout, total: snapshot.ledger.bySource[.workout])
                earnRow("fork.knife", DSColor.nutritionGreen, "rewards.earn.meal", XPRules.meal, total: snapshot.ledger.bySource[.meal])
                earnRow("drop", DSColor.nutritionWater, "rewards.earn.glass", XPRules.waterGlass, total: nil)
                earnRow("drop.fill", DSColor.nutritionWater, "rewards.earn.water", XPRules.waterGoal, total: snapshot.ledger.bySource[.water])
                earnRow("scalemass.fill", DSColor.textSecondary, "rewards.earn.weighIn", XPRules.weighIn, total: snapshot.ledger.bySource[.weighIn])
                earnRow("star.fill", DSColor.highlight, "rewards.earn.perfect", XPRules.perfectDay, total: snapshot.ledger.bySource[.perfectDay])
                earnRow(
                    "flame.fill", DSColor.highlight, "rewards.earn.streak", XPRules.streakBonuses[0].xp,
                    total: snapshot.ledger.bySource[.streak], last: true
                )
            }
            .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            Text("rewards.earn.footnote").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
        }
    }

    private func earnRow(_ symbol: String, _ tint: Color, _ title: LocalizedStringKey, _ xp: Int, total: Int?, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.md) {
                Image(systemName: symbol).font(DSFont.icon(.small)).foregroundStyle(tint).frame(width: 24)
                Text(title).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                Spacer(minLength: Spacing.sm)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(verbatim: "+\(xp) XP").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                    if let total, total > 0 {
                        Text("rewards.earn.total \(total)").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                    }
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .frame(minHeight: HitTarget.minimum)
            if !last { Divider().padding(.leading, Spacing.md + 24 + Spacing.md) }
        }
        .accessibilityElement(children: .combine)
    }
}
