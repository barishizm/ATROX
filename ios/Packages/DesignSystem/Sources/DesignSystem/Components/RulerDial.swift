import SwiftUI

/// A ruler that turns under the finger: the value is the tick below the needle. It keeps its momentum, stops on a tick
/// and clicks on every one it passes. Bigger targets than a keypad, for a value that is "about this much".
public struct RulerDial: View {
    @Binding private var tick: Int
    private let ticks: ClosedRange<Int>
    private let majorEvery: Int
    private let label: (Int) -> String
    private let value: String

    @State private var position: ScrollPosition
    @State private var isDriven = false

    private static let pitch: CGFloat = 12

    /// - Parameters:
    ///   - tick: the chosen tick. It changes only when the finger (or VoiceOver) moves the ruler.
    ///   - majorEvery: every n-th tick is long and carries `label`.
    ///   - value: what VoiceOver reads as the current value.
    public init(tick: Binding<Int>, in ticks: ClosedRange<Int>, majorEvery: Int, value: String, label: @escaping (Int) -> String) {
        _tick = tick
        self.ticks = ticks
        self.majorEvery = majorEvery
        self.value = value
        self.label = label
        _position = State(initialValue: ScrollPosition(x: Self.offset(tick.wrappedValue, in: ticks)))
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(ticks, id: \.self) { mark($0) }
                }
                // Room on both sides, so the first and the last tick reach the needle too.
                .padding(.horizontal, max(0, (proxy.size.width - Self.pitch) / 2))
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(TickBehavior(pitch: Self.pitch))
            .scrollPosition($position)
            .onScrollPhaseChange { _, phase in
                switch phase {
                case .tracking, .interacting, .decelerating: isDriven = true
                case .idle, .animating: isDriven = false
                @unknown default: isDriven = false
                }
            }
            .onScrollGeometryChange(for: Int.self) { geometry in
                ticks.lowerBound + Int((geometry.contentOffset.x / Self.pitch).rounded())
            } action: { _, new in
                let new = min(max(new, ticks.lowerBound), ticks.upperBound)
                guard isDriven, new != tick else { return }
                Haptics.play(.selection)
                tick = new
            }
            // Set from outside (another lift was chosen): the ruler turns to the new value by itself.
            .onChange(of: tick) { _, new in
                if !isDriven { withMotion(DSMotion.move) { position.scrollTo(x: Self.offset(new, in: ticks)) } }
            }
            .mask {
                LinearGradient(
                    stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.28),
                            .init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                    startPoint: .leading, endPoint: .trailing
                )
            }
            .overlay(alignment: .top) {
                Capsule().fill(DSColor.accent).frame(width: 4, height: 39)  // ends above the number of a long tick
                    .shadow(color: DSColor.accentFill.opacity(0.35), radius: 6)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 74)
        .accessibilityElement()
        .accessibilityValue(Text(verbatim: value))
        .accessibilityAdjustableAction { step in
            switch step {
            case .increment: tick = min(tick + 1, ticks.upperBound)
            case .decrement: tick = max(tick - 1, ticks.lowerBound)
            @unknown default: break
            }
        }
    }

    private static func offset(_ tick: Int, in ticks: ClosedRange<Int>) -> CGFloat { CGFloat(tick - ticks.lowerBound) * pitch }

    private func mark(_ index: Int) -> some View {
        let isMajor = index.isMultiple(of: majorEvery)
        return VStack(spacing: Spacing.sm) {
            Capsule()
                .fill(isMajor ? DSColor.textSecondary : DSColor.textTertiary.opacity(0.6))
                .frame(width: 2, height: isMajor ? 34 : 18)
            if isMajor {
                Text(verbatim: label(index)).font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary).fixedSize()
                    // The ticks keep their distance, so larger labels would run into each other. The value itself grows beside the ruler.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
        .frame(width: Self.pitch, height: 74, alignment: .top)
    }
}

/// Comes to rest on a tick, never between two.
private struct TickBehavior: ScrollTargetBehavior {
    let pitch: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.x = (target.rect.origin.x / pitch).rounded() * pitch
    }
}

#Preview("Dark") { RulerDialDemo().dsPreview(.dark) }
#Preview("Light") { RulerDialDemo().dsPreview(.light) }

private struct RulerDialDemo: View {
    @State private var tick = 32
    var body: some View {
        VStack(spacing: Spacing.md) {
            Text(verbatim: "\(Double(tick) * 2.5)").dsHero(.stage)
            RulerDial(tick: $tick, in: 0...120, majorEvery: 4, value: "\(tick)") { "\(Int(Double($0) * 2.5))" }
        }
    }
}
