import SwiftUI

/// The letter of the logo turning in place while something loads. Takes the colour of the text around it: black in the light
/// appearance, white in the dark one. Quick through the turn and slow where the letter stands upright, so it can be read.
public struct LogoSpinner: View {
    static let turn: TimeInterval = 1.3

    private let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(size: CGFloat = 24) { self.size = size }

    public var body: some View {
        TimelineView(.animation) { context in
            let progress = Self.progress(at: context.date.timeIntervalSinceReferenceDate)
            Image("LogoMark", bundle: .module).resizable().scaledToFit()
                .frame(width: size, height: size)
                .rotationEffect(.degrees(reduceMotion ? 0 : 360 * Self.eased(progress)))
                // Without movement it breathes instead.
                .opacity(reduceMotion ? 0.65 + 0.35 * cos(2 * .pi * progress) : 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// How far into the current turn, 0..<1.
    static func progress(at time: TimeInterval) -> Double {
        let rest = time.truncatingRemainder(dividingBy: turn)
        return (rest < 0 ? rest + turn : rest) / turn
    }

    /// Never stops and never turns back.
    static func eased(_ progress: Double) -> Double { progress - 0.8 * sin(2 * .pi * progress) / (2 * .pi) }
}

/// `ProgressView()` everywhere in the app: the turning logo. A bar with a known length stays a bar.
public struct LogoProgressStyle: ProgressViewStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        if configuration.fractionCompleted != nil {
            ProgressView(configuration).progressViewStyle(.linear)
        } else {
            VStack(spacing: Spacing.sm) {
                SizedSpinner()
                configuration.label
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private struct SizedSpinner: View {
        @Environment(\.controlSize) private var controlSize

        var body: some View {
            LogoSpinner(size: controlSize == .small || controlSize == .mini ? 18 : 24)
                .accessibilityHidden(false)
                .accessibilityLabel(Text("ds.state.loading", bundle: .module))
        }
    }
}

public extension ProgressViewStyle where Self == LogoProgressStyle {
    static var logo: LogoProgressStyle { LogoProgressStyle() }
}
