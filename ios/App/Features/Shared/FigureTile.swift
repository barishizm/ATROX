import DesignSystem
import SwiftUI

/// A figure and its company: what it is, the value, and at the foot a small picture or the words that place it. Tiles stand in
/// pairs (`TilePair`), equally wide and equally tall.
struct FigureTile<Company: View>: View {
    let title: LocalizedStringKey
    var symbol: String?
    /// Brass, where the figure was earned.
    var symbolTint = DSColor.highlight
    let value: String
    var unit: Text?
    /// It opens something.
    var showsChevron = true
    @ViewBuilder let company: () -> Company
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.xs) {
                if let symbol { Image(systemName: symbol).foregroundStyle(symbolTint).accessibilityHidden(true) }
                Text(title).foregroundStyle(DSColor.textSecondary).lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if showsChevron { ProfileChevron() }
            }
            .font(DSFont.footnote.weight(.semibold))
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                FigureText(value, font: DSFont.numericLarge, unitFont: DSFont.headline)
                    .foregroundStyle(DSColor.textPrimary).contentTransition(.numericText())
                unit?.font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.top, Spacing.xs)
            Spacer(minLength: Spacing.sm)
            company().frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dsSurface(shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

/// What a tile's figure belongs to, in two lines: "Bench Press", "28 Dec".
struct TileWords: View {
    let title: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: title).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
            Text(verbatim: note).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .lineLimit(1).minimumScaleFactor(0.85)
    }
}

/// Two tiles beside each other, as tall as the taller one; one below the other at the largest text. A single one takes the row.
struct TilePair<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        AdaptiveRow(spacing: Spacing.sm + 4, content: content).fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    /// A tile's picture: as tall as two lines of words in the tile beside it, and standing on the same line.
    func tilePicture() -> some View { modifier(TilePicture()) }
}

private struct TilePicture: ViewModifier {
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 38

    func body(content: Content) -> some View { content.frame(height: height, alignment: .bottom) }
}
