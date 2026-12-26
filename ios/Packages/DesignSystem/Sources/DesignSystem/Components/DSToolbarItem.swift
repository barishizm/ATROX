import SwiftUI

/// A bar button of the glass family. The system draws the glass, so it keeps its size, its spacing and the morph between
/// screens; the family only gives it the colour: filled for the action that finishes the screen, a thin tint for the rest.
public struct DSToolbarItem<Content: View>: ToolbarContent {
    public enum Role: Sendable {
        case primary, tinted
    }

    private let placement: ToolbarItemPlacement
    private let role: Role
    private let content: Content

    public init(placement: ToolbarItemPlacement = .automatic, role: Role = .tinted, @ViewBuilder content: () -> Content) {
        self.placement = placement
        self.role = role
        self.content = content()
    }

    public var body: some ToolbarContent {
        ToolbarItem(placement: placement) {
            content
                .menuStyle(.button)
                .buttonStyle(BarGlass(isPrimary: role == .primary))
        }
    }
}

/// The system's prominent glass paints its label white; the thin tint needs the words in the colour of the family.
private struct BarGlass: PrimitiveButtonStyle {
    let isPrimary: Bool

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.foregroundStyle(isPrimary ? DSColor.onAccent : DSColor.onGlass)
        }
        .buttonStyle(.glassProminent)
        .tint(isPrimary ? DSColor.accentFill : DSColor.glassTint)
    }
}
