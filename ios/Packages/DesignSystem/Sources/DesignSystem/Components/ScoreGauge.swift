import SwiftUI

/// The 0–100 score as a wide open dial: fine ticks all round, the reached ones lit in the level's colour, and the number
/// large in the middle. The dial fills once when it appears.
public struct ScoreGauge<Caption: View>: View {
    private let score: Double?
    private let isOnScreen: Bool
    private let caption: Caption
    @State private var shown: Double = 0
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 76
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `nil` draws the empty dial. It waits for `isOnScreen` to fill: a canvas that is animated in a hidden tab keeps the frame it
    /// was hidden with.
    public init(score: Double?, isOnScreen: Bool = true, @ViewBuilder caption: () -> Caption) {
        self.score = score.map { ScoreRing.clamped($0) }
        self.isOnScreen = isOnScreen
        self.caption = caption()
    }

    private var color: Color { score.map { DSColor.levelFill(ScoreLevel(score: $0)) } ?? DSColor.textTertiary }

    public var body: some View {
        ZStack(alignment: .bottom) {
            Dial(value: shown, color: color, rest: DSColor.surfaceOverlay)
                .shadow(color: color.opacity(0.35), radius: 14)
                .aspectRatio(1.62, contentMode: .fit)
            VStack(spacing: 0) {
                if score != nil {
                    CountingNumber(value: shown)
                        .font(DSFont.fitted(min(numberSize, 88)))
                        .foregroundStyle(DSColor.textPrimary)
                }
                caption
            }
            .padding(.bottom, Spacing.xs)
        }
        .onAppear { update() }
        .onChange(of: score) { update() }
        .onChange(of: isOnScreen) { update() }
    }

    private func update() {
        guard isOnScreen else { return }
        if reduceMotion { shown = score ?? 0 } else { withAnimation(DSMotion.draw) { shown = score ?? 0 } }
    }
}

private struct CountingNumber: View, Animatable {
    var value: Double
    nonisolated var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { Text(verbatim: "\(Int(value.rounded()))") }
}

private struct Dial: View, Animatable {
    var value: Double
    let color: Color
    let rest: Color
    nonisolated var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    private static let ticks = 60
    /// Degrees either side of the top.
    private static let reach = 104.0

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width / 2, size.height / (1 + sin((Self.reach - 90) * .pi / 180))) - 2
            let center = CGPoint(x: size.width / 2, y: radius + 2)
            for index in 0...Self.ticks {
                let share = Double(index) / Double(Self.ticks)
                let angle = (-90 - Self.reach + share * Self.reach * 2) * .pi / 180
                let isLit = value > 0 && share * 100 <= value
                let isTip = isLit && (share + 1 / Double(Self.ticks)) * 100 > value
                let length: CGFloat = isTip ? 30 : 20
                var path = Path()
                path.move(to: CGPoint(x: center.x + cos(angle) * (radius - length), y: center.y + sin(angle) * (radius - length)))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius))
                let strength = isTip ? 1 : 0.35 + 0.65 * (value > 0 ? share * 100 / value : 0)
                context.stroke(
                    path, with: .color(isLit ? color.opacity(strength) : rest),
                    style: StrokeStyle(lineWidth: isTip ? 4 : 3, lineCap: .round)
                )
            }
        }
        .accessibilityHidden(true)
    }
}
