import DataKit
import DesignSystem
import SwiftUI

/// The Muscles section of the Analysis tab, seen as strength or as rest. The number of the view leads (the score opens its curve
/// under Progress), then the figure fills the width with every scored muscle in its level colour. Tapping a muscle on it shows
/// its figures underneath, with one link to its page. The levels follow with how many muscles have reached each, the strongest
/// and the weakest muscle, the body block, every muscle grouped by body part (each row opens the muscle's page), and last a
/// quiet link to how the scores work.
struct MuscleOverviewView: View {
    let model: MuscleAnalysisModel
    /// Weigh-ins and profile for the body block; nil while it loads.
    var bodyModel: ProfileModel?
    var onOverall: () -> Void = {}
    var onIdealPath: () -> Void = {}
    var onHowItWorks: () -> Void = {}
    @Binding var lens: MuscleLens
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale
    @State private var selected: Muscle?

    var body: some View {
        let now = Date()
        VStack(alignment: .leading, spacing: Spacing.md) {
            // Above everything it changes, the number included.
            TextTabs(items: MuscleLens.allCases, selection: pickedLens, title: \.titleKey) { "muscle-lens-\($0.rawValue)" }
            PagePair {
                if lens == .recovery { if model.recovery.hasTraining { readyRow(now) } } else if let overall = model.overall { overallRow(overall) }
                figureSection(now)
                if lens == .strength {
                    if let reason = model.unavailable { notice(reason) }
                    MuscleLevelCard(levels: model.levels)
                    extremes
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
    }

    // MARK: Lens

    private var pickedLens: Binding<MuscleLens> {
        Binding(get: { lens }, set: { lens = $0; selected = nil })
    }

    /// How many muscles could be trained now, in the place of the score, with a dot for each of them.
    private func readyRow(_ now: Date) -> some View {
        let ready = Muscle.allCases.count - model.recovery.resting(at: now).count
        return MuscleHeadline(title: "recovery.headline") {
        } figure: {
            Text(verbatim: "\(ready)").dsHero(.stage).foregroundStyle(DSColor.textPrimary).contentTransition(.numericText())
            Text(verbatim: "/ \(Muscle.allCases.count)").font(DSFont.title).foregroundStyle(DSColor.textSecondary)
        } picture: {
            MiniSegments(done: ready, goal: Muscle.allCases.count, tint: DSColor.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recovery-headline")
    }

    // MARK: Overall

    /// The overall strength score as the page's one large number, with how it went lately; it opens the curve under Progress.
    private func overallRow(_ overall: Double) -> some View {
        let value = Int(overall.rounded()), level = ScoreLevel(score: overall)
        return Button(action: onOverall) {
            MuscleHeadline(title: "analysis.overall.title") {
                if let change = model.overallChange, abs(change) >= 0.5 {
                    ChangeLabel(change: change)
                    Text("summary.month").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
                ProfileChevron()
            } figure: {
                Text(verbatim: "\(value)").dsHero(.stage).foregroundStyle(DSColor.textPrimary).contentTransition(.numericText())
                Text(verbatim: level.localizedName(locale: locale)).font(DSFont.title).foregroundStyle(DSColor.level(level))
            } picture: {
                if model.overallCurve.count > 1 {
                    let points = model.overallCurve.map { MiniLine.Point(x: $0.date.timeIntervalSinceReferenceDate, y: $0.score) }
                    MiniLine(points, span: 5, tint: DSColor.levelFill(level))
                } else {
                    // The first score has no past yet: where it stands, the stretch of its level brighter.
                    MiniRange(overall, usual: LevelProgress.band(level), scale: 0...100, tint: DSColor.levelFill(level))
                }
            }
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
            // As tall as it is wide enough for; beside a longer column it would otherwise stretch and leave a gap around itself.
            .frame(maxWidth: 620).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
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

    // MARK: Strongest and weakest

    @ViewBuilder
    private var extremes: some View {
        if let (strongest, weakest) = MuscleAnalysisModel.extremes(model.rows) {
            TilePair {
                tile("analysis.strongest", of: strongest).accessibilityIdentifier("muscle-strongest")
                tile("muscles.weak", of: weakest).accessibilityIdentifier("muscle-focus")
            }
        }
    }

    private func tile(_ title: LocalizedStringKey, of row: MuscleAnalysisModel.Row) -> some View {
        let score = row.score ?? 0, level = ScoreLevel(score: score)
        return NavigationLink(value: AnalysisRoute.muscle(row.muscle.rawValue)) {
            FigureTile(title: title, value: "\(Int(score.rounded()))") {
                HStack(alignment: .bottom, spacing: Spacing.sm) {
                    TileWords(title: row.muscle.localizedName(locale: locale), note: level.localizedName(locale: locale))
                    Spacer(minLength: 0)
                    if !typeSize.isAccessibilitySize { MusclePicture(row.muscle, level: level, size: 56) }
                }
            }
        }
        .buttonStyle(PressScaleStyle())
    }

    // MARK: All muscles

    private var musclesSection: some View {
        let groups = model.groups
        return VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            WorkoutSectionTitle("analysis.groups.title")
            ProfileGroup {
                ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                    if index > 0 { ProfileDivider(inset: Spacing.md) }
                    MuscleGroupBlock(group: group).padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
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
                .padding(.top, Spacing.sm)
            }
            ForEach(group.members) { row in
                NavigationLink(value: AnalysisRoute.muscle(row.muscle.rawValue)) { line(row) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(Text(row.score == nil ? "muscles.noScore" : row.isWeak ? "muscles.weak" : ""))
                    .accessibilityHint(Text("analysis.muscle.open"))
                    .accessibilityIdentifier("muscle-row-\(row.muscle.rawValue)")
            }
        }
        .screenIdentifier("muscle-group-\(group.bucket.rawValue)")
    }

    private func line(_ row: MuscleAnalysisModel.Row) -> some View {
        HStack(spacing: Spacing.sm + 4) {
            if !typeSize.isAccessibilitySize { MusclePicture(row.muscle, level: row.score.map(ScoreLevel.init(score:))) }
            Text(verbatim: row.muscle.localizedName(locale: locale)).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            Spacer(minLength: Spacing.sm)
            if let score = row.score {
                // The largest text needs the width for the name; the number says the same.
                if !typeSize.isAccessibilitySize {
                    MeterBar(fraction: score / 100, tint: DSColor.levelFill(ScoreLevel(score: score)), height: 4)
                        .frame(width: 72)
                        .accessibilityHidden(true)
                }
                Text(verbatim: "\(Int(score.rounded()))")
                    .font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText())
                    .frame(minWidth: 32, alignment: .trailing)
            }
            ProfileChevron()
        }
        .frame(minHeight: HitTarget.minimum)
        .padding(.vertical, Spacing.xs)
        .contentShape(Rectangle())
    }
}
