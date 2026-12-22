import SwiftUI

// The app's material: dark graphite lit from above. The upper edge catches light, the lower one sinks into the ground, so a
// card has a body without a shadow or an outline.

extension DSColor {
    /// The lit upper part of a card.
    public static let surfaceTop = Color(light: Palette.light.surface, dark: RGB(hex: 0x1C1F27))
    static let edgeTop = Color(light: Palette.light.separator, dark: RGB(hex: 0x3B404D))
    static let edgeBottom = Color(light: Palette.light.separator, dark: RGB(hex: 0x1A1D24))
    /// The two ends of the main button.
    static let accentTop = Color(light: RGB(hex: 0x4776EC), dark: RGB(hex: 0x4776EC))
    static let accentBottom = Color(light: RGB(hex: 0x2C59CC), dark: RGB(hex: 0x2C59CC))
}

extension View {
    /// Ground of every card, chip and quiet button.
    public func dsSurface<S: InsettableShape>(_ shape: S) -> some View {
        background(LinearGradient(colors: [DSColor.surfaceTop, DSColor.surface], startPoint: .top, endPoint: .bottom), in: shape)
            .overlay(
                shape.strokeBorder(LinearGradient(colors: [DSColor.edgeTop, DSColor.edgeBottom], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            )
    }

    /// Ground of the one main action of a screen: the brand blue, lit from above, with its own light on the floor.
    public func dsAccentSurface<S: InsettableShape>(_ shape: S, glow: Bool = true) -> some View {
        background {
            shape.fill(LinearGradient(colors: [DSColor.accentTop, DSColor.accentBottom], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1
                ))
                .shadow(color: DSColor.accentFill.opacity(glow ? 0.45 : 0), radius: 18, y: 8)
        }
    }
}
