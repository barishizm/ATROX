import DataKit
import DesignSystem
import SwiftUI

/// Where things stand, in pairs: the week against its goal, its sets beside the weeks before, the last record and the lift that
/// grew most. Only for someone who has trained; what is not known is left out.
struct TodaySummary: View {
    let facts: DashboardFacts
    /// Sets of the last weeks, oldest first; empty for the moment until they were read.
    let weeklySets: [Int]
    let highlights: [TodayHighlight]
    let onSets: () -> Void

    var body: some View {
        if facts.finishedWorkouts > 0 {
            VStack(alignment: .leading, spacing: Spacing.sm + 4) {
                WorkoutSectionTitle("summary.title")
                TilePair {
                    NavigationLink(value: WorkoutRoute.weeklySummary) {
                        FigureTile(title: "weekly.card.workouts", value: "\(facts.workoutsThisWeek)", unit: Text("summary.goal \(facts.goal)")) {
                            MiniSegments(done: facts.workoutsThisWeek, goal: facts.goal).tilePicture()
                        }
                    }
                    .accessibilityIdentifier("summary-workouts")
                    Button(action: onSets) {
                        FigureTile(title: "summary.sets", value: weeklySets.last.map(String.init) ?? " ", unit: Text("summary.week")) {
                            MiniBars(weeklySets.map(Double.init), current: weeklySets.count - 1).tilePicture()
                        }
                    }
                    .accessibilityIdentifier("summary-sets")
                }
                if !highlights.isEmpty {
                    TilePair { ForEach(highlights) { highlight in tile(highlight) } }
                }
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("workout-figures")
        }
    }

    @ViewBuilder private func tile(_ highlight: TodayHighlight) -> some View {
        switch highlight.kind {
        case .record:
            NavigationLink(value: WorkoutRoute.records) {
                FigureTile(title: "records.latest", symbol: "trophy.fill", value: highlight.value, unit: highlight.detail.map(Text.init(verbatim:))) {
                    TileWords(title: highlight.name, note: highlight.note)
                }
            }
            .accessibilityIdentifier("summary-record")
        case .improved(let exerciseId):
            NavigationLink(value: WorkoutRoute.exerciseHistory(id: exerciseId)) {
                FigureTile(
                    title: "summary.improved", symbol: "arrow.up.right", symbolTint: DSColor.success, value: highlight.value,
                    unit: highlight.detail.map(Text.init(verbatim:))
                ) {
                    TileWords(title: highlight.name, note: highlight.note)
                }
            }
            .accessibilityIdentifier("summary-improved")
        case .overall:
            Button(action: onSets) {
                FigureTile(title: "analysis.overall.title", value: highlight.value, unit: highlight.detail.map(Text.init(verbatim:))) {
                    TileWords(title: highlight.name, note: highlight.note)
                }
            }
            .accessibilityIdentifier("summary-score")
        }
    }
}

/// Something good that happened lately, in words.
struct TodayHighlight: Identifiable, Equatable {
    enum Kind: Equatable {
        case record
        case improved(exerciseId: String)
        /// The overall score, when no single lift stands out.
        case overall
    }

    let kind: Kind
    let value: String
    /// Smaller beside the value: "× 8", "points".
    let detail: String?
    let name: String
    let note: String

    var id: String {
        switch kind {
        case .record: "record"
        case .improved: "improved"
        case .overall: "overall"
        }
    }

    /// The last record, then the lift that gained most in 30 days, or else what the overall score gained. An exercise that has
    /// no name any more was deleted and is left out.
    static func make(facts: DashboardFacts, names: [String: String], unit: WeightUnit, locale: Locale, now: Date = .now) -> [TodayHighlight] {
        var found: [TodayHighlight] = []
        if let record = facts.lastRecord, let name = names[record.exerciseId] {
            let (value, detail) = record.words(unit: unit, locale: locale)
            found.append(TodayHighlight(kind: .record, value: value, detail: detail, name: name, note: note(of: record, locale: locale, now: now)))
        }
        let points = LocalizedText.string("summary.points", locale: locale), period = LocalizedText.string("summary.month", locale: locale)
        func gain(_ kind: Kind, _ change: Double, _ name: String) -> TodayHighlight {
            TodayHighlight(kind: kind, value: SignedNumber.text(change, maxFraction: 0, locale: locale), detail: points, name: name, note: period)
        }
        if let best = facts.mostImproved, best.change.rounded() >= 1, let name = names[best.exerciseId] {
            found.append(gain(.improved(exerciseId: best.exerciseId), best.change, name))
        } else if let change = facts.overallChange, change.rounded() >= 1 {
            found.append(gain(.overall, change, LocalizedText.string("summary.overall", locale: locale)))
        }
        return found
    }

    /// "28 Dec"; what kind of record it is where the figure alone does not say it.
    private static func note(of record: RecordHighlight, locale: Locale, now: Date) -> String {
        let day = Date.FormatStyle(locale: locale).day().month(.abbreviated)
        let date = record.date.formatted(Calendar.current.isDate(record.date, equalTo: now, toGranularity: .year) ? day : day.year())
        switch record.kind {
        case .weight, .reps: return date
        case .e1rm, .volume: return "\(date) · \(LocalizedText.string("weekly.record.\(record.kind.rawValue)", locale: locale))"
        }
    }
}

extension RecordHighlight {
    /// "102.5 kg" and "× 5", as the record book writes it; repetitions alone where nothing was loaded.
    func words(unit: WeightUnit, locale: Locale) -> (value: String, detail: String?) {
        switch kind {
        case .weight, .reps:
            if let lift, lift.weightKg > 0 {
                return (WeightFormat.load(kilograms: lift.weightKg, unit: unit, locale: locale), "× \(lift.reps)")
            }
            if kind == .weight { return (WeightFormat.load(kilograms: value, unit: unit, locale: locale), nil) }
            return (LocalizedText.string("history.reps %lld", locale: locale, Int(value)), nil)
        case .e1rm: return (WeightFormat.string(kilograms: value, unit: unit, locale: locale), nil)
        case .volume: return (WeightFormat.total(kilograms: value, unit: unit, locale: locale), nil)
        }
    }
}
