import SwiftUI

/// A bar button of the glass family. The system draws the glass, so it keeps its size, its spacing and the morph between
/// screens; only the action that finishes the screen is filled.
public struct DSToolbarItem<Content: View>: ToolbarContent {
    public enum Role: Sendable {
        case primary, clear
    }

    private let placement: ToolbarItemPlacement
    private let role: Role
    private let content: Content

    public init(placement: ToolbarItemPlacement = .automatic, role: Role = .clear, @ViewBuilder content: () -> Content) {
        self.placement = placement
        self.role = role
        self.content = content()
    }

    public var body: some ToolbarContent {
        ToolbarItem(placement: placement) {
            if role == .primary {
                content.buttonStyle(BarFill())
            } else {
                content.tint(DSColor.onGlass)
            }
        }
    }
}

/// The filled action. The system paints the label of its prominent glass white, which is lost on a white fill.
private struct BarFill: PrimitiveButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.foregroundStyle(isEnabled ? DSColor.onAccent : DSColor.textTertiary)
        }
        .buttonStyle(.glassProminent)
        .tint(DSColor.accentFill)
    }
}
