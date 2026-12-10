import DesignSystem
import SwiftUI

/// The plush coach's poses. Each matches a moment: a meal, a set, a glass of water, a rank.
enum MascotPose: String, CaseIterable {
    case welcome, happy, excited, cool, eat, lift, water, sleep, trophy, streak, worried, flex

    var assetName: String {
        switch self {
        case .welcome: "MascotWelcome"
        case .happy: "MascotHappy"
        case .excited: "MascotExcited"
        case .cool: "MascotCool"
        case .eat: "MascotEat"
        case .lift: "MascotLift"
        case .water: "MascotWater"
        case .sleep: "MascotSleep"
        case .trophy: "MascotTrophy"
        case .streak: "MascotStreak"
        case .worried: "MascotWorried"
        case .flex: "MascotFlex"
        }
    }
}

/// The mascot, alive: it breathes while idle, hops with squash and stretch when tapped or told to, and can keep
/// bouncing through a celebration. Decorative to VoiceOver; Reduce Motion keeps it still.
struct MascotView: View {
    let pose: MascotPose
    var size: CGFloat = 120
    /// Breathe slowly while on screen.
    var breathes = true
    /// Hop when tapped (with a light tap of haptics).
    var reactsToTap = true
    /// Bump to make it hop from outside (a logged meal, a finished goal).
    var hopTrigger = 0
    /// Keep hopping, for the big moments.
    var keepsCelebrating = false
    /// Pop in from small when it first appears.
    var popsIn = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hops = 0
    @State private var breathing = false
    @State private var appeared = false

    var body: some View {
        Image(pose.assetName)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            // Breathing: a slow inhale stretches the plush up and a touch narrower.
            .scaleEffect(x: breathing ? 0.985 : 1, y: breathing ? 1.025 : 1, anchor: .bottom)
            .keyframeAnimator(initialValue: Hop(), trigger: hops) { content, frame in
                content
                    .scaleEffect(x: frame.stretchX, y: frame.stretchY, anchor: .bottom)
                    .rotationEffect(.degrees(frame.tilt), anchor: .bottom)
                    .offset(y: frame.lift * size)
            } keyframes: { _ in
                // Anticipation squash, stretch on take-off, apex, fall, landing squash, settle.
                KeyframeTrack(\.stretchY) {
                    CubicKeyframe(0.86, duration: 0.10)
                    CubicKeyframe(1.12, duration: 0.12)
                    CubicKeyframe(1.0, duration: 0.14)
                    CubicKeyframe(1.0, duration: 0.14)
                    CubicKeyframe(0.88, duration: 0.08)
                    SpringKeyframe(1.0, duration: 0.3, spring: .bouncy)
                }
                KeyframeTrack(\.stretchX) {
                    CubicKeyframe(1.12, duration: 0.10)
                    CubicKeyframe(0.92, duration: 0.12)
                    CubicKeyframe(1.0, duration: 0.14)
                    CubicKeyframe(1.0, duration: 0.14)
                    CubicKeyframe(1.1, duration: 0.08)
                    SpringKeyframe(1.0, duration: 0.3, spring: .bouncy)
                }
                KeyframeTrack(\.lift) {
                    LinearKeyframe(0, duration: 0.10)
                    CubicKeyframe(-0.2, duration: 0.22)
                    CubicKeyframe(0, duration: 0.16)
                    LinearKeyframe(0, duration: 0.4)
                }
                KeyframeTrack(\.tilt) {
                    LinearKeyframe(0, duration: 0.12)
                    CubicKeyframe(-5, duration: 0.14)
                    CubicKeyframe(4, duration: 0.18)
                    SpringKeyframe(0, duration: 0.4, spring: .bouncy)
                }
            }
            .scaleEffect(popsIn && !appeared ? 0.3 : 1, anchor: .bottom)
            .opacity(popsIn && !appeared ? 0 : 1)
            .contentShape(Rectangle())
            .onTapGesture {
                guard reactsToTap else { return }
                Haptics.play(.light)
                hop()
            }
            .accessibilityHidden(true)
            .onAppear {
                if popsIn {
                    if reduceMotion { appeared = true } else {
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { appeared = true }
                    }
                }
                guard breathes, !reduceMotion, IdleMotion.isAllowed else { return }
                withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true).delay(0.3)) { breathing = true }
            }
            .onChange(of: hopTrigger) { _, _ in hop() }
            .task(id: keepsCelebrating) {
                guard keepsCelebrating, !reduceMotion else { return }
                try? await Task.sleep(for: .milliseconds(350))
                while !Task.isCancelled {
                    hops += 1
                    try? await Task.sleep(for: .milliseconds(1050))
                }
            }
    }

    private func hop() {
        guard !reduceMotion else { return }
        hops += 1
    }

    private struct Hop {
        var stretchX = 1.0
        var stretchY = 1.0
        var lift = 0.0
        var tilt = 0.0
    }
}

/// A speech bubble the mascot can say a line in; the tail points down-left at the mascot.
struct MascotBubble: View {
    let text: Text

    var body: some View {
        text
            .font(DSFont.callout.weight(.semibold))
            .foregroundStyle(DSColor.textPrimary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .background(DSColor.surfaceRaised, in: BubbleShape())
    }
}

/// A rounded rectangle with a small tail on its lower-left edge.
private struct BubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = 16
        var path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        path.move(to: CGPoint(x: rect.minX + 2, y: rect.maxY - 22))
        path.addQuadCurve(to: CGPoint(x: rect.minX - 9, y: rect.maxY - 6), control: CGPoint(x: rect.minX - 2, y: rect.maxY - 10))
        path.addQuadCurve(to: CGPoint(x: rect.minX + 14, y: rect.maxY - 2), control: CGPoint(x: rect.minX + 2, y: rect.maxY - 2))
        path.closeSubpath()
        return path
    }
}

/// Endless idle loops (breathing, a flickering flame) are off under UI tests, which wait for the app to go idle.
enum IdleMotion {
    static let isAllowed: Bool = {
        let args = ProcessInfo.processInfo.arguments
        return !args.contains { $0.hasPrefix("-uitest") } || args.contains("-uitest-celebrations")
    }()
}
