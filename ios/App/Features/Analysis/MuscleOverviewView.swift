import DataKit
import DesignSystem
import SwiftUI

/// The Muscles section of the Analysis tab. The body map is the only selector: tapping a muscle focuses it and shows
/// its figures underneath, with one link to its page. Below, every muscle is listed as data, grouped by body part,
/// so the whole picture reads at a glance without a button per region.
struct MuscleOverviewView: View {
    let model: MuscleAnalysisModel
    @Environment(\.locale) private var locale
    @State private var selected: Muscle?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            mapCard
            if model.mode == .score, let reason = model.unavailable { unavailableCard(reason) }
            focusLine
            musclesSection
        }
    }

    // MARK: Map

    private var mapCard: some View {
        Card {
            VStack(spacing: Spacing.sm) {
                TextTabs(items: MuscleAnalysisModel.Mode.allCases, selection: modeBinding, title: modeTitle) { "muscle-mode-\($0.rawValue)" }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("muscle-mode-picker")
                MuscleMapView(intensities: model.intensities, selected: selected) { muscle in
                    Haptics.play(.light)
                    withAnimation(.snappy) { selected = selected == muscle ? nil : muscle }
                }
                .frame(maxWidth: .infinity, maxHeight: 300)
                .padding(.bottom, Spacing.xs)
                Divider().overlay(DSColor.separator)
                if let selected, let row = model.row(for: selected) {
                    selection(row).transition(.opacity)
                } else {
                    legend.transition(.opacity)
                }
            }
        }
        .accessibilityIdentifier("muscle-map")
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
                    if let next = MuscleMapView.nextInSharedRegion(after: row.muscle, intensities: model.intensities) {
                        Text("analysis.selection.next \(next.localizedName(locale: locale))")
                            .font(DSFont.caption).foregroundStyle(DSColor.textTertiary)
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

    /// Before anything is picked: what the colours mean, and that the map can be tapped.
    private var legend: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if hasData { scale }
            Text(legendText).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Spacing.xxs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    private func unavailableCard(_ reason: ScoreUnavailable) -> some View {
        Card {
            HStack(alignment: .top, spacing: Spacing.sm) {
                Image(systemName: "info.circle").foregroundStyle(DSColor.accent).accessibilityHidden(true)
                Text(unavailableMessage(reason)).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
