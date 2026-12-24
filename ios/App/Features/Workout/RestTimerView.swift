import DataKit
import DesignSystem
import SwiftUI

/// The bar of a running rest: the clock large enough to read from the bench, what to lift when it is over, and a line that
/// runs out with the time.
struct RestTimerView: View {
    let timer: RestTimerController
    /// "Next: 62.5 kg × 6 · Bent Over Barbell Row"
    let next: String?
    /// Opens the rest large (`RestStageView`).
    let open: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TimelineView(.animation(minimumInterval: 0.1)) { context in
                DSColor.surfaceOverlay
                    .overlay { Capsule().fill(DSColor.accent).scaleEffect(x: timer.fraction(at: context.date), anchor: .leading) }
                    .frame(height: 5)
                    .clipShape(Capsule())
            }
            .padding(.horizontal, Spacing.md + 4)
            .padding(.top, Spacing.md)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    RestClock(timer: timer, hero: .stage, counts: true)
                        .contentShape(Rectangle()).onTapGesture(perform: open)
                    Spacer(minLength: Spacing.sm)
                    stepButton(-RestTimerController.adjustStep, label: "−15", id: "rest-minus").padding(.trailing, Spacing.sm)
                    stepButton(RestTimerController.adjustStep, label: "+15", id: "rest-plus")
                    Button { Task { await timer.skip() } } label: {
                        Text("workout.rest.skip").font(DSFont.headline).foregroundStyle(DSColor.accent)
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, Spacing.md)
                            .frame(minHeight: HitTarget.minimum)
                            .background(DSColor.surfaceOverlay, in: DSButtonShape())
                            .frame(minHeight: HitTarget.button)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleStyle())
                    .padding(.leading, Spacing.sm)
                    .accessibilityIdentifier("rest-skip")
                }
                if let next {
                    Button(action: open) {
                        HStack(spacing: Spacing.sm) {
                            Text(verbatim: next).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                                .lineLimit(2).multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.up").font(DSFont.footnote.weight(.bold)).foregroundStyle(DSColor.textSecondary)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: HitTarget.minimum)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("workout.rest.open")
                    .accessibilityIdentifier("rest-next")
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.horizontal, Spacing.md + 4)
            .padding(.top, Spacing.xs)
            .padding(.bottom, next == nil ? Spacing.sm : 0)
        }
        .dockPanel()
        .gesture(DragGesture(minimumDistance: 24).onEnded { if $0.translation.height < -24 { open() } })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rest-timer")
    }

    private func stepButton(_ seconds: TimeInterval, label: String, id: String) -> some View {
        Button { Task { await timer.adjust(by: seconds) } } label: {
            Text(verbatim: label).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                .frame(minWidth: HitTarget.button, minHeight: HitTarget.minimum)
                .background(DSColor.surfaceOverlay, in: DSButtonShape())
                .frame(minHeight: HitTarget.button)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier(id)
    }
}

/// The seconds that are left, in the rest bar and in the keypad's header.
struct RestClock: View {
    let timer: RestTimerController
    /// Nil in the keypad's header, where it is one value among others.
    let hero: DSHero?
    /// Taps out the last three seconds; for one clock at a time.
    var counts = false
    /// The time at which the bar leaves: the last picture stays instead of jumping to zero.
    @State private var last = ""

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let text = timer.isRunning ? ActiveWorkoutFormat.clock(timer.remaining(at: context.date).rounded(.up)) : last
            Text(verbatim: text)
                .dsHero(hero).foregroundStyle(isEnding(at: context.date) ? DSColor.accent : DSColor.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
                .onChange(of: text, initial: true) {
                    last = text
                    if counts, isEnding(at: .now) { Haptics.play(.light) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("workout.rest.title")
                .accessibilityValue(text)
                .accessibilityIdentifier("rest-ring")
        }
        .task(id: timer.run?.endsAt) { await tickUntilDue() }
    }

    private func isEnding(at date: Date) -> Bool { timer.isRunning && timer.remaining(at: date).rounded(.up) <= 3 }

    /// Backup for the controller's own waiter: makes sure the clock settles when the time is up.
    private func tickUntilDue() async {
        while timer.isRunning, timer.remaining() > 0 {
            try? await Task.sleep(for: .milliseconds(250))
            if Task.isCancelled { return }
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
            Image(systemName: "bell.badge.fill").font(DSFont.icon(.huge)).foregroundStyle(DSColor.accent)
                .accessibilityHidden(true)
            Text("workout.rest.primer.title").font(DSFont.title).multilineTextAlignment(.center)
            Text("workout.rest.primer.body").font(DSFont.body).foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Spacing.sm) {
                WorkoutActionButton("workout.rest.primer.allow") { Task { await timer.acceptPrimer() } }
                    .accessibilityIdentifier("rest-primer-allow")
                WorkoutQuietButton(title: "workout.rest.primer.later") { timer.declinePrimer() }
                    .accessibilityIdentifier("rest-primer-later")
            }
        }
        .padding(Spacing.lg)
        // As tall as its text: half of a small screen cut it off.
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
    }
}
