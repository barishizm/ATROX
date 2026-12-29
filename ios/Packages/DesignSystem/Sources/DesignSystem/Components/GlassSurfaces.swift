import SwiftUI

// Liquid Glass belongs to what is pressed, never to a card, a row or a page (docs/DESIGN.md, Buttons). One family: the main
// action is `.primary`, plain white (ink on a light page); everything else is clear glass with no colour behind it.

/// How a button of the family looks: what it does and how much room it takes.
public struct DSGlassButtonStyle: PrimitiveButtonStyle {
    public enum Role: Sendable {
        /// The one thing to do next on a screen: the system's prominent glass, filled.
        case primary
        /// Every other action.
        case clear
        /// Ends or deletes something.
        case destructive
    }

    public enum Size: Sendable {
        /// A whole line, `HitTarget.button` high.
        case full
        /// Shares its line with another button: as high as `full`, with less room beside the words.
        case half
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
        case .full, .half: .roundedRectangle(radius: Radius.button)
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
            .modifier(PrimaryLift(size: size))
        } else {
            Button(role: configuration.role, action: configuration.trigger) { configuration.label }
                .buttonStyle(ClearGlass(isDestructive: role == .destructive, size: size))
        }
    }
}

extension PrimitiveButtonStyle where Self == DSGlassButtonStyle {
    /// `.buttonStyle(.dsGlass(.primary))`; see `DSGlassButtonStyle`.
    public static func dsGlass(_ role: DSGlassButtonStyle.Role, size: DSGlassButtonStyle.Size = .full) -> DSGlassButtonStyle {
        DSGlassButtonStyle(role, size: size)
    }
}

private struct PrimaryLift: ViewModifier {
    let size: DSGlassButtonStyle.Size
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        if size == .icon { content.dsLift(Circle(), isOn: isEnabled) } else { content.dsLift(DSButtonShape(), isOn: isEnabled) }
    }
}

private struct ClearGlass: ButtonStyle {
    let isDestructive: Bool
    let size: DSGlassButtonStyle.Size
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .modifier(GlassLabel(size: size, systemInset: false))
            .foregroundStyle(isDestructive ? DSColor.error : DSColor.onGlass)
        Group {
            if size == .icon {
                label.dsControlGlass(Circle())
            } else {
                label.dsControlGlass(DSButtonShape())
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
        case .full, .half: DSFont.headline
        case .compact: DSFont.subheadline.weight(.semibold)
        case .icon: DSFont.icon(.regular)
        }
    }

    func body(content: Content) -> some View {
        let fillsLine = size == .full || size == .half
        let height = fillsLine ? HitTarget.button : HitTarget.minimum
        // The largest text needs the room for its words.
        let side: CGFloat = switch size {
        case .icon: 0
        case .half: Spacing.sm + 4
        case .full: typeSize.isAccessibilitySize ? Spacing.md : Spacing.lg
        case .compact: Spacing.md
        }
        let inset = systemInset ? Self.system : EdgeInsets()
        content
            .font(font)
            // The circle keeps its size, so the symbol stops growing where it would touch the edge.
            .dynamicTypeSize(...(size == .icon ? DynamicTypeSize.xxLarge : .accessibility5))
            .multilineTextAlignment(.center)
            .padding(.vertical, typeSize.isAccessibilitySize && size != .icon ? Spacing.sm : 0)
            .padding(.horizontal, max(side - inset.leading, 0))
            .frame(
                minWidth: size == .icon ? height - inset.leading - inset.trailing : nil,
                maxWidth: fillsLine ? .infinity : nil,
                minHeight: height - inset.top - inset.bottom
            )
    }
}

extension View {
    /// The clear glass itself, for a control that draws its own label (a menu, a round counter). Never for a card.
    /// - Parameter lifts: false for glass that lies in another control, such as the thumb of a switch.
    public func dsControlGlass(_ shape: some Shape, lifts: Bool = true) -> some View {
        glassEffect(.regular.interactive(), in: shape).contentShape(shape).dsLift(shape, isOn: lifts)
    }

    /// The soft shadow that lifts a button off what it lies on. Part of every button of the family.
    public func dsLift(_ shape: some Shape, isOn: Bool = true) -> some View {
        background { if isOn { ButtonShadow(shape: shape) } }
    }

    /// One of a few choices, or a small round control over a picture: clear glass at rest, the full white when chosen.
    /// It draws the glass and the colour of the words; the button around it stays `.plain`, the glass answers the finger.
    /// - Parameter lifts: false where the chips stand closer than 8 pt: the shadow of one would lie on the next.
    public func dsGlassChip(isOn: Bool, in shape: some Shape = DSButtonShape(), lifts: Bool = true) -> some View {
        foregroundStyle(isOn ? DSColor.onAccent : DSColor.onGlass)
            .glassEffect(.regular.tint(isOn ? DSColor.accentFill : nil).interactive(), in: shape)
            .contentShape(shape)
            .dsLift(shape, isOn: lifts)
    }
}

/// Ends within 8 pt, the smallest gap between two controls: a longer one would lie on the neighbour.
///
/// Only what falls outside the shape: glass shows what is behind it, and a shadow under it would make it grey. (`.shadow` cannot do
/// this, and in a glass group it falls from the words instead of the glass.)
private struct ButtonShadow<S: Shape>: View {
    let shape: S
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        shape.fill(Color.black.opacity(isDark ? 0.95 : 0.22))
            .blur(radius: 3.5)
            .offset(y: 2)
            // Room for the blur, which the group would cut at the edge.
            .padding(16)
            .overlay { shape.padding(16).blendMode(.destinationOut) }
            .compositingGroup()
            .padding(-16)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension View {
    /// Around a row or grid of glass controls: the system draws neighbours in one pass. They stay apart, the gap is wider than this.
    public func dsGlassGroup() -> some View { GlassEffectContainer(spacing: Spacing.xxs) { self } }
}
