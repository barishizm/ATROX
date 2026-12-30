import DataKit
import DesignSystem
import Foundation

/// What stands at the head of an insight: the muscle or the exercise it is about, a symbol where it is about neither.
enum InsightSubject: Equatable {
    case muscle(Muscle)
    /// By the name of its photograph.
    case exercise(String?)
    case symbol(String)
}

/// The numbers of a finding as a picture. With it the card needs no sentence that lists them.
struct InsightPicture: Equatable {
    enum Content: Equatable {
        /// `whole` is what a full bar stands for, nil the largest value.
        case compare([MiniCompare.Row], whole: Double?)
        case curve([MiniLine.Point])
    }

    /// What is counted, and over how long: "Sets a week".
    let caption: String
    let content: Content
}

/// What a finding rests on beyond its own numbers.
struct InsightEvidence {
    var overview: ScoreOverview?
    /// The estimated 1RM of the last weeks, by exercise.
    var curves: [String: [ProgressPoint]] = [:]
    var thumbnails: [String: String] = [:]
}

extension InsightPresenter {
    static func subject(of insight: Insight, evidence: InsightEvidence) -> InsightSubject {
        let payload = insight.payload
        switch insight.kind {
        case .neglectedMuscle:
            return Muscle(rawValue: insight.subject).map(InsightSubject.muscle) ?? .symbol(icon(insight.kind))
        case .plateau, .progressFast, .progressSlow:
            return .exercise(payload.subjects.first.flatMap { evidence.thumbnails[$0] })
        case .imbalance:
            if payload.variant.hasPrefix("left_right") { return .exercise(payload.subjects.first.flatMap { evidence.thumbnails[$0] }) }
            let muscles = payload.muscles.compactMap(Muscle.init(rawValue:))
            return (largest.first(where: muscles.contains) ?? muscles.first).map(InsightSubject.muscle) ?? .symbol(icon(insight.kind))
        case .pushPull, .comeback, .bodyweightStale, .repRangeStuck:
            return .symbol(icon(insight.kind))
        }
    }

    /// A balance finding names its muscles from A to Z; the largest of them stands for all.
    private static let largest: [Muscle] = [.quadriceps, .lats, .chest, .glutes, .hamstrings, .shoulders, .traps, .triceps, .biceps]

    /// Nil where there is nothing to compare, or where the picture would not show what the title says.
    static func picture(of insight: Insight, evidence: InsightEvidence, locale: Locale) -> InsightPicture? {
        let values = insight.payload.values
        func text(_ key: String) -> String { LocalizedText.string(key, locale: locale) }
        switch insight.kind {
        case .neglectedMuscle:
            guard let usual = values["weekly_average"] else { return nil }
            return InsightPicture(caption: text("insight.picture.weekly"), content: .compare([
                .init(text("insight.picture.last7"), value: 0, text: number(0, locale: locale), isMain: true),
                .init(text("insight.picture.usual"), value: usual, text: number(usual, locale: locale), isMain: false),
            ], whole: nil))
        case .pushPull:
            guard let push = values["push_sets"], let pull = values["pull_sets"] else { return nil }
            let isPullBehind = push > pull
            let rows = [("push", push, !isPullBehind), ("pull", pull, isPullBehind)].map { group, sets, isBehind in
                MiniCompare.Row(groupName(group, locale: locale), value: sets, text: number(sets, locale: locale), isMain: isBehind)
            }
            return InsightPicture(caption: text("insight.picture.fourWeeks"), content: .compare(rows, whole: nil))
        case .progressFast, .progressSlow:
            guard let own = values["observed_pct"], let typical = values["expected_pct"], typical > 0 else { return nil }
            return InsightPicture(caption: text("insight.picture.monthly"), content: .compare([
                .init(text("insight.picture.you"), value: own, text: percent(own, locale: locale), isMain: true),
                .init(text("insight.picture.typical"), value: typical, text: percent(typical, locale: locale), isMain: false),
            ], whole: nil))
        case .repRangeStuck:
            guard let share = values["share"] else { return nil }
            let reps = ["strength": "1–5", "endurance": "13+"][insight.payload.variant] ?? "6–12"
            return InsightPicture(caption: text("insight.picture.share"), content: .compare([
                .init(LocalizedText.string("insight.picture.reps %@", locale: locale, reps), value: share,
                      text: percent(share * 100, locale: locale, signed: false), isMain: true),
                .init(text("insight.picture.others"), value: 1 - share, text: percent((1 - share) * 100, locale: locale, signed: false), isMain: false),
            ], whole: 1))
        case .plateau:
            guard let points = insight.payload.subjects.first.flatMap({ evidence.curves[$0] }), points.count > 2 else { return nil }
            return InsightPicture(
                caption: text("insight.picture.curve"),
                content: .curve(points.map { MiniLine.Point(x: $0.date.timeIntervalSinceReferenceDate, y: $0.e1rmKg) })
            )
        case .imbalance:
            return imbalancePicture(insight, evidence: evidence, locale: locale)
        case .comeback, .bodyweightStale:
            return nil
        }
    }

    /// The movement patterns behind the two sides of a balance rule.
    private static let patterns: [String: [String]] = [
        "push": ["horizontal_push", "vertical_push"], "pull": ["horizontal_pull", "vertical_pull"],
        "upper": ["horizontal_push", "vertical_push", "horizontal_pull", "vertical_pull"], "lower": ["squat", "hinge"],
        "squat": ["squat"], "hinge": ["hinge"],
    ]

    private static func imbalancePicture(_ insight: Insight, evidence: InsightEvidence, locale: Locale) -> InsightPicture? {
        let payload = insight.payload
        if payload.variant.hasPrefix("left_right") {
            guard let gap = payload.values["magnitude"], gap > 0, gap < 1 else { return nil }
            let isLeftBehind = payload.variant.contains("left_behind")
            let rows = [("left", isLeftBehind), ("right", !isLeftBehind)].map { side, isBehind in
                let share = isBehind ? 1 - gap : 1
                return MiniCompare.Row(
                    LocalizedText.string("insight.picture.\(side)", locale: locale), value: share,
                    text: percent(share * 100, locale: locale, signed: false), isMain: isBehind
                )
            }
            return InsightPicture(caption: LocalizedText.string("insight.picture.sides", locale: locale), content: .compare(rows, whole: 1))
        }
        guard let (weak, strong) = ratioSides(payload.variant), let scores = evidence.overview?.patterns else { return nil }
        // Each side by the score the app shows for its patterns: the weak side by its lowest, the strong one by its highest.
        let weakScore = patterns[weak]?.compactMap { scores[$0]?.score }.min(), strongScore = patterns[strong]?.compactMap { scores[$0]?.score }.max()
        guard let weakScore, let strongScore, weakScore < strongScore else { return nil }
        let rows = [(weak, weakScore, true), (strong, strongScore, false)].map { group, score, isBehind in
            MiniCompare.Row(groupName(group, locale: locale), value: score, text: "\(Int(score.rounded()))", isMain: isBehind)
        }
        return InsightPicture(caption: LocalizedText.string("analysis.overall.title", locale: locale), content: .compare(rows, whole: 100))
    }

    private static func groupName(_ group: String, locale: Locale) -> String {
        sentence(LocalizedText.string("insight.group.\(group)", locale: locale), locale)
    }
}
