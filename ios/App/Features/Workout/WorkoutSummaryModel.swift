import CoachKit
import DataKit
import DesignSystem
import Foundation
import Observation
import StrengthKit

enum ChangeDirection { case up, down, flat }

/// State of the "workout finished" screen (P041): the numbers (`WorkoutSummary`, computed in DataKit) plus the
/// optional name, note and feeling the user adds. Nothing is stored until `save()`.
@MainActor
@Observable
final class WorkoutSummaryModel {
    let workout: WorkoutSnapshot
    let summary: WorkoutSummary
    let unit: WeightUnit
    let names: [ExerciseRef: String]
    var name: String
    var notes: String
    var rating: Int?
    private(set) var errorKey: String?
    /// The coach's comment on this workout (P083): hidden until one could appear, a skeleton while it is written.
    private(set) var comment: CommentState = .hidden
    /// What this workout earned (XP, a streak day, a rank); nil before the rewards have loaded.
    var reward: ProgressionChange?
    /// The rank after this workout, for the meter.
    var rank: XPRank?
    /// What it did to the Strength Score; nil until the new score has been worked out, or without a profile to score.
    var scoreChange: ScoreChange?

    /// What follows: the next workout and today's protein.
    var after = AfterWorkout()

    struct ReachedGoal: Identifiable, Equatable {
        let id: String
        let name: String
        let targetKg: Double
    }
    /// Goals this workout reached.
    var reachedGoals: [ReachedGoal] = []

    enum CommentState: Equatable {
        case hidden
        case loading
        case ready(CoachComment)
    }

    @ObservationIgnored private let repository: any WorkoutRepository
    @ObservationIgnored private let comments: CoachCommentProvider?
    @ObservationIgnored private let language: String
    @ObservationIgnored private let decimalSeparator: String

    init(
        workout: WorkoutSnapshot, summary: WorkoutSummary, unit: WeightUnit, names: [ExerciseRef: String],
        repository: any WorkoutRepository, decimalSeparator: String = ".", comments: CoachCommentProvider? = nil, language: String = "en"
    ) {
        self.comments = comments
        self.language = language
        self.workout = workout
        self.summary = summary
        self.unit = unit
        self.names = names
        self.repository = repository
        self.decimalSeparator = decimalSeparator
        name = workout.name ?? ""
        notes = workout.notes ?? ""
        rating = workout.rating
    }

    // MARK: Display

    /// A workout with body weight alone counts its repetitions instead.
    var liftsWeight: Bool { summary.totalVolumeKg > 0 }
    /// The one large figure: lifted weight in the display unit, or repetitions.
    var total: Int { liftsWeight ? Int(unit.value(fromKilograms: summary.totalVolumeKg).rounded()) : summary.repetitions }
    func totalText(_ value: Int) -> String {
        let number = Self.number(Double(value), separator: decimalSeparator, maxFraction: 0)
        return liftsWeight ? "\(number) \(unit.symbol)" : number
    }
    var sameWeight: LiftedWeight? { LiftedWeight(kilograms: summary.totalVolumeKg) }

    var volumeText: String { Self.number(unit.value(fromKilograms: summary.totalVolumeKg), separator: decimalSeparator, maxFraction: 0) }
    var durationText: String { ActiveWorkoutFormat.clock(summary.duration) }

    /// The photograph of the program day, set before the page is shown.
    var dayArt: TrainingArt?
    /// The photograph of what was trained.
    var art: TrainingArt { dayArt ?? TrainingArt.ranking(load: summary.muscleLoad.map { ([$0.key], $0.value) })[0] }

    /// Muscle name → 0…1 intensity for `MuscleMapView`; catalog names the map does not know are ignored.
    var muscleIntensities: [Muscle: Double] {
        var load: [Muscle: Double] = [:]
        for (name, value) in summary.muscleLoad {
            if let muscle = Muscle(rawValue: name) { load[muscle, default: 0] += value }
        }
        return MuscleIntensities.heatmap(load)
    }

    struct RecordRow: Identifiable, Equatable {
        let setId: UUID
        let exercise: String
        let kind: RecordKind
        let valueText: String
        /// One set can break more than one record.
        var id: String { "\(setId)-\(kind.rawValue)" }
    }

    var recordRows: [RecordRow] {
        summary.records.map { hit in
            RecordRow(
                setId: hit.setId, exercise: names[hit.ref] ?? "—", kind: hit.kind, valueText: recordValue(hit)
            )
        }
    }

    private func recordValue(_ hit: PersonalRecordHit) -> String {
        switch hit.kind {
        case .weight, .e1rm, .volume:
            "\(Self.number(unit.value(fromKilograms: hit.value), separator: decimalSeparator)) \(unit.symbol)"
        case .reps:
            Self.number(hit.value, separator: decimalSeparator)
        }
    }

    struct Change: Equatable {
        let text: String
        let direction: ChangeDirection
    }

    /// "+1,200 kg (+12%)" against the previous comparable workout ("+6 reps" when neither had a weight); nil for a first
    /// workout.
    var volumeChange: Change? {
        guard let comparison = summary.comparison else { return nil }
        if summary.totalVolumeKg == 0, comparison.volumeDeltaKg == 0 {
            let delta = comparison.repetitionsDelta
            let count = LocalizedText.string("history.reps %lld", locale: Locale(identifier: language), abs(delta))
            return Change(text: (delta > 0 ? "+" : delta < 0 ? "−" : "") + count, direction: delta > 0 ? .up : delta < 0 ? .down : .flat)
        }
        let delta = unit.value(fromKilograms: comparison.volumeDeltaKg)
        let sign = delta > 0 ? "+" : delta < 0 ? "−" : ""
        var text = "\(sign)\(Self.number(abs(delta), separator: decimalSeparator, maxFraction: 0)) \(unit.symbol)"
        if let percent = comparison.volumePercent {
            text += " (\(PercentFormat.text(percent, maxFraction: 0, locale: Locale(identifier: language))))"
        }
        return Change(text: text, direction: delta > 0 ? .up : delta < 0 ? .down : .flat)
    }

    /// The card of this workout: the photograph of the day, the total and what it was made of.
    func shareContent(locale: Locale) -> ShareCardContent {
        var stats = [
            ShareCardContent.Stat(label: "summary.duration", value: durationText),
            ShareCardContent.Stat(label: "summary.sets", value: "\(summary.setCount)"),
            ShareCardContent.Stat(label: "summary.exercises", value: "\(summary.exerciseCount)"),
        ]
        if !recordRows.isEmpty { stats[2] = ShareCardContent.Stat(label: "share.stat.records", value: "\(recordRows.count)") }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return .workout(
            title: cleanName.isEmpty ? ShareLocalized.string("summary.headline", locale: locale) : cleanName, total: totalText(total),
            detail: sameWeight?.string(locale: locale) ?? (liftsWeight ? nil : ShareLocalized.string("summary.reps.done", locale: locale)),
            stats: stats, art: art, muscles: muscleIntensities
        )
    }

    // MARK: Coach comment (P083)

    /// Asks for the comment once. Any failure hides the section instead of showing an error.
    func loadComment() async {
        guard let comments, comment == .hidden, await comments.mightCommentOnWorkout(language: language) else { return }
        comment = .loading
        let digest = CoachDigestBuilder.workout(summary, workout: workout, names: names)
        if let written = await comments.workoutComment(digest, language: language) {
            comment = .ready(written)
        } else {
            comment = .hidden
        }
    }

    // MARK: Saving

    /// Writes the name, note and feeling. Returns whether it worked (the screen stays open otherwise).
    func save() async -> Bool {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await repository.updateDetails(
                id: workout.id, name: cleanName.isEmpty ? nil : cleanName, notes: cleanNotes.isEmpty ? nil : cleanNotes
            )
            try await repository.setRating(id: workout.id, rating: rating)
            return true
        } catch {
            errorKey = "workout.error.generic"
            return false
        }
    }

    func clearError() { errorKey = nil }

    static func number(_ value: Double, separator: String, maxFraction: Int = 1) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.decimalSeparator = separator
        formatter.groupingSeparator = separator == "," ? "." : ","
        formatter.usesGroupingSeparator = true
        formatter.groupingSize = 3
        formatter.maximumFractionDigits = maxFraction
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "0"
    }
}
