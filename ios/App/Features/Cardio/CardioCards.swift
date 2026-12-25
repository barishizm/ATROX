import DataKit
import DesignSystem
import SwiftUI

/// Cardio on the Today page: the session going on, or the minutes of this week and the button that adds more.
struct CardioSection: View {
    @Environment(AppContainer.self) private var container
    @State private var request: CardioRequest?
    @State private var editsGoal = false

    var body: some View {
        let center = container.cardio
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            WorkoutSectionTitle("cardio.title") {
                if !center.sessions.isEmpty {
                    NavigationLink(value: WorkoutRoute.cardio) {
                        Text("cardio.all").font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.accent)
                            .frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("cardio-all")
                }
            }
            Card {
                if let running = center.running {
                    RunningCardioView(running: running) { request = CardioRequest(purpose: .finish(running)) }
                } else {
                    week(center)
                }
            }
        }
        .cardioSheet($request)
        .sheet(isPresented: $editsGoal) { CardioGoalSheet(center: center) }
        .task(id: container.dataRevision) { await container.loadCardio() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cardio-section")
    }

    private func week(_ center: CardioCenter) -> some View {
        let inputs = center.thisWeek.map(\.input)
        let minutes = CardioMath.goalMinutes(inputs), goal = center.weeklyGoal
        return VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(spacing: Spacing.sm) {
                    AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                        Text(verbatim: "\(minutes)").font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                            .contentTransition(.numericText())
                        Text("cardio.week.goal \(goal)").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button { editsGoal = true } label: {
                        Image(systemName: "pencil").font(DSFont.icon(.regular)).foregroundStyle(DSColor.accent)
                            .frame(width: HitTarget.minimum, height: HitTarget.minimum).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("cardio.goal.title")
                    .accessibilityIdentifier("cardio-goal-edit")
                }
                CardioBar(share: Double(minutes) / Double(goal))
                if inputs.contains(where: CardioMath.isVigorous) {
                    Text("cardio.week.double").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
            }
            WorkoutQuietButton(title: "cardio.add", systemImage: "plus") { request = CardioRequest() }
                .accessibilityIdentifier("cardio-add")
        }
        .dsAnimation(DSMotion.state, value: minutes)
        .dsAnimation(DSMotion.state, value: goal)
    }
}

/// The week against its goal.
private struct CardioBar: View {
    let share: Double

    var body: some View {
        Capsule().fill(DSColor.surfaceOverlay)
            .overlay {
                GeometryReader { proxy in
                    Capsule().fill(share >= 1 ? DSColor.success : DSColor.highlightFill)
                        .frame(width: proxy.size.width * min(max(share, 0), 1))
                }
            }
            .clipShape(Capsule())
            .frame(height: Spacing.sm)
            .accessibilityHidden(true)
    }
}

/// Kind and running clock, with Finish and a way to drop it.
private struct RunningCardioView: View {
    let running: RunningCardio
    let finish: () -> Void
    @Environment(AppContainer.self) private var container
    @State private var confirmsDiscard = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.sm + 4) {
                CardioIcon(kind: running.kind)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(running.kind.title).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    Text(running.startedAt, style: .timer).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                Button { confirmsDiscard = true } label: {
                    Image(systemName: "xmark").font(DSFont.icon(.regular)).foregroundStyle(DSColor.textSecondary)
                        .frame(width: HitTarget.minimum, height: HitTarget.minimum).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("cardio.discard")
                .accessibilityIdentifier("cardio-discard")
            }
            WorkoutQuietButton(title: "cardio.finish", systemImage: "checkmark", action: finish)
                .accessibilityIdentifier("cardio-finish")
        }
        .confirmationDialog("cardio.discard.title", isPresented: $confirmsDiscard, titleVisibility: .visible) {
            Button("cardio.discard", role: .destructive) { container.cardio.discardRunning() }
        }
    }
}

/// On the summary of a workout: an offer, and what came of it. Order matters on a shared day (docs/DECISIONS.md, D48).
struct CardioAfterWorkout: View {
    let workoutId: UUID
    /// Cardio was started: the summary has done its work.
    let onStart: () -> Void
    @Environment(AppContainer.self) private var container
    @State private var request: CardioRequest?

    var body: some View {
        let center = container.cardio
        let added = center.sessions.filter { $0.input.workoutId == workoutId }
        Group {
            // Nothing to offer to someone who is already at it.
            if center.isLoaded, center.running == nil {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    WorkoutSectionTitle(added.isEmpty ? "cardio.after.title" : "cardio.title")
                    Card {
                        VStack(alignment: .leading, spacing: Spacing.md) {
                            if added.isEmpty {
                                Text("cardio.after.message").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                WorkoutQuietButton(title: "cardio.add", systemImage: "plus") { request = CardioRequest(workoutId: workoutId) }
                                    .accessibilityIdentifier("summary-cardio-add")
                            } else {
                                ForEach(added) { session in
                                    Button { request = CardioRequest(purpose: .edit(session)) } label: { CardioRow(session: session) }
                                        .buttonStyle(PressScaleStyle())
                                }
                            }
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("summary-cardio")
            }
        }
        .cardioSheet($request, onStart: onStart)
    }
}
