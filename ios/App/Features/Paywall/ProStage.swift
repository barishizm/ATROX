import DesignSystem
import SwiftUI

/// The upper part of the page of ATROX Pro: the grey body on black in front of three lamps that go through the colours of the
/// score levels, with dust rising in their light. It fades out where the words begin.
struct ProStage: View {
    /// One turn of the lamps through all of their colours.
    static let period: TimeInterval = 14
    /// From one band of light over the muscles to the next, and the share of it the band is on its way.
    static let sweep: TimeInterval = 5
    static let run = 0.7

    /// The lamps are brass for somebody who has Pro.
    let isGold: Bool
    /// Status and navigation bar, behind which the stage begins.
    let topInset: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isTabSelected) private var isTabSelected
    @State private var hasSettled = false

    var body: some View {
        let isStill = reduceMotion || !IdleMotion.isAllowed
        GeometryReader { proxy in
            let size = proxy.size
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: isStill || !isTabSelected)) { timeline in
                let turn = isStill ? 0.1 : Self.share(of: Self.period, at: timeline.date)
                let climb = isStill ? 0.62 : Self.share(of: Self.sweep, at: timeline.date) / Self.run
                let width = Self.figureWidth(in: size, topInset: topInset)
                ZStack(alignment: .top) {
                    glow(turn, in: size).frame(width: size.width, height: size.height)
                    if !isStill {
                        ProDust(time: timeline.date.timeIntervalSinceReferenceDate, turn: turn, isGold: isGold).frame(width: size.width, height: size.height)
                    }
                    LitFigure(climb: climb)
                        .frame(width: width, height: width / LitFigure.aspect)
                        .scaleEffect(hasSettled || isStill ? 1 : 1.12, anchor: .top)
                        .padding(.top, topInset * Self.headroom)
                }
                .frame(width: size.width, height: size.height, alignment: .top)
                .mask {
                    LinearGradient(
                        stops: [.init(color: .black, location: 0.55), .init(color: .black.opacity(0), location: 0.98)], startPoint: .top, endPoint: .bottom
                    )
                }
            }
        }
        .dsAnimation(DSMotion.draw, value: hasSettled)
        .onAppear { hasSettled = true }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The head begins below the clock, between the buttons of the navigation bar.
    private static let headroom: CGFloat = 0.55
    /// Name and line at the foot of the stage.
    private static let words: CGFloat = 60

    /// As large as shows the body down to the thighs above the words; on a low stage no narrower than three fifths of a phone.
    static func figureWidth(in size: CGSize, topInset: CGFloat) -> CGFloat {
        let room = size.height - topInset * headroom - words
        return min(max(room / 0.6 * LitFigure.aspect, min(size.width, 400) * 0.6), size.width * 0.95, 460)
    }

    static func share(of period: TimeInterval, at date: Date) -> Double {
        date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
    }

    /// A lamp on either side and one behind the shoulders. Their hues are neighbours in the turn, so it is one light and not three.
    private func glow(_ turn: Double, in size: CGSize) -> some View {
        let reach = max(size.width, size.height) * 0.62
        return ZStack {
            lamp(turn, at: UnitPoint(x: 0.06, y: 0.5), reach: reach)
            lamp(turn + 0.07, at: UnitPoint(x: 0.5, y: 0.36), reach: reach * 0.72)
            lamp(turn + 0.14, at: UnitPoint(x: 0.94, y: 0.5), reach: reach)
        }
    }

    private func lamp(_ turn: Double, at place: UnitPoint, reach: CGFloat) -> some View {
        let color = isGold ? DSColor.highlightFill : ProLight.color(at: turn)
        return RadialGradient(
            stops: [
                .init(color: color.opacity(0.85), location: 0), .init(color: color.opacity(0.3), location: 0.42), .init(color: color.opacity(0), location: 1),
            ],
            center: place, startRadius: 0, endRadius: reach
        )
        .blendMode(.plusLighter)
    }
}

/// Dust in the light, rising. Every speck follows from the clock, so there is nothing to keep.
private struct ProDust: View {
    let time: TimeInterval
    let turn: Double
    let isGold: Bool

    var body: some View {
        Canvas { context, size in
            for index in 0..<34 {
                let seed = Double(index)
                let lap = MascotClock.noise(seed, 1) + time / (7 + 9 * MascotClock.noise(seed, 2))
                let way = lap - lap.rounded(.down)
                let x = MascotClock.noise(seed, 3) + 0.03 * sin(time * 0.7 + seed)
                let radius = 0.8 + 1.7 * MascotClock.noise(seed, 4)
                let place = CGPoint(x: x * size.width, y: (1 - way) * size.height)
                let color = isGold ? DSColor.highlightFill : ProLight.color(at: turn + x * 0.14)
                context.opacity = sin(way * .pi) * (0.35 + 0.65 * MascotClock.noise(seed, 5))
                context.fill(Path(ellipseIn: CGRect(x: place.x - radius, y: place.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(color))
            }
        }
    }
}
