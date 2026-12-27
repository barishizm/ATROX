import SwiftUI

// The motions of `threeBallsTriangle` and `threeBallsBouncing` from github.com/SwiftfulThinking/SwiftfulLoadingIndicators,
// written anew: any size, the colour of the text around them, and Reduce Motion.

/// Something loads: three balls leave one point for the corners of a triangle and come back, turning once each way.
public struct BallsTriangle: View {
    /// One way, out or back.
    static let leg: TimeInterval = 1

    private let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(size: CGFloat = 24) { self.size = size }

    public var body: some View {
        TimelineView(.animation) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let reach = (reduceMotion ? 1 : Self.spread(at: time)) * size / 3
            ZStack {
                ball.offset(y: -reach)
                ball.offset(x: -reach, y: reach)
                ball.offset(x: reach, y: reach)
            }
            .frame(width: size, height: size)
            .rotationEffect(.degrees(reduceMotion ? 0 : 360 * Self.turn(at: time)))
            // Without movement it breathes instead.
            .opacity(reduceMotion ? 0.4 + 0.6 * Self.spread(at: time) : 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var ball: some View { Circle().frame(width: size / 3, height: size / 3) }

    /// 0 with the balls on one point, 1 at the corners.
    static func spread(at time: TimeInterval) -> Double {
        let way = LoopTime.progress(at: time, period: 2 * leg) * 2
        return UnitCurve.easeInOut.value(at: way <= 1 ? way : 2 - way)
    }

    /// How much of the current turn is done, 0..<1.
    static func turn(at time: TimeInterval) -> Double {
        UnitCurve.easeInOut.value(at: LoopTime.progress(at: time, period: leg))
    }
}

/// The AI is answering: three balls in a row jump one after the other.
public struct BallsBouncing: View {
    static let count = 3
    /// From one ball's jump to the next one's.
    static let beat: TimeInterval = 0.25

    private let width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(width: CGFloat = 32) { self.width = width }

    public var body: some View {
        let gap = width / 10
        let ball = (width - 2 * gap) / 3
        TimelineView(.animation) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: gap) {
                ForEach(0..<Self.count, id: \.self) { index in
                    let lift = Self.lift(of: index, at: time)
                    Circle()
                        .frame(width: ball, height: ball)
                        .offset(y: reduceMotion ? 0 : gap * (1 - 2 * lift))
                        // Without movement they light up in turn.
                        .opacity(reduceMotion ? 0.4 + 0.6 * lift : 1)
                }
            }
        }
        .frame(width: width, height: ball + 2 * gap)
        .accessibilityHidden(true)
    }

    /// How high a ball is, 0...1. It is called down while still rising, so the way up and the way down overlap.
    static func lift(of index: Int, at time: TimeInterval) -> Double {
        let period = Double(count) * beat
        let elapsed = LoopTime.progress(at: time - Double(index) * beat, period: period) * period
        func eased(_ time: TimeInterval) -> Double { UnitCurve.easeInOut.value(at: min(max(time / (2 * beat), 0), 1)) }
        return eased(elapsed) - eased(elapsed - beat)
    }
}

enum LoopTime {
    /// How far into the current round, 0..<1.
    static func progress(at time: TimeInterval, period: TimeInterval) -> Double {
        let rest = time.truncatingRemainder(dividingBy: period)
        return (rest < 0 ? rest + period : rest) / period
    }
}

/// `ProgressView()` everywhere in the app: the triangle of balls. A bar with a known length stays a bar.
public struct BallsProgressStyle: ProgressViewStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        if configuration.fractionCompleted != nil {
            ProgressView(configuration).progressViewStyle(.linear)
        } else {
            VStack(spacing: Spacing.sm) {
                SizedBalls()
                configuration.label
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private struct SizedBalls: View {
        @Environment(\.controlSize) private var controlSize

        var body: some View {
            BallsTriangle(size: controlSize == .small || controlSize == .mini ? 18 : 24)
                .accessibilityHidden(false)
                .accessibilityLabel(Text("ds.state.loading", bundle: .module))
        }
    }
}

public extension ProgressViewStyle where Self == BallsProgressStyle {
    static var balls: BallsProgressStyle { BallsProgressStyle() }
}
