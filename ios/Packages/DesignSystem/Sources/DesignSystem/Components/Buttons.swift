import SwiftUI

private struct ButtonLabel: View {
    let title: Text
    let systemImage: String?
    var icon: Image?
    let isLoading: Bool

    var body: some View {
        HStack(spacing: Spacing.sm) {
            if isLoading {
                BallsTriangle(size: 20)
            } else if let icon {
                icon.resizable().scaledToFit().frame(width: 20, height: 20).accessibilityHidden(true)
            } else if let systemImage {
                Image(systemName: systemImage).accessibilityHidden(true)
            }
            title
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Main call-to-action: glass filled with the action colour. One per screen section.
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
        .buttonStyle(.dsGlass(.primary))
        .disabled(isLoading)
    }
}

/// Any other action: the same glass with a thin tint.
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
        .buttonStyle(.dsGlass(.clear))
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
