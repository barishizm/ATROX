import DesignSystem
import SwiftUI

extension View {
    /// A thin rim of light along `shape`, brightest across the middle and fading towards both ends (the composer's edge).
    func lightRim<S: InsettableShape>(_ shape: S) -> some View {
        overlay {
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: DSColor.textPrimary.opacity(0.1), location: 0),
                        .init(color: DSColor.textPrimary.opacity(0.45), location: 0.5),
                        .init(color: DSColor.textPrimary.opacity(0.1), location: 1),
                    ],
                    startPoint: .leading, endPoint: .trailing
                ),
                lineWidth: 1
            )
        }
    }

    /// Flat, minimal panel for the coach's inline notices: a solid raised surface with a hairline edge.
    func coachPanel<S: InsettableShape>(_ shape: S) -> some View {
        background(shape.fill(DSColor.surfaceRaised)).overlay(shape.strokeBorder(DSColor.separator, lineWidth: 0.5))
    }

    func coachPanel() -> some View {
        coachPanel(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}
