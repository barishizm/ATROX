import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Lock Screen and Dynamic Island layouts of the workout Live Activity (P038).
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, state: context.state, isStale: context.isStale)
                .padding(16)
                .activityBackgroundTint(LiveStyle.background)
                .activitySystemActionForegroundColor(LiveStyle.accent)
        } dynamicIsland: { context in
            let rest = RestWindow(state: context.state, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ExerciseLabel(state: context.state).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TrailingClock(attributes: context.attributes, state: context.state, rest: rest)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let rest {
                        VStack(spacing: 10) {
                            RestBar(rest: rest)
                            RestRow(setId: context.state.setId)
                        }
                    } else if let setId = context.state.setId {
                        CompleteButton(setId: setId)
                    } else if context.state.isFinished {
                        Text(verbatim: summary(context.state)).font(DSFont.footnote).foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Image(systemName: rest == nil ? "dumbbell.fill" : "timer").foregroundStyle(LiveStyle.accent)
            } compactTrailing: {
                CompactClock(attributes: context.attributes, state: context.state, rest: rest)
            } minimal: {
                Image(systemName: rest == nil ? "dumbbell.fill" : "timer").foregroundStyle(LiveStyle.accent)
            }
            .keylineTint(LiveStyle.accent)
        }
    }
}

// MARK: Style

enum LiveStyle {
    /// Same values as `DSColor` on the dark palette; the extension does not link DesignSystem.
    /// `accent` is the foreground-safe blue (#8CADFA), `accentFill` the exact brand blue (#3A6BE0), `background` the ink (#16181D).
    static let accent = Color(red: 0x8C / 255, green: 0xAD / 255, blue: 0xFA / 255)
    static let accentFill = Color(red: 0x3A / 255, green: 0x6B / 255, blue: 0xE0 / 255)
    static let background = Color(red: 0x16 / 255, green: 0x18 / 255, blue: 0x1D / 255)
    /// `Palette.dark.levels`, Beginner to Elite.
    private static let levels: [(Double, Double, Double)] = [
        (0x9A, 0xA3, 0xB2), (0x5B, 0xB8, 0xF0), (0x4F, 0xCD, 0xB4), (0xE9, 0xB9, 0x49), (0xF0, 0x90, 0x4A), (0xB7, 0x9A, 0xF5),
    ]

    static func level(_ index: Int?) -> Color {
        guard let index, levels.indices.contains(index) else { return accent }
        let (red, green, blue) = levels[index]
        return Color(red: red / 255, green: green / 255, blue: blue / 255)
    }
}

// MARK: Content

/// The rest countdown if one is running and has not run out.
struct RestWindow {
    let start: Date
    let end: Date

    init?(state: WorkoutActivityAttributes.ContentState, isStale: Bool, now: Date = .now) {
        guard !isStale, !state.isFinished, let start = state.restStart, let end = state.restEnd, end > now, end > start
        else { return nil }
        self.start = start
        self.end = end
    }

    var range: ClosedRange<Date> { start...end }
}

private func summary(_ state: WorkoutActivityAttributes.ContentState) -> String {
    String(localized: "liveactivity.summary \(state.completedSets)")
}

private func duration(from start: Date, to end: Date) -> String {
    Duration.seconds(max(0, end.timeIntervalSince(start))).formatted(.time(pattern: .hourMinuteSecond))
}

private struct ExerciseLabel: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        if state.isFinished {
            Text("liveactivity.finished").font(DSFont.headline).foregroundStyle(LiveStyle.accent)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: state.exerciseName).font(DSFont.headline).lineLimit(1).minimumScaleFactor(0.8)
                HStack(spacing: 6) {
                    Text(verbatim: "\(state.setNumber)/\(state.setCount)").foregroundStyle(.secondary)
                    if let target = state.target { Text(verbatim: target).fontWeight(.semibold) }
                }
                .font(DSFont.subheadline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}

/// Elapsed workout time, or the final duration once it is over.
private struct ElapsedClock: View {
    let attributes: WorkoutActivityAttributes
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        if let endedAt = state.endedAt {
            Text(verbatim: duration(from: attributes.startedAt, to: endedAt)).monospacedDigit()
        } else {
            Text(attributes.startedAt, style: .timer).monospacedDigit().multilineTextAlignment(.trailing)
        }
    }
}

private struct TrailingClock: View {
    let attributes: WorkoutActivityAttributes
    let state: WorkoutActivityAttributes.ContentState
    let rest: RestWindow?

    var body: some View {
        if let rest {
            Text(timerInterval: rest.range, countsDown: true, showsHours: false)
                .font(DSFont.numericMedium).foregroundStyle(LiveStyle.accent)
                .multilineTextAlignment(.trailing)
        } else {
            ElapsedClock(attributes: attributes, state: state).font(DSFont.numericMedium)
        }
    }
}

private struct CompactClock: View {
    let attributes: WorkoutActivityAttributes
    let state: WorkoutActivityAttributes.ContentState
    let rest: RestWindow?

    var body: some View {
        if let rest {
            Text(timerInterval: rest.range, countsDown: true, showsHours: false)
                .monospacedDigit().foregroundStyle(LiveStyle.accent).frame(maxWidth: 48)
        } else if let endedAt = state.endedAt {
            Text(verbatim: duration(from: attributes.startedAt, to: endedAt)).monospacedDigit().frame(maxWidth: 56)
        } else {
            Text(attributes.startedAt, style: .timer).monospacedDigit().frame(maxWidth: 56)
        }
    }
}

/// Logs the set as shown without unlocking the phone.
private struct CompleteButton: View {
    let setId: UUID

    var body: some View {
        Button(intent: CompleteSetIntent(setId: setId)) {
            Label("liveactivity.complete", systemImage: "checkmark").frame(maxWidth: .infinity)
        }
        .tint(LiveStyle.accentFill)
        .buttonStyle(.borderedProminent)
    }
}

private struct RestRow: View {
    /// The set to do next, for someone who starts before the rest is over.
    let setId: UUID?

    var body: some View {
        HStack(spacing: 12) {
            Button(intent: SkipRestIntent()) { Text("liveactivity.skip").frame(maxWidth: .infinity) }
                .tint(LiveStyle.accent)
            Button(intent: ExtendRestIntent()) { Text("liveactivity.extend").frame(maxWidth: .infinity) }
                .tint(LiveStyle.accent)
            if let setId {
                Button(intent: CompleteSetIntent(setId: setId)) { Image(systemName: "checkmark").frame(maxWidth: .infinity) }
                    .tint(LiveStyle.accent)
                    .accessibilityLabel("liveactivity.complete")
            }
        }
        .buttonStyle(.bordered)
    }
}

/// The rest running out, drawn by the system.
private struct RestBar: View {
    let rest: RestWindow

    var body: some View {
        ProgressView(timerInterval: rest.range, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
            .progressViewStyle(.linear).tint(LiveStyle.accent)
            .accessibilityHidden(true)
    }
}

/// The whole workout, one bar per set, as at the top of the live workout.
private struct SetSegments: View {
    let done: Int
    let total: Int

    var body: some View {
        if total > 0 {
            // More sets than bars fit: each bar stands for its share of them.
            let bars = min(total, 40), lit = done >= total ? bars : done * bars / total
            HStack(spacing: total > 20 ? 2 : 3) {
                ForEach(0..<bars, id: \.self) { index in
                    Capsule().fill(index < lit ? LiveStyle.accent : .white.opacity(0.18)).frame(height: 4)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

private struct LockScreenView: View {
    let attributes: WorkoutActivityAttributes
    let state: WorkoutActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        let rest = RestWindow(state: state, isStale: isStale)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: attributes.workoutName).font(DSFont.footnote).foregroundStyle(.secondary).lineLimit(1)
                    ExerciseLabel(state: state)
                }
                // A running clock asks for all the width it can get; the name needs it more.
                .layoutPriority(1)
                Spacer(minLength: 8)
                if let rest {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("liveactivity.rest").font(DSFont.footnote).foregroundStyle(.secondary)
                        Text(timerInterval: rest.range, countsDown: true, showsHours: false)
                            .font(DSFont.numericLarge).foregroundStyle(LiveStyle.accent)
                            .multilineTextAlignment(.trailing)
                    }
                } else {
                    VStack(alignment: .trailing, spacing: 0) {
                        if state.isFinished {
                            Text(verbatim: summary(state)).font(DSFont.footnote).foregroundStyle(.secondary)
                        }
                        ElapsedClock(attributes: attributes, state: state).font(DSFont.numericMedium)
                    }
                }
            }
            if let rest { RestBar(rest: rest) } else { SetSegments(done: state.completedSets, total: state.totalSets) }
            if rest != nil {
                RestRow(setId: state.setId)
            } else if let setId = state.setId {
                CompleteButton(setId: setId)
            }
        }
        .foregroundStyle(.white)
    }
}
