import DataKit
import DesignSystem
import SwiftUI

/// Rest countdown above the keypad: the clock large enough to read from the bench, a line that runs out with the time,
/// −15 / +15 and skip.
struct RestTimerView: View {
    let timer: RestTimerController

    var body: some View {
        if timer.isRunning {
            VStack(spacing: 0) {
                TimelineView(.animation(minimumInterval: 0.1)) { context in
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            DSColor.surfaceOverlay
                            DSColor.accent.frame(width: proxy.size.width * timer.fraction(at: context.date))
                        }
                    }
                    .frame(height: 3)
                }
                .accessibilityHidden(true)
                HStack(spacing: Spacing.sm) {
                    TimelineView(.periodic(from: .now, by: 0.25)) { context in clock(at: context.date) }
                    Spacer(minLength: 0)
                    stepButton(-RestTimerController.adjustStep, label: "−15", id: "rest-minus")
                    stepButton(RestTimerController.adjustStep, label: "+15", id: "rest-plus")
                    Button { Task { await timer.skip() } } label: {
                        Text("workout.rest.skip").font(DSFont.headline).foregroundStyle(DSColor.accent)
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, Spacing.md)
                            .frame(minHeight: HitTarget.button)
                            .background(DSColor.surfaceOverlay, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityIdentifier("rest-skip")
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm)
            }
            .background(DSColor.surface)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("rest-timer")
        }
    }

    private func clock(at date: Date) -> some View {
        let text = ActiveWorkoutFormat.clock(timer.remaining(at: date).rounded(.up))
        return Text(verbatim: text)
            .dsHero(size: 44).foregroundStyle(DSColor.textPrimary)
            .lineLimit(1).minimumScaleFactor(0.6)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .task(id: timer.run?.endsAt) { await tickUntilDue() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("workout.rest.title")
            .accessibilityValue(text)
            .accessibilityIdentifier("rest-ring")
    }

    private func stepButton(_ seconds: TimeInterval, label: String, id: String) -> some View {
        Button { Task { await timer.adjust(by: seconds) } } label: {
            Text(verbatim: label).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                .frame(minWidth: HitTarget.button, minHeight: HitTarget.button)
                .background(DSColor.surfaceOverlay, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier(id)
    }

    /// Backup for the controller's own waiter: makes sure the ring settles when the time is up.
    private func tickUntilDue() async {
        while timer.isRunning, timer.remaining() > 0 {
            try? await Task.sleep(for: .milliseconds(250))
        }
        await timer.finishIfDue()
    }
}

/// Explanation shown once, before the system asks for notification permission.
struct RestNotificationPrimerView: View {
    let timer: RestTimerController
    @State private var height: CGFloat = 420

    var body: some View {
        // Scrolls at the largest text sizes, where it is taller than the screen.
        ScrollView { content }
            .scrollBounceBehavior(.basedOnSize)
            .flatSheet([.height(height)])
    }

    private var content: some View {
        VStack(spacing: Spacing.lg) {
            Image(systemName: "bell.badge.fill").font(.system(size: 56)).foregroundStyle(DSColor.accent)
                .accessibilityHidden(true)
            Text("workout.rest.primer.title").font(DSFont.title).multilineTextAlignment(.center)
            Text("workout.rest.primer.body").font(DSFont.body).foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button { Task { await timer.acceptPrimer() } } label: {
                Text("workout.rest.primer.allow").font(DSFont.headline).foregroundStyle(DSColor.onAccent)
                    .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                    .background(DSColor.accentFill, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("rest-primer-allow")
            Button("workout.rest.primer.later") { timer.declinePrimer() }
                .accessibilityIdentifier("rest-primer-later")
        }
        .padding(Spacing.lg)
        // As tall as its text: half of a small screen cut it off.
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
    }
}
