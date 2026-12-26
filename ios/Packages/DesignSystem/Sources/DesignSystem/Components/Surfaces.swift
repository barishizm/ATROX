import SwiftUI

// The app's material: dark graphite lit from above. The upper edge catches light, the lower one sinks into the ground, and a
// soft shadow, lighter than a button's, lifts the card off the page.

extension DSColor {
    /// The lit upper part of a card.
    public static let surfaceTop = pair(\.surfaceTop)
    static let edgeTop = pair(\.edgeTop)
    static let edgeBottom = pair(\.edgeBottom)
}

extension View {
    /// Ground of every card and of chips that lie in the content.
    public func dsSurface<S: InsettableShape>(_ shape: S) -> some View {
        dsCardShadow(LinearGradient(colors: [DSColor.surfaceTop, DSColor.surface], startPoint: .top, endPoint: .bottom), in: shape)
            .overlay(
                shape.strokeBorder(LinearGradient(colors: [DSColor.edgeTop, DSColor.edgeBottom], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            )
    }

    /// An opaque ground with the shadow of a card (it ends within the gap to the next one), for cards that paint their own.
    public func dsCardShadow(_ ground: some ShapeStyle, in shape: some Shape) -> some View { modifier(CardShadow(ground: ground, shape: shape)) }
}

private struct CardShadow<Ground: ShapeStyle, S: Shape>: ViewModifier {
    let ground: Ground
    let shape: S
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        content.background(ground.shadow(.drop(color: .black.opacity(isDark ? 0.6 : 0.1), radius: 5, y: 2)), in: shape)
    }
}
