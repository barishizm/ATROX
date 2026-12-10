import SwiftUI

// Building blocks for reward moments: a confetti burst drawn in one Canvas, a number that counts up, and a meter
// that fills with a glint. All of them settle instantly under Reduce Motion.

/// A one-shot burst of felt-like confetti in the brand colours. Drawn in a single `Canvas`; stops drawing when done.
public struct ConfettiBurst: View {
    /// Change it to fire another burst.
    let trigger: Int
    /// Where the burst starts, as a fraction of the view (0.5, 0.4 = a little above centre).
    var origin: UnitPoint = UnitPoint(x: 0.5, y: 0.42)
    var count: Int = 90
    var duration: Double = 2.8

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt: Date?

    public init(trigger: Int, origin: UnitPoint = UnitPoint(x: 0.5, y: 0.42), count: Int = 90, duration: Double = 2.8) {
        self.trigger = trigger
        self.origin = origin
        self.count = count
        self.duration = duration
    }

    public var body: some View {
        TimelineView(.animation(paused: startedAt == nil)) { timeline in
            Canvas { context, size in
                guard let startedAt else { return }
                let t = timeline.date.timeIntervalSince(startedAt)
                guard t < duration else { return }
                for piece in Self.pieces(count: count, seed: trigger) {
                    draw(piece, at: t, in: &context, size: size)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger, initial: true) { _, _ in
            guard !reduceMotion, trigger > 0 else { return }
            startedAt = .now
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(duration))
                startedAt = nil
            }
        }
    }

    private func draw(_ piece: Piece, at t: Double, in context: inout GraphicsContext, size: CGSize) {
        let start = CGPoint(x: origin.x * size.width, y: origin.y * size.height)
        let gravity = 900.0
        let drag = exp(-1.6 * t)
        // Velocity decays (air drag) while gravity pulls; the sway makes pieces flutter like paper.
        let x = start.x + piece.vx * (1 - drag) / 1.6 + sin(t * piece.flutter + piece.phase) * 14 * min(t, 1)
        let y = start.y + piece.vy * (1 - drag) / 1.6 + 0.5 * gravity * t * t * 0.35
        let fade = t > duration - 0.6 ? max(0, (duration - t) / 0.6) : 1
        var copy = context
        copy.opacity = fade
        copy.translateBy(x: x, y: y)
        copy.rotate(by: .radians(piece.spin * t + piece.phase))
        // A flip around the horizontal axis: the piece narrows and widens as it tumbles.
        copy.scaleBy(x: 1, y: abs(cos(t * piece.flutter * 0.7 + piece.phase)) * 0.8 + 0.2)
        let rect = CGRect(x: -piece.width / 2, y: -piece.height / 2, width: piece.width, height: piece.height)
        let shape = piece.isRound ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1.5)
        copy.fill(shape, with: .color(piece.color))
    }

    struct Piece {
        var vx: Double, vy: Double, spin: Double, flutter: Double, phase: Double
        var width: Double, height: Double, isRound: Bool, color: Color
    }

    static func pieces(count: Int, seed: Int) -> [Piece] {
        var rng = SplitMix(seed: UInt64(truncatingIfNeeded: seed &* 2_654_435_761 &+ 17))
        let colors = [DSColor.accent, DSColor.accent, DSColor.highlight, DSColor.highlight, Color.white, DSColor.accentFill]
        return (0..<count).map { _ in
            let angle = Double.random(in: -Double.pi * 0.92 ... -Double.pi * 0.08, using: &rng)
            let speed = Double.random(in: 380...900, using: &rng)
            let round = Double.random(in: 0...1, using: &rng) < 0.3
            let w = Double.random(in: 6...11, using: &rng)
            return Piece(
                vx: cos(angle) * speed, vy: sin(angle) * speed,
                spin: Double.random(in: -7...7, using: &rng), flutter: Double.random(in: 5...11, using: &rng),
                phase: Double.random(in: 0...(2 * .pi), using: &rng),
                width: w, height: round ? w : w * Double.random(in: 1.4...2.1, using: &rng), isRound: round,
                color: colors[Int.random(in: 0..<colors.count, using: &rng)]
            )
        }
    }
}

/// Deterministic random numbers, so a burst looks the same every time its trigger repeats.
struct SplitMix: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// An integer that counts from `from` to `to` with an ease-out, digits rolling (`numericText`).
public struct CountUpText: View {
    let from: Int
    let to: Int
    var duration: Double
    var delay: Double
    var format: (Int) -> String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Int

    public init(from: Int = 0, to: Int, duration: Double = 0.9, delay: Double = 0, format: @escaping (Int) -> String = { "\($0)" }) {
        self.from = from
        self.to = to
        self.duration = duration
        self.delay = delay
        self.format = format
        _shown = State(initialValue: from)
    }

    public var body: some View {
        Text(verbatim: format(shown))
            .contentTransition(.numericText(value: Double(shown)))
            .accessibilityLabel(Text(verbatim: format(to)))
            .task(id: to) {
                guard !reduceMotion, to != from else { shown = to; return }
                try? await Task.sleep(for: .seconds(delay))
                let steps = min(abs(to - from), 24)
                for step in 1...max(steps, 1) {
                    guard !Task.isCancelled else { return }
                    let progress = Double(step) / Double(max(steps, 1))
                    let eased = 1 - pow(1 - progress, 3)
                    withAnimation(.snappy(duration: 0.18)) { shown = from + Int((Double(to - from) * eased).rounded()) }
                    try? await Task.sleep(for: .seconds(duration / Double(max(steps, 1))))
                }
                shown = to
            }
    }
}

/// A capsule meter that fills with a spring and sends a light glint across when it grows.
public struct GlintMeter: View {
    let fraction: Double
    var tint: Color
    var height: CGFloat
    var track: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0
    @State private var glint: CGFloat = -0.3

    public init(fraction: Double, tint: Color = DSColor.accent, height: CGFloat = 10, track: Color = DSColor.textPrimary.opacity(0.1)) {
        self.fraction = fraction
        self.tint = tint
        self.height = height
        self.track = track
    }

    public var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(tint)
                    .frame(width: max(height, width * min(max(shown, 0), 1)))
                    .opacity(shown > 0.001 ? 1 : 0)
                    .overlay(alignment: .leading) {
                        LinearGradient(colors: [.white.opacity(0), .white.opacity(0.55), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 36)
                            .offset(x: glint * width)
                            .blendMode(.plusLighter)
                    }
                    .clipShape(Capsule())
            }
        }
        .frame(height: height)
        .onChange(of: fraction, initial: true) { old, new in
            guard !reduceMotion else { shown = new; return }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.82).delay(0.1)) { shown = new }
            if new > old || old == new {
                glint = -0.3
                withAnimation(.easeOut(duration: 0.9).delay(0.35)) { glint = 1.1 }
            }
        }
        .accessibilityElement()
        .accessibilityValue(Text(verbatim: "\(Int((fraction * 100).rounded())) %"))
    }
}
