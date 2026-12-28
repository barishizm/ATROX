import DataKit
import DesignSystem
import SwiftUI

/// The Muscles section of the Analysis tab: strength only. The overall score leads (it opens its curve under Progress),
/// then the figure fills the width with every scored muscle in its level colour. Tapping a muscle on it shows its
/// figures underneath, with one link to its page. A level key follows, the body block, every muscle grouped by body
/// part (each row opens the muscle's page), and last a quiet link to how the scores work.
struct MuscleOverviewView: View {
    let model: MuscleAnalysisModel
    /// Weigh-ins and profile for the body block; nil while it loads.
    var bodyModel: ProfileModel?
    var onOverall: () -> Void = {}
    var onIdealPath: () -> Void = {}
    var onHowItWorks: () -> Void = {}
    @Binding var lens: MuscleLens
    @Environment(\.locale) private var locale
    @State private var selected: Muscle?

    var body: some View {
        let now = Date()
        PagePair {
            if lens == .recovery { readyRow(now) } else if let overall = model.overall { overallRow(overall) }
            lensSwitch
            figureSection(now)
            if lens == .strength {
                if let reason = model.unavailable { notice(reason) }
                legend
                focusLine
            }
        } second: {
            if lens == .strength {
                if let bodyModel { BodyOverviewSection(model: bodyModel, onIdealPath: onIdealPath) }
                musclesSection
                howItWorksLink
            } else {
                RecoverySection(report: model.recovery, now: now)
            }
        }
    }

    // MARK: Lens

    private var lensSwitch: some View {
        HStack(spacing: Spacing.sm) {
            ForEach(MuscleLens.allCases) { item in
                Button {
                    guard lens != item else { return }
                    Haptics.play(.selection)
                    withMotion(DSMotion.move) {
                        lens = item
                        selected = nil
                    }
                } label: {
                    Text(item.titleKey).font(DSFont.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, Spacing.md)
                        .frame(minHeight: HitTarget.minimum)
                        .dsGlassChip(isOn: lens == item)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(lens == item ? .isSelected : [])
                .accessibilityIdentifier("muscle-lens-\(item.rawValue)")
            }
        }
        .dsGlassGroup()
    }

    /// How many muscles could be trained now, in the place of the score.
    private func readyRow(_ now: Date) -> some View {
        let resting = model.recovery.resting(at: now).count
        return VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("recovery.headline").font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm + 4) {
                Text(verbatim: model.recovery.hasTraining ? "\(Muscle.allCases.count - resting)" : "—")
                    .dsHero(.stage).foregroundStyle(DSColor.textPrimary).contentTransition(.numericText())
                Text(verbatim: "/ \(Muscle.allCases.count)").font(DSFont.title).foregroundStyle(DSColor.textSecondary)
            }
            .padding(.vertical, -Spacing.sm)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recovery-headline")
    }

    // MARK: Overall

    /// The overall strength score as the page's one large number; the row opens its curve under Progress.
    private func overallRow(_ overall: Double) -> some View {
        let value = Int(overall.rounded()), level = ScoreLevel(score: overall)
        return Button(action: onOverall) {
            HStack(alignment: .center, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("analysis.overall.title").font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm + 4) {
                        Text(verbatim: "\(value)").dsHero(.stage).foregroundStyle(DSColor.textPrimary)
                            .contentTransition(.numericText())
                        Text(verbatim: level.localizedName(locale: locale)).font(DSFont.title).foregroundStyle(DSColor.level(level))
                    }
                    .padding(.vertical, -Spacing.sm)
                }
                Spacer(minLength: Spacing.sm)
                Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("analysis.overall.a11y \(value)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("analysis-overall")
    }

    // MARK: Figure

    private func figureSection(_ now: Date) -> some View {
        func pick(_ muscle: Muscle) {
            Haptics.play(.light)
            withMotion(DSMotion.move) { selected = selected == muscle ? nil : muscle }
        }
        return VStack(spacing: Spacing.md) {
            Group {
                if lens == .recovery {
                    AnatomyFigureView(intensities: model.recovery.intensities(at: now), selected: selected, onSelect: pick)
                } else {
                    AnatomyFigureView(levels: model.levels, selected: selected, onSelect: pick)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 560)
            .background { StageLight() }
            if let selected, let row = model.row(for: selected) {
                Card { if lens == .recovery { rest(of: row.muscle, now: now) } else { selection(row) } }.transition(.opacity)
            }
        }
        .screenIdentifier("muscle-map")
    }

    private func rest(of muscle: Muscle, now: Date) -> some View {
        let recovery = model.recovery.muscles[muscle.rawValue]
        let state = recovery?.state(at: now) ?? .ready
        return HStack(spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: muscle.localizedName(locale: locale)).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                if model.recovery.hasTraining { Text(state.titleKey).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary) }
            }
            Spacer(minLength: Spacing.sm)
            if let recovery, state != .ready { ReadyTime(date: recovery.readyAt, now: now) }
        }
        .frame(minHeight: HitTarget.minimum)
        .accessibilityIdentifier("recovery-selection")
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
                        Text("muscles.noScore").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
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

    /// What the colours mean, and why they are missing without a score.
    private var legend: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            levelKey
            if !model.hasScores {
                Text("muscles.empty.score").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .screenIdentifier("muscle-legend")
    }

    /// "Not scored" (the figure's own grey) and the six levels, each beside its colour.
    private var levelKey: some View {
        FlowLayout(spacing: Spacing.sm + Spacing.xxs) {
            // The figure's own untinted grey.
            keyItem(color: Color(white: 0.8), outlined: true) { Text("muscles.legend.unscored") }
            ForEach(ScoreLevel.allCases, id: \.self) { level in
                keyItem(color: DSColor.levelFill(level), outlined: false) { Text(verbatim: level.localizedName(locale: locale)) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func keyItem(color: Color, outlined: Bool, @ViewBuilder label: () -> Text) -> some View {
        HStack(spacing: Spacing.xs) {
            Circle()
                .fill(color)
                .overlay { if outlined { Circle().strokeBorder(DSColor.separator) } }
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            label().font(DSFont.footnote).foregroundStyle(DSColor.textPrimary).lineLimit(1)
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

    /// One sentence on what needs attention: the weakest muscles.
    @ViewBuilder
    private var focusLine: some View {
        let weak = model.rows.filter(\.isWeak).map(\.muscle)
        if !weak.isEmpty {
            focus(icon: "arrow.down.right", tint: DSColor.warning, text: Text("analysis.focus.weak \(weak.phrase(locale: locale))"))
        }
    }

    private func focus(icon: String, tint: Color, text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: icon).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(tint).accessibilityHidden(true)
            text.font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("muscle-focus")
    }

    // MARK: All muscles

    private var musclesSection: some View {
        let groups = model.groups
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("analysis.groups.title")
            Card {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                        if index > 0 { Divider().overlay(DSColor.separator) }
                        MuscleGroupBlock(group: group)
                    }
                }
            }
            .screenIdentifier("muscle-groups")
        }
    }

    // MARK: How it works

    /// The way into how the scores are worked out: small, last, out of the way of the data.
    private var howItWorksLink: some View {
        Button(action: onHowItWorks) {
            Label("how.open", systemImage: "info.circle")
                .labelStyle(.titleAndIcon)
                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("analysis-how")
    }
}

/// One body part as data: its muscles with a meter and a score each. A part with a single muscle is that one line;
/// a larger part gets a quiet heading with how many of its muscles are scored.
private struct MuscleGroupBlock: View {
    let group: MuscleAnalysisModel.BodyGroup
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale

    var body: some View {
        // The rows bring their own height: a finger's worth each.
        VStack(alignment: .leading, spacing: 0) {
            if group.members.count > 1 {
                AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(LocalizedStringKey.dynamic("progress.bucket.\(group.bucket.rawValue)"))
                        .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("analysis.group.scored \(group.scoredCount) \(group.members.count)")
                        .font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                }
            }
            ForEach(group.members) { row in
                NavigationLink(value: AnalysisRoute.muscle(row.muscle.rawValue)) { line(row) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(Text(row.isWeak ? "muscles.weak" : ""))
                    .accessibilityHint(Text("analysis.muscle.open"))
                    .accessibilityIdentifier("muscle-row-\(row.muscle.rawValue)")
            }
        }
        .screenIdentifier("muscle-group-\(group.bucket.rawValue)")
    }

    private func line(_ row: MuscleAnalysisModel.Row) -> some View {
        HStack(spacing: Spacing.sm) {
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                Text(verbatim: row.muscle.localizedName(locale: locale)).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                if row.isWeak {
                    Text("muscles.weak").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).accessibilityHidden(true)
                }
            }
            Spacer(minLength: Spacing.sm)
            // The largest text needs the width for the name; the number says the same.
            if !typeSize.isAccessibilitySize {
                MeterBar(fraction: (row.score ?? 0) / 100, tint: row.score.map { DSColor.levelFill(ScoreLevel(score: $0)) } ?? DSColor.accent, height: 4)
                    .frame(width: 72)
                    .accessibilityHidden(true)
            }
            Text(verbatim: row.score.map { "\(Int($0.rounded()))" } ?? "—")
                .font(DSFont.numericSmall).foregroundStyle(row.score == nil ? DSColor.textTertiary : DSColor.textPrimary)
                .contentTransition(.numericText())
                .frame(minWidth: 32, alignment: .trailing)
            Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: HitTarget.minimum)
        .contentShape(Rectangle())
    }
}
