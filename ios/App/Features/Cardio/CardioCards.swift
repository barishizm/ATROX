import DataKit
import DesignSystem
import SwiftUI

/// Cardio on the Today page, one row: the minutes of this week against their goal, its seven days, and the button that adds more;
/// or the session going on.
struct CardioSection: View {
    /// False on a rest day, where "Do cardio" already stands under the week.
    var showsAdd = true
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var request: CardioRequest?
    @State private var editsGoal = false

    var body: some View {
        let center = container.cardio
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            WorkoutSectionTitle("cardio.title") {
                if !center.sessions.isEmpty {
                    NavigationLink(value: WorkoutRoute.cardio) { SectionLinkLabel() }
                        .buttonStyle(PressScaleStyle(anchor: .trailing))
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
        let days = center.minutesThisWeek, minutes = days.reduce(0, +), goal = center.weeklyGoal
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.md) {
                Button { editsGoal = true } label: { figure(minutes: minutes, goal: goal, last: center.sessions.first) }
                    .buttonStyle(PressScaleStyle(anchor: .leading))
                    .accessibilityHint(Text("cardio.goal.title"))
                    .accessibilityIdentifier("cardio-goal-edit")
                // Seven empty days are no picture.
                if minutes > 0 {
                    MiniBars(days.map(Double.init), current: nil, tint: minutes >= goal ? DSColor.success : DSColor.highlightFill)
                        .frame(maxWidth: 132, maxHeight: 40).frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    Spacer(minLength: 0)
                }
                if showsAdd {
                    Button { request = CardioRequest() } label: { Image(systemName: "plus") }
                        .buttonStyle(.dsGlass(.clear, size: .icon))
                        .accessibilityLabel("cardio.add")
                        .accessibilityIdentifier("cardio-add")
                }
            }
            if center.thisWeek.contains(where: { CardioMath.isVigorous($0.input) }) {
                Text("cardio.week.double").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
        }
        .dsAnimation(DSMotion.state, value: minutes)
        .dsAnimation(DSMotion.state, value: goal)
    }

    /// "45 / 150 min", under it which week that is, or what was done last while the week is still empty.
    private func figure(minutes: Int, goal: Int, last: CardioSession?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(verbatim: "\(minutes)").font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary).contentTransition(.numericText())
                Text("cardio.goal.short \(goal)").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                Image(systemName: "pencil").font(DSFont.icon(.small)).foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
            }
            Group {
                if minutes == 0, let last {
                    Text("cardio.last \(CardioFormat(locale: locale, usesMiles: false).title(last.input)) \(day(of: last))")
                } else {
                    Text("summary.week")
                }
            }
            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func day(of session: CardioSession) -> String {
        session.input.startedAt.formatted(.dateTime.day().month(.abbreviated).locale(locale))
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
                    Image(systemName: "xmark")
                    }
                    .buttonStyle(.dsGlass(.clear, size: .icon))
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
