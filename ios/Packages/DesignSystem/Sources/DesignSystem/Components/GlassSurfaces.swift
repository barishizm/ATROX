import SwiftUI

// Liquid Glass belongs to what is pressed, never to a card, a row or a page (docs/DESIGN.md, Buttons). One family: the main
// action is `.primary`, filled with the action colour; everything else is the same colour as a thin tint.

/// How a button of the family looks: what it does and how much room it takes.
public struct DSGlassButtonStyle: PrimitiveButtonStyle {
    public enum Role: Sendable {
        /// The one thing to do next on a screen: the system's prominent glass, filled.
        case primary
        /// Every other action.
        case tinted
        /// Ends or deletes something.
        case destructive
    }

    public enum Size: Sendable {
        /// A whole line, `HitTarget.button` high.
        case full
        /// As wide as its words, 44 pt high.
        case compact
        /// A symbol alone in a circle.
        case icon
    }

    private let role: Role
    private let size: Size

    public init(_ role: Role, size: Size = .full) {
        self.role = role
        self.size = size
    }

    private var border: ButtonBorderShape {
        switch size {
        case .full: .roundedRectangle(radius: Radius.button)
        case .compact: .roundedRectangle(radius: HitTarget.minimum * DSButtonShape.cornerRatio)
        case .icon: .circle
        }
    }

    public func makeBody(configuration: Configuration) -> some View {
        if role == .primary {
            Button(role: configuration.role, action: configuration.trigger) {
                configuration.label.modifier(GlassLabel(size: size, systemInset: true)).foregroundStyle(DSColor.onAccent)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(border)
            .controlSize(.regular)
            .tint(DSColor.accentFill)
        } else {
            Button(role: configuration.role, action: configuration.trigger) { configuration.label }
                .buttonStyle(TintedGlass(isDestructive: role == .destructive, size: size))
        }
    }
}

extension PrimitiveButtonStyle where Self == DSGlassButtonStyle {
    /// `.buttonStyle(.dsGlass(.primary))`; see `DSGlassButtonStyle`.
    public static func dsGlass(_ role: DSGlassButtonStyle.Role, size: DSGlassButtonStyle.Size = .full) -> DSGlassButtonStyle {
        DSGlassButtonStyle(role, size: size)
    }
}

private struct TintedGlass: ButtonStyle {
    let isDestructive: Bool
    let size: DSGlassButtonStyle.Size
    @Environment(\.isEnabled) private var isEnabled

    private var tint: Color { isDestructive ? DSColor.glassTintError : DSColor.glassTint }

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .modifier(GlassLabel(size: size, systemInset: false))
            .foregroundStyle(isDestructive ? DSColor.error : DSColor.onGlass)
        Group {
            if size == .icon {
                label.dsControlGlass(Circle(), tint: tint)
            } else {
                label.dsControlGlass(DSButtonShape(), tint: tint)
            }
        }
        .opacity(isEnabled ? 1 : 0.45)
    }
}

/// Type and room of the words, the same for both looks. The system's prominent style adds an inset of its own.
private struct GlassLabel: ViewModifier {
    /// What `.glassProminent` puts around a label at the regular control size.
    static let system = EdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12)

    let size: DSGlassButtonStyle.Size
    let systemInset: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var font: Font {
        switch size {
        case .full: DSFont.headline
        case .compact: DSFont.subheadline.weight(.semibold)
        case .icon: DSFont.icon(.regular)
        }
    }

    func body(content: Content) -> some View {
        let height = size == .full ? HitTarget.button : HitTarget.minimum
        // The largest text needs the room for its words.
        let side: CGFloat = size == .icon ? 0 : (size == .full && !typeSize.isAccessibilitySize ? Spacing.lg : Spacing.md)
        let inset = systemInset ? Self.system : EdgeInsets()
        content
            .font(font)
            .multilineTextAlignment(.center)
            .padding(.vertical, typeSize.isAccessibilitySize && size != .icon ? Spacing.sm : 0)
            .padding(.horizontal, max(side - inset.leading, 0))
            .frame(
                minWidth: size == .icon ? height - inset.leading - inset.trailing : nil,
                maxWidth: size == .full ? .infinity : nil,
                minHeight: height - inset.top - inset.bottom
            )
    }
}

extension View {
    /// The tinted glass itself, for a control that draws its own label (a menu, a round counter). Never for a card.
    public func dsControlGlass(_ shape: some Shape, tint: Color = DSColor.glassTint) -> some View {
        glassEffect(.regular.tint(tint).interactive(), in: shape).contentShape(shape)
    }
}

extension View {
    /// One of a few choices, or a small round control over a picture: the thin tint at rest, the full colour when chosen.
    /// It draws the glass and the colour of the words; the button around it stays `.plain`, the glass answers the finger.
    public func dsGlassChip(isOn: Bool, in shape: some Shape = DSButtonShape()) -> some View {
        foregroundStyle(isOn ? DSColor.onAccent : DSColor.onGlass)
            .dsControlGlass(shape, tint: isOn ? DSColor.accentFill : DSColor.glassTint)
    }
}
