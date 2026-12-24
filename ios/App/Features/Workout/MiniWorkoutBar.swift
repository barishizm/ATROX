import DesignSystem
import SwiftUI

/// Collapsed session bar shown above the tab bar while a workout runs and its screen is minimized.
struct MiniWorkoutBar: View {
    let model: ActiveWorkoutModel
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: Spacing.md) {
                Image(systemName: "figure.strengthtraining.traditional").foregroundStyle(DSColor.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Group {
                        if let name = model.currentExerciseName { Text(verbatim: name) } else { Text("workout.mini.title") }
                    }
                    .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
                    Text("workout.mini.sets \(model.completedSetCount) \(model.totalSetCount)")
                        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
                Spacer(minLength: 0)
                TimelineView(.periodic(from: .now, by: 1)) { context in clock(at: context.date) }
                Image(systemName: "chevron.up").foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
            }
            // One line above the tabs; larger text would cut the name and the clock.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.horizontal, Spacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The exercise, the sets and the rest are read; what a tap does is the hint.
        .accessibilityHint("workout.mini.open")
        .accessibilityIdentifier("workout-mini-bar")
    }

    /// While resting the countdown is what matters; otherwise how long the workout has been going.
    @ViewBuilder
    private func clock(at date: Date) -> some View {
        if model.rest.isRunning {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "timer").accessibilityHidden(true)
                Text(verbatim: ActiveWorkoutFormat.clock(model.rest.remaining(at: date).rounded(.up)))
            }
            .font(DSFont.numericMedium).foregroundStyle(DSColor.accent)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("workout.rest.title"))
            .accessibilityValue(Text(verbatim: ActiveWorkoutFormat.clock(model.rest.remaining(at: date).rounded(.up))))
        } else {
            Text(verbatim: ActiveWorkoutFormat.clock(model.session.elapsed(at: date)))
                .font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
        }
    }
}

/// The same under the tabs at the side of a wide window.
struct MiniWorkoutTile: View {
    let model: ActiveWorkoutModel
    let open: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = model.rest.isRunning ? model.rest.remaining(at: context.date).rounded(.up) : model.session.elapsed(at: context.date)
            tile(ActiveWorkoutFormat.clock(seconds))
        }
    }

    private func tile(_ clock: String) -> some View {
        Button(action: open) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: model.rest.isRunning ? "timer" : "figure.strengthtraining.traditional")
                    .font(DSFont.icon(.large, weight: .regular)).accessibilityHidden(true)
                Text(verbatim: clock).font(DSFont.numericSmall).lineLimit(1).minimumScaleFactor(0.6)
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .foregroundStyle(DSColor.onAccent)
            .frame(width: 76, height: 72)
            .background(DSColor.accentFill, in: RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(model.rest.isRunning ? "workout.rest.title" : "workout.mini.title")
        .accessibilityValue(Text(verbatim: clock))
        .accessibilityHint("workout.mini.open")
        .accessibilityIdentifier("workout-mini-bar")
    }
}

enum ActiveWorkoutFormat {
    /// "42:07" under an hour, "1:02:07" above.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600, minutes = total % 3600 / 60, secs = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, secs) : String(format: "%d:%02d", minutes, secs)
    }
}
