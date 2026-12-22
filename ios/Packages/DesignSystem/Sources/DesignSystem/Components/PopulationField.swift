import SwiftUI

/// The strength score as what it is: one hundred people of your sex, age and body weight, one dot each, stacked into
/// the bell curve from the weakest (left) to the strongest. The dots you are stronger than are lit in the colour of
/// your level; you are the larger white dot after them. Without a score the crowd waits unlit.
public struct PopulationField: View {
    /// Dots per column, left to right. Symmetric, sums to 100.
    public nonisolated static let columns = [1, 1, 1, 2, 2, 3, 4, 5, 6, 7, 7, 7, 8, 7, 7, 7, 6, 5, 4, 3, 2, 2, 1, 1, 1]

    /// How many of the hundred stand behind the user: the score rounded, between 0 and 99 so that one dot is left.
    public nonisolated static func passed(_ score: Double) -> Int {
        min(Int(ScoreRing.clamped(score).rounded()), 99)
    }

    /// Column and row (0 at the bottom) of every dot, weakest first.
    nonisolated static let positions: [(column: Int, row: Int)] = columns.enumerated().flatMap { column, count in
        (0..<count).map { (column: column, row: $0) }
    }

    private let score: Double?
    @State private var shown: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    public init(score: Double?) { self.score = score.map(ScoreRing.clamped) }

    public var body: some View {
        ZStack {
            Dots(count: 100).fill(DSColor.surfaceOverlay)
            if let score {
                let user = Self.passed(score)
                Dots(count: shown).fill(DSColor.level(ScoreLevel(score: score)))
                Dots(first: user, count: Double(user + 1), scale: 0.46).fill(DSColor.textPrimary)
            }
        }
        .aspectRatio(CGFloat(Self.columns.count) / CGFloat(Self.columns.max() ?? 1), contentMode: .fit)
        .onAppear { update() }
        .onChange(of: score) { update() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("ds.scoreRing.a11yLabel", bundle: .module))
        .accessibilityValue(Text(verbatim: score.map { "\(Int($0.rounded())) / 100, \(ScoreLevel(score: $0).localizedName(locale: locale))" } ?? ""))
        .accessibilityHidden(score == nil)
    }

    private func update() {
        let target = score.map { Double(Self.passed($0)) } ?? 0
        if reduceMotion { shown = target } else { withAnimation(.easeOut(duration: 0.9)) { shown = target } }
    }
}

/// The dots from `first` up to `count` as one path; `count` animates, so the light runs through the crowd.
private struct Dots: Shape {
    var first = 0
    var count: Double
    /// Dot radius as a share of the grid pitch.
    var scale: CGFloat = 0.34

    var animatableData: Double {
        get { count }
        set { count = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let pitch = rect.width / CGFloat(PopulationField.columns.count)
        let radius = pitch * scale
        let end = min(max(Int(count.rounded()), first), PopulationField.positions.count)
        return Path { path in
            for position in PopulationField.positions[first..<end] {
                path.addEllipse(in: CGRect(
                    x: rect.minX + (CGFloat(position.column) + 0.5) * pitch - radius,
                    y: rect.maxY - (CGFloat(position.row) + 0.5) * pitch - radius,
                    width: radius * 2, height: radius * 2
                ))
            }
        }
    }
}

#Preview("Dark") { PopulationFieldDemo().dsPreview(.dark) }
#Preview("Light") { PopulationFieldDemo().dsPreview(.light) }

private struct PopulationFieldDemo: View {
    var body: some View {
        VStack(spacing: Spacing.lg) {
            ForEach([8.0, 41, 62, 97], id: \.self) { PopulationField(score: $0) }
        }
    }
}
