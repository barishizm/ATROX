import SwiftUI

struct DSButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    let kind: Kind
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dsGlassSurfaces) private var glass
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The largest text needs the room for its words.
    private var inset: CGFloat { typeSize.isAccessibilitySize ? Spacing.sm : Spacing.lg }

    func makeBody(configuration: Configuration) -> some View {
        let shape = DSButtonShape()
        if glass {
            configuration.label
                .font(DSFont.headline)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                .padding(.horizontal, inset)
                .foregroundStyle(kind == .primary ? DSColor.onAccent : Color.white)
                .glassEffect(
                    kind == .primary ? Glass.regular.tint(DSColor.accentFill).interactive() : Glass.regular.tint(dsGlassDim).interactive(),
                    in: shape
                )
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(shape)
        } else {
            plain(configuration, shape: shape)
        }
    }

    private func plain(_ configuration: Configuration, shape: DSButtonShape) -> some View {
        configuration.label
            .font(DSFont.headline)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: HitTarget.button)
            .padding(.horizontal, inset)
            .foregroundStyle(kind == .primary ? DSColor.onAccent : DSColor.textPrimary)
            .modifier(ButtonGround(isPrimary: kind == .primary, shape: shape))
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .dsAnimation(DSMotion.press, value: configuration.isPressed)
            .contentShape(shape)
    }
}

private struct ButtonGround: ViewModifier {
    let isPrimary: Bool
    let shape: DSButtonShape

    func body(content: Content) -> some View {
        if isPrimary { content.dsAccentSurface(shape) } else { content.dsSurface(shape) }
    }
}

private struct ButtonLabel: View {
    let title: Text
    let systemImage: String?
    var icon: Image?
    let isLoading: Bool

    var body: some View {
        HStack(spacing: Spacing.sm) {
            if isLoading {
                LogoSpinner(size: 20)
            } else if let icon {
                icon.resizable().scaledToFit().frame(width: 20, height: 20).accessibilityHidden(true)
            } else if let systemImage {
                Image(systemName: systemImage).accessibilityHidden(true)
            }
            title
        }
    }
}

/// Main call-to-action: filled with the single accent color. One per screen section.
public struct PrimaryButton: View {
    private let title: Text
    private let systemImage: String?
    private let isLoading: Bool
    private let action: @MainActor () -> Void

    public init(
        _ title: LocalizedStringKey,
        systemImage: String? = nil,
        isLoading: Bool = false,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.action = action
    }

    public var body: some View {
        Button {
            Haptics.play(.medium)
            action()
        } label: {
            ButtonLabel(title: title, systemImage: systemImage, isLoading: isLoading)
        }
        .buttonStyle(DSButtonStyle(kind: .primary))
        .disabled(isLoading)
    }
}

/// Secondary action: neutral raised surface with a hairline border.
public struct SecondaryButton: View {
    private let title: Text
    private let systemImage: String?
    private let icon: Image?
    private let isLoading: Bool
    private let action: @MainActor () -> Void

    public init(
        _ title: LocalizedStringKey,
        systemImage: String? = nil,
        isLoading: Bool = false,
        action: @escaping @MainActor () -> Void
    ) {
        self.init(title: Text(title), systemImage: systemImage, isLoading: isLoading, action: action)
    }

    /// With a custom (e.g. brand) icon instead of an SF Symbol; the icon is drawn as-is, not tinted.
    public init(
        _ title: LocalizedStringKey,
        icon: Image,
        isLoading: Bool = false,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = Text(title)
        self.systemImage = nil
        self.icon = icon
        self.isLoading = isLoading
        self.action = action
    }

    public init(
        title: Text,
        systemImage: String?,
        isLoading: Bool = false,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.icon = nil
        self.isLoading = isLoading
        self.action = action
    }

    public var body: some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            ButtonLabel(title: title, systemImage: systemImage, icon: icon, isLoading: isLoading)
        }
        .buttonStyle(DSButtonStyle(kind: .secondary))
        .disabled(isLoading)
    }
}

#Preview("Dark") { ButtonsDemo().dsPreview(.dark) }
#Preview("Light") { ButtonsDemo().dsPreview(.light) }
#Preview("Large type") { ButtonsDemo().dsPreview(.dark, type: .accessibility3) }

private struct ButtonsDemo: View {
    var body: some View {
        VStack(spacing: Spacing.md) {
            PrimaryButton("Antrenmanı Başlat", systemImage: "play.fill") {}
            PrimaryButton("Kaydediliyor", isLoading: true) {}
            SecondaryButton("Şablon Seç", systemImage: "list.bullet") {}
            PrimaryButton("Devre dışı") {}.disabled(true)
        }
    }
}
