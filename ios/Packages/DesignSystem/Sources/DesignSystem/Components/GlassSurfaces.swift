import SwiftUI

private struct GlassSurfacesKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// When true, DesignSystem buttons, cards and selectable cards draw as Liquid Glass instead of opaque surfaces.
    /// Set it on a screen that sits over a photo or illustration (e.g. onboarding), never on plain app chrome.
    public var dsGlassSurfaces: Bool {
        get { self[GlassSurfacesKey.self] }
        set { self[GlassSurfacesKey.self] = newValue }
    }
}

extension View {
    /// Draws DesignSystem controls below as Liquid Glass; see `EnvironmentValues.dsGlassSurfaces`.
    public func dsGlassSurfaces(_ enabled: Bool = true) -> some View {
        environment(\.dsGlassSurfaces, enabled)
    }

    /// The surface of a custom control (a capsule switch, a chip): Liquid Glass where `dsGlassSurfaces` is on, else
    /// the flat look of the 2026-12-14 design: the `surface` fill and a hairline, no blur and no shadow.
    public func dsChromeSurface<S: InsettableShape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(ChromeSurface(shape: shape, interactive: interactive))
    }

    /// Fill of a custom control, with an optional tint for a selected or focused state: Liquid Glass where
    /// `dsGlassSurfaces` is on (over a photo), else the flat surface with a hairline.
    public func dsGlassFill(_ tint: Color? = nil, cornerRadius: CGFloat = Radius.md, interactive: Bool = false) -> some View {
        modifier(TintedSurface(tint: tint, shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), interactive: interactive))
    }
}

private struct TintedSurface: ViewModifier {
    let tint: Color?
    let shape: RoundedRectangle
    let interactive: Bool
    @Environment(\.dsGlassSurfaces) private var glass

    func body(content: Content) -> some View {
        if glass {
            let effect = Glass.regular.tint(tint ?? dsGlassDim)
            content.glassEffect(interactive ? effect.interactive() : effect, in: shape)
        } else {
            content
                .background { if let tint { shape.fill(tint) } }
                .background(DSColor.surface, in: shape)
                .overlay(shape.strokeBorder(tint ?? DSColor.separator.opacity(0.6), lineWidth: 1))
        }
    }
}

private struct ChromeSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool
    @Environment(\.dsGlassSurfaces) private var glass

    func body(content: Content) -> some View {
        if glass {
            content.glassEffect(interactive ? Glass.regular.tint(dsGlassDim).interactive() : Glass.regular.tint(dsGlassDim), in: shape)
        } else {
            content
                .background(DSColor.surface, in: shape)
                .overlay(shape.strokeBorder(DSColor.separator.opacity(0.6), lineWidth: 1))
        }
    }
}

/// The darker tint every glass surface over a photo gets, so text on it stays readable.
public let dsGlassDim = Color.black.opacity(0.4)
