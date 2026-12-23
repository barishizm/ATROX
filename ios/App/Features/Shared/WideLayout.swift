import DesignSystem
import SwiftUI

// The open iPhone Duo (and any window as wide): the tabs stand at the side, pages keep a width that can be read, and the
// pages people use most show two things next to each other.

extension EnvironmentValues {
    var isWide: Bool { horizontalSizeClass == .regular }
}

extension View {
    /// Keeps the page's content in a column on wide windows. The page itself still fills the window, so it scrolls from
    /// everywhere and its photograph reaches the edges.
    func readableWidth(_ limit: CGFloat = 680) -> some View { modifier(ReadableWidth(limit: limit)) }
}

private struct ReadableWidth: ViewModifier {
    let limit: CGFloat
    @Environment(\.isWide) private var isWide
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.horizontal, isWide ? max(0, (width - limit) / 2) : 0)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}

/// Darkens the sides of a picture that ends inside a wide window instead of at the edge of the screen.
struct ColumnEdges: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: .black, location: 0), .init(color: .black.opacity(0), location: 0.12),
                .init(color: .black.opacity(0), location: 0.8), .init(color: .black, location: 1),
            ],
            startPoint: .leading, endPoint: .trailing
        )
        .allowsHitTesting(false)
    }
}

/// Two parts of a page: below each other, and side by side on wide windows. The parts keep their state when the phone is
/// opened or closed.
struct PagePair<First: View, Second: View>: View {
    var spacing: CGFloat = Spacing.lg
    @ViewBuilder let first: () -> First
    @ViewBuilder let second: () -> Second
    @Environment(\.isWide) private var isWide

    var body: some View {
        let layout = isWide
            ? AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.lg)) : AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
        layout {
            VStack(alignment: .leading, spacing: spacing) { first() }.frame(maxWidth: isWide ? .infinity : nil)
            VStack(alignment: .leading, spacing: spacing) { second() }.frame(maxWidth: isWide ? .infinity : nil)
        }
    }
}

/// A page of the first setup: the question above its answer, and beside it where the window is wide but low (the open iPhone Duo),
/// so that what is touched never lies below the edge. The parts keep their state when the phone is opened or closed.
struct QuestionLayout<Question: View, Answer: View>: View {
    /// The room between the top of the page and its buttons.
    let height: CGFloat
    var spacing: CGFloat = Spacing.lg
    /// The width of the column when question and answer stand below each other.
    var column: CGFloat = 520
    @ViewBuilder let question: () -> Question
    @ViewBuilder let answer: () -> Answer
    @Environment(\.isWide) private var isWide

    static func isSplit(wide: Bool, height: CGFloat) -> Bool { wide && height < 640 }

    var body: some View {
        let split = Self.isSplit(wide: isWide, height: height)
        let layout = split
            ? AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.lg)) : AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
        layout {
            VStack(alignment: .leading, spacing: spacing) { question() }.frame(maxWidth: split ? .infinity : nil, alignment: .leading)
            VStack(alignment: .leading, spacing: spacing) { answer() }.frame(maxWidth: split ? .infinity : nil, alignment: .leading)
        }
        .frame(maxWidth: split ? 880 : column, alignment: .leading)
        .frame(maxWidth: .infinity, minHeight: height, alignment: split ? .center : .bottom)
    }
}

/// The app's frame: pages above the tab bar, or beside it on wide windows. One layout for both, so that no page is rebuilt when
/// the phone is opened. Expects two children: the pages and the bar.
struct ShellLayout: Layout {
    let isWide: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let pages = subviews.first else { return }
        let bar = subviews.count > 1 ? subviews[1] : nil
        if isWide {
            let width = bar?.sizeThatFits(ProposedViewSize(width: nil, height: bounds.height)).width ?? 0
            bar?.place(at: bounds.origin, proposal: ProposedViewSize(width: width, height: bounds.height))
            pages.place(
                at: CGPoint(x: bounds.minX + width, y: bounds.minY), proposal: ProposedViewSize(width: bounds.width - width, height: bounds.height)
            )
        } else {
            let height = bar?.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height ?? 0
            pages.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height - height))
            bar?.place(at: CGPoint(x: bounds.minX, y: bounds.maxY - height), proposal: ProposedViewSize(width: bounds.width, height: height))
        }
    }
}
