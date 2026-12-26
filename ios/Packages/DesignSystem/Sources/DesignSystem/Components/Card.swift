import SwiftUI

/// Content container on the `surface` layer. Never glass: that is for controls.
public struct Card<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    public init(padding: CGFloat = Spacing.md, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .dsSurface(shape)
    }
}

#Preview("Dark") { CardDemo().dsPreview(.dark) }
#Preview("Light") { CardDemo().dsPreview(.light) }
#Preview("Large type") { CardDemo().dsPreview(.dark, type: .accessibility3) }

private struct CardDemo: View {
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Bench Press").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Text("Son set: 80 kg × 8").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
        }
    }
}
