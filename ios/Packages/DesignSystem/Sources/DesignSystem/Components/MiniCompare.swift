import SwiftUI

/// Values under each other as bars that begin on one line: what each is, its bar, how much it is. The columns keep their share of the
/// width, so the bars of two cards begin at the same place.
public struct MiniCompare: View {
    public struct Row: Sendable, Equatable, Identifiable {
        public let label: String
        public let value: Double
        /// The value as it is written.
        public let text: String
        /// What the comparison is about has the full colour, what it is held against steps back.
        public let isMain: Bool

        public var id: String { label }

        public init(_ label: String, value: Double, text: String, isMain: Bool) {
            self.label = label
            self.value = value
            self.text = text
            self.isMain = isMain
        }
    }

    private let rows: [Row]
    private let whole: Double?
    private let tint: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter whole: what a full bar stands for; nil makes it the largest of the values.
    public init(_ rows: [Row], whole: Double? = nil, tint: Color = DSColor.textPrimary) {
        self.rows = rows
        self.whole = whole
        self.tint = tint
    }

    public var body: some View {
        let shares = Self.shares(rows.map(\.value), whole: whole)
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(Array(zip(rows, shares)), id: \.0.id) { row, share in
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            label(row)
                            value(row)
                            bar(row, share: share)
                        }
                    } else {
                        CompareColumns {
                            label(row)
                            bar(row, share: share)
                            value(row)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func label(_ row: Row) -> some View {
        Text(verbatim: row.label).font(DSFont.footnote).foregroundStyle(row.isMain ? DSColor.textPrimary : DSColor.textSecondary)
            .lineLimit(1).minimumScaleFactor(0.8)
    }

    private func value(_ row: Row) -> some View {
        Text(verbatim: row.text).font(DSFont.footnote.weight(.semibold)).monospacedDigit()
            .foregroundStyle(row.isMain ? DSColor.textPrimary : DSColor.textSecondary)
            .lineLimit(1).minimumScaleFactor(0.8)
    }

    private func bar(_ row: Row, share: Double) -> some View {
        GeometryReader { proxy in
            // Nothing keeps its place as a dot.
            Capsule().fill(share > 0 && row.isMain ? tint : tint.opacity(share > 0 ? 0.35 : 0.2))
                .frame(width: max(proxy.size.width * share, proxy.size.height))
        }
        .frame(height: Spacing.sm)
        .accessibilityHidden(true)
    }

    /// The length of each bar, 0…1. Less than nothing has no length.
    nonisolated static func shares(_ values: [Double], whole: Double?) -> [Double] {
        let full = whole ?? values.max() ?? 0
        return values.map { full > 0 ? min(max($0 / full, 0), 1) : 0 }
    }
}

/// Three columns in fixed shares of the width: the first a third, the last just wide enough for a number, the bar between them.
private struct CompareColumns: Layout {
    private static let shares: [CGFloat] = [0.32, 0.5, 0.18]
    private static let gap = Spacing.sm

    private func widths(in width: CGFloat) -> [CGFloat] {
        Self.shares.map { max(width - Self.gap * CGFloat(Self.shares.count - 1), 0) * $0 }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
        let heights = zip(subviews, widths(in: width)).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }
        return CGSize(width: width, height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (index, (view, width)) in zip(subviews, widths(in: bounds.width)).enumerated() {
            let isLast = index == Self.shares.count - 1
            view.place(
                at: CGPoint(x: isLast ? bounds.maxX : x, y: bounds.midY), anchor: isLast ? .trailing : .leading,
                proposal: ProposedViewSize(width: width, height: nil)
            )
            x += width + Self.gap
        }
    }
}

#Preview("Compare") {
    Card {
        MiniCompare([
            .init("Pulling", value: 49.5, text: "49.5", isMain: true), .init("Pushing", value: 87, text: "87", isMain: false),
            .init("Last 7 days", value: 0, text: "0", isMain: true)
        ])
    }
    .dsPreview(.dark)
}
