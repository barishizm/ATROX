import DataKit
import Foundation

/// What to ask the user when they tap Finish (P041).
enum FinishPrompt: Equatable {
    /// Everything is done: the usual "finish workout?".
    case confirm
    /// Some sets were never completed: "Delete and finish" / "Go back".
    case openSets(Int)
    /// Shorter than two minutes: save it? (`open` sets would be deleted.)
    case short(open: Int)
    /// Not a single completed set: only discarding is possible.
    case empty
}

extension ActiveWorkoutModel {
    func finishPrompt() -> FinishPrompt {
        guard let workout = session.workout else { return .confirm }
        let assessment = FinishAssessment(workout: workout, now: workout.startedAt.addingTimeInterval(session.elapsed()))
        if assessment.isEmpty { return .empty }
        if assessment.isShort { return .short(open: assessment.incompleteSets) }
        return assessment.hasOpenSets ? .openSets(assessment.incompleteSets) : .confirm
    }

    /// Records the finished workout really broke, asked of the history once more: a set corrected after it was ticked no
    /// longer counts with its first value, and a record broken before the app was closed is not forgotten. A jump the
    /// person said "yes" to is a record like any other.
    func summaryRecords(for workout: WorkoutSnapshot) async -> [PersonalRecordHit] {
        guard let hits = await session.recordsBroken(in: workout) else { return [] }
        let inputs = Dictionary(workout.exercises.flatMap(\.sets).map { ($0.id, $0.input) }, uniquingKeysWith: { first, _ in first })
        return hits.map { hit in
            guard hit.needsConfirmation, let said = confirmedSets[hit.setId], said == inputs[hit.setId] else { return hit }
            return PersonalRecordHit(ref: hit.ref, kind: hit.kind, value: hit.value, setId: hit.setId, previousValue: hit.previousValue)
        }
    }

    /// Display names of the workout's exercises (for the summary screen).
    func exerciseNames(of workout: WorkoutSnapshot) -> [ExerciseRef: String] {
        Dictionary(workout.exercises.map { ($0.ref, name(of: $0.ref)) }, uniquingKeysWith: { first, _ in first })
    }
}
