import SwiftUI

// Small pictures beside a number: no axis, no ticks, no text. The number they stand beside says what they show, and it is what a
// screen reader reads. Plain drawing instead of a `Chart` each, so a page can hold several and still scroll.

private enum MiniChart {
    /// The place of something that has not happened.
    static let empty = DSColor.textPrimary.opacity(0.2)
}

/// One bar for each day or week, over the whole width. The current one has the full colour, the others step back; a day without
/// anything keeps its place as a line on the ground.
public struct MiniBars: View {
    private let values: [Double]
    private let current: Int?
    private let tint: Color

    /// - Parameter current: the bar in full colour; nil colours them all.
    public init(_ values: [Double], current: Int?, tint: Color = DSColor.textPrimary) {
        self.values = values
        self.current = current
        self.tint = tint
    }

    public var body: some View {
        Canvas { context, size in
            for (index, bar) in Self.bars(values, in: size).enumerated() {
                let isEmpty = values[index] <= 0
                let radius = isEmpty ? 0 : min(4, bar.width / 2, bar.height)
                let shape = Path(roundedRect: bar, cornerRadii: RectangleCornerRadii(topLeading: radius, topTrailing: radius))
                let isFull = !isEmpty && (current == nil || index == current)
                context.fill(shape, with: .color(isFull ? tint : (isEmpty ? MiniChart.empty : tint.opacity(0.35))))
            }
        }
        .accessibilityHidden(true)
    }

    /// The first bar starts at the left edge and the last one ends at the right; the tallest reaches the top.
    static func bars(_ values: [Double], in size: CGSize) -> [CGRect] {
        guard !values.isEmpty, size.width > 0 else { return [] }
        let count = CGFloat(values.count), gap: CGFloat = 0.5
        let width = size.width / (count + gap * (count - 1))
        let most = values.max() ?? 0
        return values.enumerated().map { index, value in
            let height = most > 0 && value > 0 ? max(size.height * value / most, 4) : 2
            return CGRect(x: CGFloat(index) * width * (1 + gap), y: size.height - height, width: width, height: height)
        }
    }
}

/// So many done out of so many, a piece for each. What goes beyond the goal adds pieces.
public struct MiniSegments: View {
    private let done: Int
    private let goal: Int
    private let tint: Color

    public init(done: Int, goal: Int, tint: Color = DSColor.highlightFill) {
        self.done = done
        self.goal = goal
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(0..<max(goal, done, 1), id: \.self) { index in
                Capsule().fill(index < done ? tint : MiniChart.empty)
            }
        }
        .frame(height: Spacing.sm)
        .accessibilityHidden(true)
    }
}

/// How a value went: a line that ends in a dot where it stands now, over a faint wash.
public struct MiniLine: View {
    /// Where a value lies in time, in any unit, and how much it is.
    public struct Point: Sendable, Equatable {
        public let x: Double
        public let y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    private let points: [Point]
    private let span: Double
    private let tint: Color

    /// - Parameter span: what the height stands for at least, so that a small change is not drawn as a steep one.
    public init(_ points: [Point], span: Double = 0, tint: Color = DSColor.textPrimary) {
        self.points = points
        self.span = span
        self.tint = tint
    }

    public var body: some View {
        Canvas { context, size in
            let dot: CGFloat = 4
            // From the left edge to where the dot still has room.
            let area = CGRect(x: 1, y: dot, width: size.width - dot - 1, height: size.height - 2 * dot)
            let places = Self.places(points, in: area, span: span)
            guard let first = places.first, let last = places.last, places.count > 1 else { return }
            var line = Path()
            line.addLines(places)
            var wash = line
            wash.addLine(to: CGPoint(x: last.x, y: size.height))
            wash.addLine(to: CGPoint(x: first.x, y: size.height))
            wash.closeSubpath()
            context.fill(wash, with: .linearGradient(
                Gradient(colors: [tint.opacity(0.22), tint.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            ))
            context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: last.x - dot, y: last.y - dot, width: dot * 2, height: dot * 2)), with: .color(tint))
        }
        .accessibilityHidden(true)
    }

    /// The points spread over the area, the lowest value on its lower edge. Values closer together than `span` stay around the middle.
    static func places(_ points: [Point], in area: CGRect, span: Double = 0) -> [CGPoint] {
        guard let left = points.map(\.x).min(), let right = points.map(\.x).max(), let low = points.map(\.y).min(), let high = points.map(\.y).max()
        else { return [] }
        let range = max(high - low, span), bottom = (low + high - range) / 2
        return points.map { point in
            CGPoint(
                x: right > left ? area.minX + area.width * (point.x - left) / (right - left) : area.midX,
                y: range > 0 ? area.maxY - area.height * (point.y - bottom) / range : area.midY
            )
        }
    }
}

/// A whole and its parts: one bar over the full width with a piece for each part, as long as the part is large. What is missing to
/// the whole keeps its place.
public struct MiniShares: View {
    public struct Part: Sendable {
        public let value: Double
        public let tint: Color

        public init(_ value: Double, tint: Color) {
            self.value = value
            self.tint = tint
        }
    }

    private let parts: [Part]
    private let rest: Double

    public init(_ parts: [Part], rest: Double = 0) {
        self.parts = parts
        self.rest = rest
    }

    public var body: some View {
        Canvas { context, size in
            let all = parts + [Part(rest, tint: MiniChart.empty)]
            for (part, piece) in zip(all, Self.pieces(all.map(\.value), in: size)) {
                if let piece { context.fill(Path(roundedRect: piece, cornerRadius: 2), with: .color(part.tint)) }
            }
        }
        .frame(height: Spacing.sm + Spacing.xs)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    /// The pieces beside each other with a gap between them. A part of nothing takes no room and no gap.
    static func pieces(_ values: [Double], in size: CGSize) -> [CGRect?] {
        let gap: CGFloat = 2
        let present = values.filter { $0 > 0 }
        let room = size.width - gap * CGFloat(max(present.count - 1, 0)), total = present.reduce(0, +)
        var x: CGFloat = 0
        return values.map { value in
            guard value > 0, room > 0 else { return nil }
            let width = room * value / total
            defer { x += width + gap }
            return CGRect(x: x, y: 0, width: width, height: size.height)
        }
    }
}

/// Where a value stands: a line, its usual stretch brighter, and a dot on the value.
public struct MiniRange: View {
    private let value: Double
    private let usual: ClosedRange<Double>
    private let scale: ClosedRange<Double>
    private let tint: Color

    /// - Parameters:
    ///   - usual: the stretch most people should be in.
    ///   - scale: what the whole line stands for. A value outside of it stays at its end.
    public init(_ value: Double, usual: ClosedRange<Double>, scale: ClosedRange<Double>, tint: Color = DSColor.textPrimary) {
        self.value = value
        self.usual = usual
        self.scale = scale
        self.tint = tint
    }

    public var body: some View {
        Canvas { context, size in
            let line: CGFloat = 6, dot = size.height
            func capsule(from start: CGFloat, to end: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: start, y: (size.height - line) / 2, width: end - start, height: line), cornerRadius: line / 2)
            }
            context.fill(capsule(from: 0, to: size.width), with: .color(MiniChart.empty))
            let start = size.width * Self.share(of: usual.lowerBound, in: scale), end = size.width * Self.share(of: usual.upperBound, in: scale)
            context.fill(capsule(from: start, to: end), with: .color(tint.opacity(0.45)))
            let x = dot / 2 + (size.width - dot) * Self.share(of: value, in: scale)
            // A ring of the ground sets the dot apart from the line.
            context.blendMode = .destinationOut
            context.fill(Path(ellipseIn: CGRect(x: x - dot / 2 - 2, y: -2, width: dot + 4, height: dot + 4)), with: .color(.black))
            context.blendMode = .normal
            context.fill(Path(ellipseIn: CGRect(x: x - dot / 2, y: 0, width: dot, height: dot)), with: .color(tint))
        }
        .frame(height: Spacing.sm + Spacing.xs)
        .accessibilityHidden(true)
    }

    /// 0 at the beginning of the scale, 1 at its end.
    static func share(of value: Double, in scale: ClosedRange<Double>) -> Double {
        guard scale.upperBound > scale.lowerBound else { return 0 }
        return min(max((value - scale.lowerBound) / (scale.upperBound - scale.lowerBound), 0), 1)
    }
}

#Preview("Dark") { MiniChartsDemo().dsPreview(.dark) }
#Preview("Light") { MiniChartsDemo().dsPreview(.light) }

private struct MiniChartsDemo: View {
    var body: some View {
        Card {
            VStack(spacing: Spacing.lg) {
                MiniBars([12, 18, 0, 22, 16, 24, 20, 9], current: 7).frame(height: 32)
                MiniBars([0, 25, 0, 0, 40, 0, 0], current: nil, tint: DSColor.highlightFill).frame(height: 32)
                MiniSegments(done: 2, goal: 4)
                MiniShares([.init(3, tint: DSColor.levelFill(.intermediate)), .init(8, tint: DSColor.levelFill(.advanced))], rest: 6)
                MiniRange(21.1, usual: 18.5...25, scale: 15...35)
                MiniLine([(0, 71), (3, 72.5), (4, 72), (9, 76), (14, 79)].map { MiniLine.Point(x: $0.0, y: $0.1) }).frame(height: 40)
            }
        }
    }
}
