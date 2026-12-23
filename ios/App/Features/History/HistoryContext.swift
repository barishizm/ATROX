import DataKit
import Foundation
import Observation
import StrengthKit

/// What the history screens (P042) share: the user's repositories, the editor that keeps records true, display
/// settings and the exercise names. Built by `AppContainer.makeHistoryContext()`.
struct HistoryContext: Sendable {
    let userId: UUID
    let workouts: any WorkoutRepository
    let editor: WorkoutHistoryEditor
    let routines: any RoutineRepository
    let records: SwiftDataPersonalRecordService
    let unit: WeightUnit
    let locale: Locale
    let languageCode: String
    /// Exercise id (catalog slug or custom UUID string) → name in the app language.
    let loadNames: @Sendable () async -> [String: String]
    /// Held for a time instead of repeated (plank).
    var isTimed: @Sendable (ExerciseRef) -> Bool = { _ in false }

    func weightText(_ kg: Double) -> String { WeightFormat.string(kilograms: kg, unit: unit, locale: locale) }

    func totalText(_ kg: Double) -> String { WeightFormat.total(kilograms: kg, unit: unit, locale: locale) }

    /// "100 kg × 5" for a set, "× 12" for one without a weight.
    func setText(_ input: SetInput) -> String {
        input.text(load: loadText)
    }

    /// "5,400 kg", or "90 reps" for a workout of bodyweight exercises, whose volume in kilograms would read 0.
    func title(of workout: WorkoutSnapshot) -> String {
        workout.name ?? LocalizedText.text(workout.isTold ? "workout.title.told" : "workout.title.default", locale: locale)
    }

    func volumeText(of workout: WorkoutSnapshot) -> String {
        let volume = WorkoutSummary.volume(of: workout)
        guard volume == 0 else { return totalText(volume) }
        return LocalizedText.string("history.reps %lld", locale: locale, WorkoutSummary.repetitions(of: workout))
    }

    private func loadText(_ kg: Double) -> String { WeightFormat.load(kilograms: kg, unit: unit, locale: locale) }

    /// The next session's target of an exercise: "62,5 kg × 8", or "× 12" for a bodyweight movement.
    func targetText(_ suggestion: ProgressionSuggestion) -> String {
        suggestion.weightKg > 0 ? "\(loadText(suggestion.weightKg)) × \(suggestion.reps)" : "× \(suggestion.reps)"
    }

    /// "1 h 05 min" / "42 min", in the language of the app.
    func durationText(_ seconds: TimeInterval) -> String {
        let minutes = max(0, Int((seconds / 60).rounded()))
        return minutes >= 60
            ? LocalizedText.string("history.duration.hours %lld %@", locale: locale, minutes / 60, String(format: "%02d", minutes % 60))
            : LocalizedText.string("history.duration.minutes %lld", locale: locale, minutes)
    }

    static func id(of ref: ExerciseRef) -> String {
        switch ref {
        case .catalog(let id): id
        case .custom(let id): id.uuidString
        }
    }
}

/// Changes to the history that other screens need to hear about: a version counter (lists reload when it moves) and
/// the delete that can still be undone.
@MainActor
@Observable
final class HistoryEvents {
    struct PendingUndo: Identifiable, Equatable {
        let id: UUID
        let title: String
    }

    private(set) var version = 0
    var undo: PendingUndo?

    func changed() { version += 1 }
}
