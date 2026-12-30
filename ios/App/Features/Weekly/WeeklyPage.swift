import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// A week on one page: the workouts against the goal and the days they fell on, the sets and the score beside the weeks before,
/// what was broken, what was trained and what the scores did. What there is nothing of is left out.
struct WeeklyPage: View {
    let model: WeeklySummaryModel
    let week: WeeklySummaryModel.Week
    /// Pictures of the exercises by their id.
    let thumbnails: [String: String]
    let onStart: @MainActor () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var summary: WeeklySummary { week.summary }
    private var locale: Locale { model.context.locale }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(spacing: Spacing.sm + 4) {
                WeekGoalCard(model: model, week: week)
                if summary.isEmpty, week.isCurrent {
                    PrimaryButton("weekly.restart.cta", action: onStart).accessibilityIdentifier("weekly-restart")
                }
                if model.hasTrained { figures }
            }
            if !summary.isEmpty {
                records
                groups
                changes
            }
            if week.isCurrent {
                if let insight = model.insight { titled("weekly.card.insight") { InsightCardView(item: insight) } }
                coach
            }
        }
    }

    // MARK: Beside the weeks before

    private var figures: some View {
        let weeks = Array(model.weeks.reversed())
        return TilePair {
            FigureTile(title: "summary.sets", value: "\(summary.totalSets)", unit: change, showsChevron: false) {
                MiniBars(weeks.map { Double($0.summary.totalSets) }, current: weeks.firstIndex { $0.id == week.id }).tilePicture()
            }
            .accessibilityIdentifier("weekly-sets")
            if let score = model.score(of: week) { scoreTile(score) }
        }
    }

    /// Against the week before; a week that is still going on is not held against a whole one.
    private var change: Text? {
        guard !week.isCurrent, let change = summary.volumeChange else { return nil }
        return Text(verbatim: PercentFormat.text(change, maxFraction: 0, locale: locale))
    }

    private func scoreTile(_ score: Double) -> some View {
        let level = ScoreLevel(score: score), past = model.scores(until: week)
        let unit = summary.overallChange.map { SignedNumber.text($0, maxFraction: 0, locale: locale) } ?? level.localizedName(locale: locale)
        return FigureTile(title: "weekly.card.scores", value: "\(Int(score.rounded()))", unit: Text(verbatim: unit), showsChevron: false) {
            Group {
                if past.count > 1 {
                    MiniLine(past.map { .init(x: Double($0.week), y: $0.score) }, span: 5, tint: DSColor.levelFill(level))
                } else {
                    MiniRange(score, usual: LevelProgress.band(level), scale: 0...100, tint: DSColor.levelFill(level))
                }
            }
            .tilePicture()
        }
        .accessibilityIdentifier("weekly-score")
    }

    // MARK: What happened

    @ViewBuilder private var records: some View {
        let rows = WeeklySummaryPresenter.records(summary, names: model.names, unit: model.context.unit, locale: locale)
        if !rows.isEmpty {
            titled("weekly.card.records", count: rows.count) {
                ProfileGroup {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { ProfileDivider(inset: inset) }
                        WorkoutLink(route: .exerciseHistory(id: row.id)) {
                            RecordRow(row: row, thumbnail: thumbnails[row.id], note: note(of: row.kind))
                        }
                        .buttonStyle(RowPressStyle())
                    }
                }
            }
            .screenIdentifier("weekly-records")
        }
    }

    /// The best estimate and the most volume are no set that was lifted, so they say what they are.
    private func note(of kind: RecordKind) -> String? {
        switch kind {
        case .weight, .reps: nil
        case .e1rm, .volume: LocalizedText.string("weekly.record.\(kind.rawValue)", locale: locale)
        }
    }

    @ViewBuilder private var groups: some View {
        if !summary.groupSets.isEmpty {
            titled("weekly.card.muscles") {
                Card { MiniCompare(WeeklySummaryPresenter.groups(summary, locale: locale)) }
            }
            .screenIdentifier("weekly-groups")
        }
    }

    @ViewBuilder private var changes: some View {
        let moved = summary.exerciseChanges.filter { model.names[$0.key] != nil }
        if !moved.isEmpty {
            titled("weekly.changes") {
                ProfileGroup {
                    ForEach(moved, id: \.key) { change in
                        if change.key != moved.first?.key { ProfileDivider(inset: inset) }
                        WorkoutLink(route: .exerciseDetail(id: change.key)) { changeRow(change) }.buttonStyle(RowPressStyle())
                    }
                }
            }
            .screenIdentifier("weekly-changes")
        }
    }

    private func changeRow(_ change: WeeklyScoreChange) -> some View {
        HStack(spacing: Spacing.md) {
            if !typeSize.isAccessibilitySize { ExerciseThumbnail(fileName: thumbnails[change.key], size: 44) }
            Text(verbatim: model.names[change.key] ?? "").font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: SignedNumber.text(change.change, maxFraction: 0, locale: locale))
                .font(DSFont.numericMedium).foregroundStyle(change.change > 0 ? DSColor.success : DSColor.textSecondary)
            ProfileChevron()
        }
        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
        .frame(minHeight: HitTarget.button)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var coach: some View {
        switch model.coach {
        case .hidden: EmptyView()
        case .loading:
            titled("weekly.card.coach") {
                Card {
                    Text(verbatim: "Placeholder comment text that stands in while the coach writes.").font(DSFont.subheadline).redacted(reason: .placeholder)
                }
            }
        case .text(let comment):
            titled("weekly.card.coach") {
                Card { Text(verbatim: comment).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    // MARK: Pieces

    /// Past the pictures; the largest text has none.
    private var inset: CGFloat { typeSize.isAccessibilitySize ? Spacing.md : 76 }

    private func titled(_ title: LocalizedStringKey, count: Int? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle(title) {
                if let count { Text(verbatim: "\(count)").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary) }
            }
            content()
        }
    }
}

/// The week between two arrows, as the month in the history; a tap on it lists them all.
struct WeekSwitch: View {
    let model: WeeklySummaryModel
    let week: WeeklySummaryModel.Week

    var body: some View {
        HStack(spacing: Spacing.sm) {
            step("chevron.left", label: "weekly.previous", to: model.week(back: 1))
            Menu {
                Picker("weekly.title", selection: Binding(get: { week.id }, set: { id in withMotion(DSMotion.move) { model.selectedId = id } })) {
                    ForEach(model.weeks) { option in Text(verbatim: option.title).tag(option.id) }
                }
            } label: {
                Text(verbatim: week.title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("weekly-week-picker")
            step("chevron.right", label: "weekly.next", to: model.week(back: -1))
        }
    }

    private func step(_ symbol: String, label: LocalizedStringKey, to target: WeeklySummaryModel.Week?) -> some View {
        Button { withMotion(DSMotion.move) { model.selectedId = target?.id } } label: { Image(systemName: symbol) }
            .buttonStyle(.dsGlass(.clear, size: .icon))
            .disabled(target == nil)
            .accessibilityLabel(label)
    }
}

/// Which week, how many workouts of its goal were done, and on which days.
private struct WeekGoalCard: View {
    let model: WeeklySummaryModel
    let week: WeeklySummaryModel.Week
    @Environment(\.locale) private var locale

    private var summary: WeeklySummary { week.summary }

    var body: some View {
        Card {
            VStack(spacing: Spacing.md) {
                WeekSwitch(model: model, week: week)
                VStack(spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text(verbatim: "\(summary.workouts)").dsHero(.number).foregroundStyle(DSColor.textPrimary).contentTransition(.numericText())
                        Text(verbatim: "/ \(summary.goal)").font(DSFont.title).foregroundStyle(DSColor.textSecondary)
                    }
                    verdict.font(DSFont.subheadline).multilineTextAlignment(.center)
                }
                .accessibilityElement(children: .combine)
                days
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weekly-goal")
    }

    private var verdict: Text {
        if summary.metGoal { return Text("weekly.workouts.met").foregroundStyle(DSColor.highlight) }
        let words: Text
        if !week.isCurrent {
            // Nobody can still train in a week that is over.
            words = Text("weekly.card.workouts")
        } else {
            words = summary.isEmpty ? Text("weekly.restart.body") : Text("weekly.goal.left \(summary.goal - summary.workouts)")
        }
        return words.foregroundStyle(DSColor.textSecondary)
    }

    /// Monday to Sunday: brass with a tick where something was trained, today ringed.
    private var days: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                let date = Calendar.current.date(byAdding: .day, value: index, to: summary.period.start) ?? summary.period.start
                let trained = summary.trainedDays.contains(index), isToday = Calendar.current.isDateInToday(date)
                VStack(spacing: Spacing.xs) {
                    ZStack {
                        Circle().fill(trained ? DSColor.highlightFill : DSColor.surfaceOverlay)
                        if trained { Image(systemName: "checkmark").font(DSFont.icon(.small, weight: .bold)).foregroundStyle(DSColor.onHighlight) }
                        if isToday, !trained { Circle().strokeBorder(DSColor.textSecondary, lineWidth: 1.5) }
                    }
                    .frame(width: 32, height: 32)
                    Text(verbatim: date.formatted(.dateTime.weekday(.narrow).locale(locale)))
                        .font(DSFont.footnote.weight(isToday ? .semibold : .regular))
                        .foregroundStyle(isToday ? DSColor.textPrimary : DSColor.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: label(date, trained: trained)))
            }
        }
        // Seven columns: beyond this size the letters no longer fit theirs.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func label(_ date: Date, trained: Bool) -> String {
        let day = date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        return trained ? "\(day), \(LocalizedText.text("workout.week.trained", locale: locale))" : day
    }
}
