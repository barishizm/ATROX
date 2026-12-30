import DataKit
import DesignSystem
import SwiftUI

/// The number a view of the muscles leads with. What it is and what it did stand on one line, the number and its picture below.
/// Strength and recovery fill the same height, so the figure under them stays where it is when they change places.
struct MuscleHeadline<Note: View, Figure: View, Picture: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let note: () -> Note
    @ViewBuilder let figure: () -> Figure
    @ViewBuilder let picture: () -> Picture
    @ScaledMetric(relativeTo: .largeTitle) private var pictureHeight: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(title).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary).lineLimit(1)
                Spacer(minLength: Spacing.sm)
                note()
            }
            HStack(spacing: Spacing.lg) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm + 4) { figure() }.lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
                Spacer(minLength: 0)
                // The largest text needs the width for the number.
                if !typeSize.isAccessibilitySize { picture().frame(maxWidth: 168).frame(height: pictureHeight) }
            }
        }
    }
}

/// The key to the figure's colours, and how many muscles have reached which one.
struct MuscleLevelCard: View {
    let levels: [Muscle: ScoreLevel]
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let counts = Self.counts(levels)
        AnalysisCard("analysis.levels.title", identifier: "muscle-legend") {
            Text("analysis.group.scored \(levels.count) \(Muscle.allCases.count)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        } content: {
            MiniShares(
                ScoreLevel.allCases.map { .init(Double(counts[$0] ?? 0), tint: DSColor.levelFill($0)) },
                rest: Double(Muscle.allCases.count - levels.count)
            )
            LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.sm) {
                ForEach(ScoreLevel.allCases, id: \.self) { level in item(level, count: counts[level] ?? 0) }
            }
            if levels.isEmpty {
                Text("muscles.empty.score").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Spacing.sm, alignment: .leading), count: typeSize.isAccessibilitySize ? 1 : 3)
    }

    private func item(_ level: ScoreLevel, count: Int) -> some View {
        HStack(spacing: Spacing.xs) {
            Circle().fill(DSColor.levelFill(level)).frame(width: 10, height: 10).accessibilityHidden(true)
            Text(verbatim: level.localizedName(locale: locale)).foregroundStyle(count > 0 ? DSColor.textPrimary : DSColor.textSecondary)
            if count > 0 { Text(verbatim: "\(count)").fontWeight(.semibold).foregroundStyle(DSColor.textPrimary).monospacedDigit() }
        }
        .font(DSFont.footnote).lineLimit(1).minimumScaleFactor(0.75)
        .accessibilityElement(children: .combine)
    }

    static func counts(_ levels: [Muscle: ScoreLevel]) -> [ScoreLevel: Int] {
        Dictionary(levels.values.map { ($0, 1) }, uniquingKeysWith: +)
    }
}
