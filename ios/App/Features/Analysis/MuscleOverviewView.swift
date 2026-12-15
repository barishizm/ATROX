import DataKit
import DesignSystem
import SwiftUI

/// The Muscles section of the Analysis tab. The figure fills the width with every scored muscle in its level colour,
/// and is the only selector: tapping a muscle focuses it and shows its figures underneath, with one link to its page.
/// A level key follows, then every muscle as data, grouped by body part.
struct MuscleOverviewView: View {
    let model: MuscleAnalysisModel
    /// Weigh-ins and profile for the body block; nil while it loads.
    var bodyModel: ProfileModel?
    var onIdealPath: () -> Void = {}
    @Environment(\.locale) private var locale
    @State private var selected: Muscle?
    @ScaledMetric(relativeTo: .callout) private var keyColumn: CGFloat = 104

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            figureSection
            if model.mode == .score, let reason = model.unavailable { notice(reason) }
            legend
            focusLine
            if let bodyModel { BodyOverviewSection(model: bodyModel, onIdealPath: onIdealPath) }
            musclesSection
        }
    }

    // MARK: Figure

    private var figureSection: some View {
        VStack(spacing: Spacing.md) {
            TextTabs(items: MuscleAnalysisModel.Mode.allCases, selection: modeBinding, title: modeTitle) { "muscle-mode-\($0.rawValue)" }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("muscle-mode-picker")
            figure
                .frame(maxWidth: .infinity, maxHeight: 560)
            if let selected, let row = model.row(for: selected) {
                Card { selection(row) }.transition(.opacity)
            }
        }
        .accessibilityIdentifier("muscle-map")
    }

    @ViewBuilder private var figure: some View {
        let pick: (Muscle) -> Void = { muscle in
            Haptics.play(.light)
            withAnimation(.snappy) { selected = selected == muscle ? nil : muscle }
        }
        switch model.mode {
        case .score: AnatomyFigureView(levels: model.levels, selected: selected, onSelect: pick)
        case .load: AnatomyFigureView(intensities: model.intensities, selected: selected, onSelect: pick)
        }
    }

    private var modeBinding: Binding<MuscleAnalysisModel.Mode> {
        Binding(get: { model.mode }, set: { model.mode = $0 })
    }

    private func modeTitle(_ mode: MuscleAnalysisModel.Mode) -> LocalizedStringKey {
        mode == .score ? "muscles.mode.score" : "muscles.mode.load"
    }

    /// The picked muscle: name and group, its figure and change, and the one way into its page.
    private func selection(_ row: MuscleAnalysisModel.Row) -> some View {
        NavigationLink(value: AnalysisRoute.muscle(row.muscle.rawValue)) {
            HStack(alignment: .center, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: row.muscle.localizedName(locale: locale)).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    HStack(spacing: Spacing.sm) {
                        Text("analysis.selection.sets \(MuscleFormat.sets(row.sets, locale: locale))")
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        if row.isWeak {
                            Text("muscles.weak").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.warning)
                        }
                    }
                }
                Spacer(minLength: Spacing.sm)
                VStack(alignment: .trailing, spacing: Spacing.xxs) {
                    Text(verbatim: row.score.map { "\(Int($0.rounded()))" } ?? "—")
                        .font(DSFont.numericLarge).foregroundStyle(row.score == nil ? DSColor.textTertiary : DSColor.textPrimary)
                        .contentTransition(.numericText())
                    if row.score == nil {
                        Text("muscles.noScore").font(DSFont.caption).foregroundStyle(DSColor.textTertiary)
                    } else {
                        ChangeLabel(change: row.change)
                    }
                }
                Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("analysis.muscle.open"))
        .accessibilityIdentifier("muscle-selection")
    }

    /// What the colours mean: the level key in strength mode, the ramp in load mode, and that the figure can be tapped.
    private var legend: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            switch model.mode {
            case .score: levelKey
            case .load: if hasData { scale }
            }
            Text(legendText).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("muscle-legend")
    }

    /// "Not scored" (the figure's own grey) and the six levels, each beside its colour.
    private var levelKey: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: keyColumn), spacing: Spacing.sm, alignment: .leading)], alignment: .leading, spacing: Spacing.sm) {
            // The figure's own untinted grey.
            keyItem(color: Color(white: 0.8), outlined: true) { Text("muscles.legend.unscored") }
            ForEach(ScoreLevel.allCases, id: \.self) { level in
                keyItem(color: DSColor.level(level), outlined: false) { Text(verbatim: level.localizedName(locale: locale)) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func keyItem(color: Color, outlined: Bool, @ViewBuilder label: () -> Text) -> some View {
        HStack(spacing: Spacing.sm) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(color)
                .overlay { if outlined { RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(DSColor.separator) } }
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            label().font(DSFont.callout).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private var hasData: Bool { model.mode == .score ? model.hasScores : model.hasLoad }

    /// The colour ramp of the map with its two ends named.
    private var scale: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            LinearGradient(
                colors: [0, 0.25, 0.5, 0.75, 1].map { DSColor.surfaceOverlay.mix(with: DSColor.accent, by: 0.2 + 0.8 * $0) },
                startPoint: .leading, endPoint: .trailing
            )
            .frame(height: 6)
            .clipShape(Capsule())
            .accessibilityHidden(true)
            HStack {
                Text(model.mode == .score ? "analysis.legend.lower" : "analysis.legend.fewer")
                Spacer()
                Text(model.mode == .score ? "analysis.legend.higher" : "analysis.legend.more")
            }
            .font(DSFont.caption).foregroundStyle(DSColor.textTertiary)
        }
        .accessibilityHidden(true)
    }

    private var legendText: LocalizedStringKey {
        switch model.mode {
        case .score: model.hasScores ? "analysis.map.hint" : "muscles.empty.score"
        case .load: model.hasLoad ? "analysis.map.hint" : "muscles.empty.load"
        }
    }

    /// Without a body weight the note leads straight to the form that fixes it.
    @ViewBuilder
    private func notice(_ reason: ScoreUnavailable) -> some View {
        if reason == .noBodyweight {
            NavigationLink(value: AnalysisRoute.addMeasurement) { DashedNotice(message: unavailableMessage(reason)) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("muscle-notice-weight")
        } else {
            DashedNotice(message: unavailableMessage(reason))
        }
    }

    private func unavailableMessage(_ reason: ScoreUnavailable) -> LocalizedStringKey {
        switch reason {
        case .noBodyweight: "muscles.unavailable.weight"
        case .noProfile: "muscles.unavailable.profile"
        case .noModel: "score.unavailable.model"
        }
    }

    // MARK: Focus

    /// One sentence on what needs attention: the weakest muscles (strength view) or how many went untrained (load view).
    @ViewBuilder
    private var focusLine: some View {
        let rows = model.rows
        switch model.mode {
        case .score:
            let weak = rows.filter(\.isWeak).map { $0.muscle.localizedName(locale: locale) }
            if !weak.isEmpty {
                focus(icon: "arrow.down.right", tint: DSColor.warning, text: Text("analysis.focus.weak \(weak.formatted(.list(type: .and).locale(locale)))"))
            }
        case .load:
            let untrained = rows.filter { $0.sets == 0 }.count
            if model.hasLoad, untrained > 0 {
                focus(icon: "moon.zzz", tint: DSColor.textSecondary, text: Text("analysis.focus.untrained \(untrained) \(rows.count)"))
            }
        }
    }

    private func focus(icon: String, tint: Color, text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: icon).font(DSFont.callout.weight(.semibold)).foregroundStyle(tint).accessibilityHidden(true)
            text.font(DSFont.callout).foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Spacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("muscle-focus")
    }

    // MARK: All muscles

    private var musclesSection: some View {
        let groups = model.groups
        let peakSets = model.rows.map(\.sets).max() ?? 0
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("analysis.groups.title")
                .padding(.horizontal, Spacing.xs)
            Card {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                        if index > 0 { Divider().overlay(DSColor.separator) }
                        MuscleGroupBlock(group: group, mode: model.mode, peakSets: peakSets)
                    }
                }
            }
            .accessibilityIdentifier("muscle-groups")
        }
    }
}

/// One body part as data: its muscles with a meter and a figure each. A part with a single muscle is that one line;
/// a larger part gets a quiet heading with how many muscles are scored (strength) or its summed sets (load).
private struct MuscleGroupBlock: View {
    let group: MuscleAnalysisModel.BodyGroup
    let mode: MuscleAnalysisModel.Mode
    let peakSets: Double
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if group.members.count > 1 {
                HStack(alignment: .firstTextBaseline) {
                    Text(LocalizedStringKey.dynamic("progress.bucket.\(group.bucket.rawValue)"))
                        .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Spacing.sm)
                    Group {
                        switch mode {
                        case .score: Text("analysis.group.scored \(group.scoredCount) \(group.members.count)")
                        case .load: Text("analysis.selection.sets \(MuscleFormat.sets(group.sets, locale: locale))")
                        }
                    }
                    .font(DSFont.caption).foregroundStyle(DSColor.textTertiary)
                }
            }
            ForEach(group.members) { row in line(row) }
        }
        .accessibilityIdentifier("muscle-group-\(group.bucket.rawValue)")
    }

    private func line(_ row: MuscleAnalysisModel.Row) -> some View {
        let hasValue = mode == .score ? row.score != nil : row.sets > 0
        let weak = row.isWeak && mode == .score
        return HStack(spacing: Spacing.sm) {
            Text(verbatim: row.muscle.localizedName(locale: locale)).font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
                .lineLimit(1)
            if weak {
                Circle().fill(DSColor.warning).frame(width: 6, height: 6).accessibilityHidden(true)
            }
            Spacer(minLength: Spacing.sm)
            MeterBar(fraction: fraction(row), tint: weak ? DSColor.warning : DSColor.accent, height: 4).frame(width: 72)
                .accessibilityHidden(true)
            Text(verbatim: valueText(row))
                .font(DSFont.numericSmall).foregroundStyle(hasValue ? DSColor.textPrimary : DSColor.textTertiary)
                .contentTransition(.numericText())
                .frame(minWidth: 32, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(weak ? "muscles.weak" : ""))
        .accessibilityIdentifier("muscle-row-\(row.muscle.rawValue)")
    }

    private func valueText(_ row: MuscleAnalysisModel.Row) -> String {
        switch mode {
        case .score: row.score.map { "\(Int($0.rounded()))" } ?? "—"
        case .load: MuscleFormat.sets(row.sets, locale: locale)
        }
    }

    private func fraction(_ row: MuscleAnalysisModel.Row) -> Double {
        switch mode {
        case .score: (row.score ?? 0) / 100
        case .load: peakSets > 0 ? row.sets / peakSets : 0
        }
    }
}
