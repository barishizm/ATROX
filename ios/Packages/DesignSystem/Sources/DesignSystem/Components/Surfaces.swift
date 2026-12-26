import SwiftUI

// The app's material: dark graphite lit from above. The upper edge catches light, the lower one sinks into the ground, so a
// card has a body without a shadow or an outline.

extension DSColor {
    /// The lit upper part of a card.
    public static let surfaceTop = pair(\.surfaceTop)
    static let edgeTop = pair(\.edgeTop)
    static let edgeBottom = pair(\.edgeBottom)
}

extension View {
    /// Ground of every card and of chips that lie in the content.
    public func dsSurface<S: InsettableShape>(_ shape: S) -> some View {
        background(LinearGradient(colors: [DSColor.surfaceTop, DSColor.surface], startPoint: .top, endPoint: .bottom), in: shape)
            .overlay(
                shape.strokeBorder(LinearGradient(colors: [DSColor.edgeTop, DSColor.edgeBottom], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            )
    }
}
