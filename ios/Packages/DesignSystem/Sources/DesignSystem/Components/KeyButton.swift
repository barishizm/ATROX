import SwiftUI

/// The one button with a body: a key of brushed grey metal that stands out of its bed. It sinks into it under the finger and stays
/// down while `isHeld`, as long as what it started is going on. Only for buying ATROX Pro (docs/DESIGN.md, Buttons).
public struct KeyButtonStyle: ButtonStyle {
    let isHeld: Bool
    let isLively: Bool

    public init(isHeld: Bool, isLively: Bool) {
        self.isHeld = isHeld
        self.isLively = isLively
    }

    public func makeBody(configuration: Configuration) -> some View {
        KeyBody(label: configuration.label, isPressed: configuration.isPressed, isHeld: isHeld, isLively: isLively)
    }
}

extension ButtonStyle where Self == KeyButtonStyle {
    /// - Parameters:
    ///   - isHeld: the key stays down, because what it started has not ended.
    ///   - isLively: now and then a gleam runs over it.
    public static func dsKey(isHeld: Bool = false, isLively: Bool = true) -> KeyButtonStyle {
        KeyButtonStyle(isHeld: isHeld, isLively: isLively)
    }
}

/// What the key is made of, from the edge that catches the light to the foot in the dark.
private enum KeyMetal {
    static let light = Color(white: 0.91)
    static let face = Color(white: 0.76)
    static let low = Color(white: 0.62)
    static let wall = Color(white: 0.44)
    static let wallLow = Color(white: 0.24)
    static let ink = Color(white: 0.07)
}

private struct KeyBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let isHeld: Bool
    let isLively: Bool
    @Environment(\.isEnabled) private var isEnabled

    /// How far the key stands above the page, how far below it when it is down, and the rim of its bed.
    private let rise: CGFloat = 12
    private let sink: CGFloat = 5
    private let rim: CGFloat = 5
    private let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)

    var body: some View {
        let isDown = isPressed || isHeld
        let offset = isDown ? rise + sink : 0
        label
            .font(DSFont.title.weight(.bold))
            .multilineTextAlignment(.center)
            .foregroundStyle(KeyMetal.ink)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background { KeyFace(shape: shape, isDown: isDown, isLively: isLively && isEnabled) }
            // The front wall ends on the page, however high the key stands.
            .background {
                shape.fill(LinearGradient(colors: [KeyMetal.wall, KeyMetal.wallLow], startPoint: UnitPoint(x: 0.5, y: 0.8), endPoint: .bottom))
                    .padding(.bottom, -max(rise - offset, 0))
            }
            .offset(y: offset)
            // Below the page the near edge of the bed hides the foot of the key.
            .mask {
                UnevenRoundedRectangle(bottomLeadingRadius: Radius.md, bottomTrailingRadius: Radius.md, style: .continuous)
                    .padding(.top, -rise).padding(.bottom, -rise)
            }
            .padding(.bottom, rise)
            .background { bed(isDown: isDown) }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.5)
            .dsAnimation(isDown ? DSMotion.press : DSMotion.move, value: isDown)
            .onChange(of: isPressed) { _, pressed in if pressed { Haptics.play(.heavy) } }
    }

    /// The hole the key goes into: dark, its far edge in shadow and its near edge catching light. The metal shines on the page
    /// around it while the key is up.
    private func bed(isDown: Bool) -> some View {
        let outer = RoundedRectangle(cornerRadius: Radius.md + rim, style: .continuous)
        return outer
            .fill(LinearGradient(colors: [Color(white: 0.05), Color(white: 0.15)], startPoint: .top, endPoint: .bottom))
            .overlay { shape.fill(.black).padding(rim) }
            .overlay {
                outer.strokeBorder(LinearGradient(colors: [.white.opacity(0.06), .white.opacity(0.32)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
            .padding(.top, rise)
            .padding(-rim)
            .background {
                outer.fill(.white).padding(.horizontal, Spacing.lg).padding(.top, Spacing.lg)
                    .blur(radius: 26)
                    .opacity(!isEnabled ? 0 : isDown ? 0.06 : 0.2)
            }
    }
}

private struct KeyFace<S: InsettableShape>: View {
    let shape: S
    let isDown: Bool
    let isLively: Bool

    var body: some View {
        shape.fill(LinearGradient(colors: [KeyMetal.light, KeyMetal.face, KeyMetal.low], startPoint: .top, endPoint: .bottom))
            .overlay { if isLively { Gleam(isRunning: !isDown).clipShape(shape) } }
            // The edges: the upper one catches the light, the lower one turns away from it.
            .overlay {
                shape.strokeBorder(LinearGradient(stops: [
                    .init(color: .white.opacity(0.95), location: 0), .init(color: .white.opacity(0.15), location: 0.35),
                    .init(color: KeyMetal.wall.opacity(0.1), location: 0.7), .init(color: KeyMetal.wall.opacity(0.7), location: 1),
                ], startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                .opacity(isDown ? 0.2 : 1)
            }
            // Down in its bed the page throws a shadow on it.
            .overlay {
                shape.fill(Color.black.opacity(0.16).shadow(.inner(color: .black, radius: 9, y: 9)))
                    .opacity(isDown ? 1 : 0)
            }
    }
}

/// A band of light that runs over the key every few seconds and costs nothing in between.
private struct Gleam: View {
    let isRunning: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAcross = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * 0.3
            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.75), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: width, height: proxy.size.height * 2)
                .rotationEffect(.degrees(20))
                .offset(x: isAcross ? proxy.size.width + width * 0.5 : -width * 1.5, y: -proxy.size.height / 2)
        }
        .opacity(isRunning && !reduceMotion ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: isRunning) {
            isAcross = false
            while isRunning, !reduceMotion {
                do { try await Task.sleep(for: .seconds(2.6)) } catch { return }
                withMotion(DSMotion.draw.speed(0.6)) { isAcross = true }
                do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
                isAcross = false
            }
        }
    }
}

#Preview("Key") {
    VStack(spacing: Spacing.xl) {
        Button("7 gün ücretsiz dene") {}.buttonStyle(.dsKey())
        Button("7 gün ücretsiz dene") {}.buttonStyle(.dsKey(isHeld: true))
        Button("7 gün ücretsiz dene") {}.buttonStyle(.dsKey()).disabled(true)
    }
    .padding()
    .dsPreview(.dark)
}
