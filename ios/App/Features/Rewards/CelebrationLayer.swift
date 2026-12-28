import DataKit
import DesignSystem
import SwiftUI
import UIKit

/// Everything the reward center wants to show, drawn above the whole app (sheets and full-screen covers included).
struct CelebrationLayer: View {
    @Environment(AppContainer.self) private var container

    private var rewards: RewardCenter { container.rewards }

    var body: some View {
        ZStack {
            switch rewards.current {
            case .xp(let gained, let source, let goals, let perfect):
                VStack {
                    XPToast(gained: gained, source: source, goals: goals, perfectDay: perfect)
                        .padding(.top, Spacing.xs)
                        .dsTransition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                }
            case .streak(let days, let week):
                VStack {
                    Spacer()
                    StreakCard(days: days, week: week)
                        .padding(.horizontal, Spacing.md)
                        .padding(.bottom, 96)
                        .dsTransition(.move(edge: .bottom).combined(with: .opacity))
                }
            case .rankUp(let rank):
                RankUpMoment(rank: rank, next: rewards.snapshot.rank) { rewards.dismissCurrent() }
                    .transition(.opacity)
            case nil:
                Color.clear
            }
        }
        .dsAnimation(DSMotion.move, value: rewards.current)
        .preferredColorScheme(container.appearance.preference.colorScheme)
        .tint(DSColor.accent)
    }
}

// MARK: - XP toast

/// "+10 XP · Meal logged": the everyday acknowledgement. The mascot pops up beside the number, a few sparks fly off
/// it, and any daily goal this completed rides along underneath.
private struct XPToast: View {
    @Environment(\.locale) private var locale
    let gained: Int
    let source: XPSource?
    let goals: [ProgressionChange.Goal]
    let perfectDay: Bool

    @State private var sparkle = 0

    private var pose: MascotPose {
        if perfectDay { return .trophy }
        switch source {
        case .meal: return .eat
        case .workout: return .lift
        case .water: return .water
        case .weighIn: return .flex
        default: return goals.contains(.water) ? .water : .happy
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.sm) {
                MascotView(pose: pose, size: 46, breathes: false, reactsToTap: false, hopTrigger: sparkle, popsIn: true)
                VStack(alignment: .leading, spacing: 0) {
                    if gained > 0 {
                        CountUpText(to: gained, duration: 0.5, delay: 0.15) { "+\($0.formatted(.number.locale(locale))) XP" }
                            .font(DSFont.numericMedium)
                            .foregroundStyle(DSColor.xp)
                            .overlay(alignment: .topTrailing) { Sparks(trigger: sparkle).offset(x: 14, y: -6) }
                    }
                    Text(sourceTitle).font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                }
                Spacer(minLength: 0)
            }
            if !goals.isEmpty || perfectDay {
                HStack(spacing: Spacing.xs) {
                    ForEach(goals, id: \.self) { goal in GoalChip(goal: goal) }
                    if perfectDay {
                        Label("rewards.perfectDay", systemImage: "star.fill")
                            .font(DSFont.footnote.weight(.bold))
                            .foregroundStyle(DSColor.onHighlight)
                            .padding(.horizontal, Spacing.sm)
                            .padding(.vertical, 4)
                            .background(DSColor.highlightFill, in: Capsule())
                    }
                }
            }
        }
        .padding(.leading, Spacing.sm)
        .padding(.trailing, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .frame(maxWidth: 340, alignment: .leading)
        // Tinted dark enough that the header underneath never reads through the text.
        .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).strokeBorder(DSColor.separator, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
        .padding(.horizontal, Spacing.md)
        .accessibilityElement(children: .combine)
        .task {
            try? await Task.sleep(for: .milliseconds(380))
            sparkle += 1
            Haptics.play(goals.isEmpty && !perfectDay ? HapticMoment.xp : .goal)
            UIAccessibility.post(notification: .announcement, argument: announcement)
        }
    }

    private var sourceTitle: LocalizedStringKey {
        switch source {
        case .workout: "rewards.source.workout"
        case .meal: "rewards.source.meal"
        case .water: "rewards.source.water"
        case .weighIn: "rewards.source.weighIn"
        default: goals.isEmpty ? "rewards.source.other" : "rewards.source.goal"
        }
    }

    private var announcement: String {
        LocalizedText.text("rewards.a11y.gained \(gained)", locale: locale)
    }
}

/// A finished daily goal: a check and its name, in the colour of what it measures.
struct GoalChip: View {
    let goal: ProgressionChange.Goal

    var body: some View {
        Label(DailyGoalKind(goal).title, systemImage: "checkmark.circle.fill")
            .font(DSFont.footnote.weight(.bold))
            .foregroundStyle(DailyGoalKind(goal).tint)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, 4)
            .background(DailyGoalKind(goal).tint.opacity(0.16), in: Capsule())
    }
}

/// Small stars that burst off something once per trigger: in a fan above it, or all the way round when there are many.
struct Sparks: View {
    let trigger: Int
    var count = 4
    var reach: CGFloat = 18
    var colors = [DSColor.xpFill, DSColor.xp]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                Image(systemName: "sparkle")
                    .font(DSFont.icon(index.isMultiple(of: 2) ? .tiny : .dot, weight: .bold))
                    .foregroundStyle(colors[index % colors.count])
                    .keyframeAnimator(initialValue: Spark(), trigger: trigger) { content, spark in
                        content
                            .scaleEffect(spark.scale)
                            .opacity(spark.opacity)
                            .offset(x: cos(angle(index)) * spark.distance, y: sin(angle(index)) * spark.distance)
                    } keyframes: { _ in
                        KeyframeTrack(\.scale) {
                            CubicKeyframe(1.2, duration: 0.18)
                            CubicKeyframe(0, duration: 0.42)
                        }
                        KeyframeTrack(\.opacity) {
                            LinearKeyframe(1, duration: 0.05)
                            LinearKeyframe(1, duration: 0.3)
                            LinearKeyframe(0, duration: 0.25)
                        }
                        KeyframeTrack(\.distance) {
                            CubicKeyframe(reach, duration: 0.6)
                        }
                    }
            }
        }
        .opacity(reduceMotion ? 0 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private nonisolated func angle(_ index: Int) -> Double {
        count > 4 ? Double(index) / Double(count) * 2 * .pi : -Double.pi / 2 + Double(index - 1) * 0.9
    }

    private struct Spark {
        var scale = 0.0
        var opacity = 0.0
        var distance = 0.0
    }
}

// MARK: - Streak

/// The day's first log grew the streak: the flame flares, the count rolls over and today's dot fills in.
private struct StreakCard: View {
    let days: Int
    let week: [StreakWeekDay.Mark]

    @Environment(\.locale) private var locale
    @State private var lit = false

    var body: some View {
        HStack(spacing: Spacing.md) {
            MascotView(pose: .streak, size: 84, breathes: false, reactsToTap: false, hopTrigger: lit ? 1 : 0, popsIn: true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    FlickerFlame(size: 22)
                    CountUpText(from: max(days - 1, 0), to: days, duration: 0.35, delay: 0.55)
                        .font(DSFont.numericLarge)
                        .foregroundStyle(DSColor.flame)
                    Text("rewards.streak.unit")
                        .font(DSFont.headline)
                        .foregroundStyle(DSColor.textPrimary)
                }
                Text(days == 1 ? "rewards.streak.started" : "rewards.streak.extended")
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                WeekDots(week: week, animateLast: true)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.md)
        .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).strokeBorder(DSColor.separator, lineWidth: 1))
        .shadow(color: .black.opacity(0.2), radius: 22, y: 10)
        .accessibilityElement(children: .combine)
        .task {
            try? await Task.sleep(for: .milliseconds(500))
            lit = true
            Haptics.play(HapticMoment.goal)
        }
    }
}

/// The streak's flame, which never quite sits still.
struct FlickerFlame: View {
    var size: CGFloat = 18
    var look = StreakFlame.Look.lit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || look != .lit || !IdleMotion.isAllowed)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let sway = reduceMotion || look != .lit ? 0 : sin(t * 7.1) * 0.5 + sin(t * 11.3) * 0.5
            StreakFlame(size: size, look: look)
                .scaleEffect(x: 1 - sway * 0.04, y: 1 + sway * 0.06, anchor: .bottom)
                .rotationEffect(.degrees(sway * 3), anchor: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// The last seven days as dots (today last), filled where something was logged, iced where a freeze kept the streak.
struct WeekDots: View {
    let week: [StreakWeekDay.Mark]
    var animateLast = false
    /// Spreads the days over the full width instead of packing them together.
    var spread = false
    @Environment(\.locale) private var locale
    @State private var lastFilled = false

    private var letters: [String] {
        var calendar = Calendar.current
        calendar.locale = locale
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let today = calendar.component(.weekday, from: Date())
        return (0..<week.count).map { index in
            let offset = week.count - 1 - index
            let weekday = ((today - 1 - offset) % 7 + 7) % 7
            return symbols[weekday]
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(week.enumerated()), id: \.offset) { index, mark in
                let isLast = index == week.count - 1
                let filled = isLast && animateLast ? lastFilled : mark == .active
                VStack(spacing: 3) {
                    ZStack {
                        Circle().fill(filled ? DSColor.flameFill : DSColor.textPrimary.opacity(0.1))
                        if filled {
                            Image(systemName: "checkmark").font(DSFont.icon(.tiny, weight: .bold)).foregroundStyle(DSColor.onHighlight)
                                .transition(.scale.combined(with: .opacity))
                        } else if mark == .frozen {
                            Circle().fill(DSColor.iceFill)
                            Image(systemName: "snowflake").font(DSFont.icon(.tiny, weight: .bold)).foregroundStyle(DSColor.onHighlight)
                        }
                    }
                    .frame(width: 20, height: 20)
                    .scaleEffect(isLast && animateLast && lastFilled ? 1 : (isLast && animateLast ? 0.8 : 1))
                    Text(verbatim: letters[index]).font(DSFont.axis.weight(isLast ? .bold : .medium)).foregroundStyle(
                        isLast ? DSColor.textPrimary : DSColor.textTertiary
                    )
                    .lineLimit(1)
                    .fixedSize()
                }
                .frame(maxWidth: spread ? .infinity : nil)
            }
        }
        .accessibilityHidden(true)
        .task {
            guard animateLast else { return }
            try? await Task.sleep(for: .milliseconds(700))
            withMotion(DSMotion.celebrate) { lastFilled = week.last.map { $0 == .active } ?? true }
        }
    }
}

// MARK: - Rank up

/// The authored moment: the screen dims, the ring around the rank draws itself, the number rolls over, the plush
/// coach lifts the trophy and felt confetti falls. Tap anywhere (or wait) to carry on.
private struct RankUpMoment: View {
    @Environment(\.locale) private var locale
    let rank: Int
    let next: XPRank
    let done: @MainActor @Sendable () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ring: Double = 0
    @State private var burst = 0
    @State private var shown = false

    var body: some View {
        ZStack {
            // Dark enough that whatever screen is underneath never competes with the moment.
            Rectangle().fill(.black.opacity(0.9))
            .ignoresSafeArea()
            .opacity(shown ? 1 : 0)
            ConfettiBurst(trigger: burst, origin: UnitPoint(x: 0.5, y: 0.36), count: 110)
                .ignoresSafeArea()
            VStack(spacing: Spacing.xl) {
                Spacer()
                ZStack {
                    Circle().stroke(.white.opacity(0.12), lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: ring)
                        .stroke(DSColor.xpFill, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Image(systemName: "bolt.fill").font(DSFont.icon(.large)).foregroundStyle(DSColor.xpFill).accessibilityHidden(true)
                        Text("rewards.rank.label").font(DSFont.footnote).foregroundStyle(.white.opacity(0.7))
                        CountUpText(from: rank - 1, to: rank, duration: 0.3, delay: 0.75)
                            .dsHero(.stage)
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 150, height: 150)
                .scaleEffect(shown ? 1 : 0.6)
                .opacity(shown ? 1 : 0)
                // Room above for the hops, so the trophy never cuts into the ring.
                MascotView(pose: .trophy, size: 170, breathes: false, reactsToTap: false, keepsCelebrating: shown, popsIn: true)
                    .padding(.top, Spacing.lg)
                VStack(spacing: Spacing.xs) {
                    Text("rewards.rank.title").font(DSFont.numericLarge).foregroundStyle(.white)
                    Text("rewards.rank.next \(next.remaining)")
                        .font(DSFont.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                }
                .multilineTextAlignment(.center)
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 12)
                Spacer()
                PrimaryButton("rewards.continue", action: done)
                .padding(.horizontal, Spacing.xl)
                .padding(.bottom, Spacing.lg)
                .opacity(shown ? 1 : 0)
                .accessibilityIdentifier("rank-up-continue")
            }
            .environment(\.colorScheme, .dark)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: done)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .task {
            UIAccessibility.post(notification: .announcement, argument: LocalizedText.text("rewards.a11y.rank \(rank)", locale: locale))
            // One pattern for the whole page: it swells with the ring and bursts with the sparks.
            Haptics.play(HapticMoment.rankUp)
            if reduceMotion {
                shown = true
                ring = 1
                return
            }
            withMotion(DSMotion.celebrate) { shown = true }
            withMotion(DSMotion.draw.delay(0.15)) { ring = 1 }
            try? await Task.sleep(for: .milliseconds(800))
            burst += 1
        }
    }
}

// MARK: - Window

/// Hosts `CelebrationLayer` in its own window above the app, so moments show over sheets and covers too. The window
/// takes touches only while a full-screen moment is up; toasts never block the screen underneath.
struct CelebrationWindowInstaller: UIViewRepresentable {
    let container: AppContainer

    func makeUIView(context: Context) -> InstallerView { InstallerView(container: container) }
    func updateUIView(_ view: InstallerView, context: Context) {}

    final class InstallerView: UIView {
        let container: AppContainer
        private var overlay: UIWindow?

        init(container: AppContainer) {
            self.container = container
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard overlay == nil, let scene = window?.windowScene else { return }
            let window = PassthroughWindow(windowScene: scene)
            window.windowLevel = .normal + 1
            window.backgroundColor = .clear
            let host = StatusBarHost(rootView: CelebrationLayerHost(container: container))
            host.view.backgroundColor = .clear
            window.rootViewController = host
            window.isHidden = true
            overlay = window
            observe()
            observeStatusBar()
        }

        /// Follows the moment on screen from here: a hidden window never renders its SwiftUI content, so the layer
        /// itself cannot be the one to unhide it.
        private func observe() {
            // Moments belong to the tabs; the sign-in and the first setup never show one.
            let current = withObservationTracking { container.root.state == .ready ? container.rewards.current : nil } onChange: { [weak self] in
                Task { @MainActor in self?.observe() }
            }
            show(current)
        }

        /// The clock on a photograph in the light appearance: the window stands by, empty, only to draw it in white.
        private func observeStatusBar() {
            let isOnPhoto = withObservationTracking { StatusBarGuide.shared.isOnPhoto } onChange: { [weak self] in
                Task { @MainActor in self?.observeStatusBar() }
            }
            guard let overlay = overlay as? PassthroughWindow else { return }
            overlay.isDrawingStatusBar = isOnPhoto
            overlay.isHidden = !isOnPhoto && !overlay.isShowingMoment
            (overlay.rootViewController as? StatusBarHost<CelebrationLayerHost>)?.isLight = isOnPhoto
        }

        private func show(_ current: Celebration?) {
            guard let overlay = overlay as? PassthroughWindow else { return }
            overlay.blocksTouches = current?.isFullScreen ?? false
            overlay.isShowingMoment = current != nil
            if current != nil {
                overlay.isHidden = false
                return
            }
            // Hidden between moments (after the exit animation), so it never stands over the app for nothing.
            Task { @MainActor [weak overlay] in
                try? await Task.sleep(for: .milliseconds(450))
                if let overlay, !overlay.isShowingMoment, !overlay.isDrawingStatusBar { overlay.isHidden = true }
            }
        }
    }
}

private final class StatusBarHost<Content: View>: UIHostingController<Content> {
    var isLight = false {
        didSet {
            guard isLight != oldValue else { return }
            UIView.animate(withDuration: 0.2) { self.setNeedsStatusBarAppearanceUpdate() }
        }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { isLight ? .lightContent : .default }
    override var childForStatusBarStyle: UIViewController? { nil }
}

/// A window that lets touches through to the app unless a full-screen moment is showing.
final class PassthroughWindow: UIWindow {
    var blocksTouches = false
    var isShowingMoment = false
    var isDrawingStatusBar = false

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        blocksTouches ? super.hitTest(point, with: event) : nil
    }
}

private struct CelebrationLayerHost: View {
    let container: AppContainer

    var body: some View {
        CelebrationLayer()
            .environment(container)
            .environment(\.locale, container.language.effectiveLocale(system: .current))
    }
}
