import Foundation
import Observation
import StrengthKit

/// The active workout engine (P035): a UI-free state machine over `WorkoutRepository`.
///
/// - Every operation is written to SwiftData before it returns; `workout` is then re-read from the store, so the
///   in-memory state never drifts from what survives an app kill. `restore()` brings the active workout back.
/// - Elapsed time is `now - startedAt` from the injected clock; nothing ticks in the background.
/// - The active workout is sync-locked (`WorkoutSnapshot.isSyncLocked`) until it is finished or cancelled.
@MainActor
@Observable
public final class WorkoutSession {
    public enum Phase: Equatable, Sendable {
        /// No workout yet (call `restore`, `startEmpty` or `start(routineId:dayId:)`).
        case idle
        case active
        case finished(WorkoutSnapshot)
        /// Finished without a single completed set: nothing was kept.
        case discarded
        case cancelled
    }

    public enum FinishResult: Equatable, Sendable {
        case finished(WorkoutSnapshot)
        case discarded
    }

    public let userId: UUID
    public private(set) var phase: Phase = .idle
    /// The active workout as stored; `nil` unless `phase == .active`.
    public private(set) var workout: WorkoutSnapshot?
    /// "Last time" values per workout exercise id: the completed sets of the exercise's previous finished session.
    public private(set) var previous: [UUID: [SetInput]] = [:]
    /// Rest seconds the routine plans per workout exercise id (only for workouts started from a routine day).
    public private(set) var programRest: [UUID: Int] = [:]

    /// The set ticked last since the app started; decides which one is next (`WorkoutOrder`).
    public private(set) var lastCompletedSet: UUID?
    /// Sets in the order they are done.
    public var order: WorkoutOrder? { workout.map { WorkoutOrder($0, lastCompleted: lastCompletedSet) } }

    /// The progression engine's next-session target per workout exercise id (P043), with the reason it was chosen.
    /// Missing when the exercise has no history yet.
    public private(set) var suggestions: [UUID: ProgressionSuggestion] = [:]
    /// Plate step and exercise classification the engine needs; the app sets it from the user's unit and the catalog.
    public var progression = ProgressionContext()

    @ObservationIgnored private var setAside: [UUID: ProgressionLookup.Result] = [:]
    @ObservationIgnored let workouts: any WorkoutRepository
    @ObservationIgnored private let routines: (any RoutineRepository)?
    @ObservationIgnored private let records: (any PersonalRecordDetecting)?
    @ObservationIgnored private let clock: @Sendable () -> Date
    @ObservationIgnored private var subscribers: [UUID: AsyncStream<WorkoutEvent>.Continuation] = [:]

    public init(
        userId: UUID, workouts: any WorkoutRepository, routines: (any RoutineRepository)? = nil,
        records: (any PersonalRecordDetecting)? = nil, clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.userId = userId
        self.workouts = workouts
        self.routines = routines
        self.records = records
        self.clock = clock
    }

    // MARK: Events

    /// A new stream of events; each subscriber gets every event sent after it subscribed.
    public func events() -> AsyncStream<WorkoutEvent> {
        let (stream, continuation) = AsyncStream<WorkoutEvent>.makeStream()
        let key = UUID()
        subscribers[key] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.subscribers[key] = nil }
        }
        return stream
    }

    private func send(_ event: WorkoutEvent) {
        for continuation in subscribers.values { continuation.yield(event) }
    }

    // MARK: Time

    /// Time since the start, from the clock (`date` defaults to now). Zero when no workout is active.
    public func elapsed(at date: Date? = nil) -> TimeInterval {
        if case .finished(let finished) = phase { return max(0, finished.duration ?? 0) }
        guard let workout, phase == .active else { return 0 }
        return max(0, (date ?? clock()).timeIntervalSince(workout.startedAt))
    }

    // MARK: Start and recovery

    /// Picks up the user's active workout from the store (after an app kill). Returns whether one was found.
    @discardableResult
    public func restore() async throws -> Bool {
        guard let active = try await workouts.activeWorkout(userId: userId) else { return false }
        workout = active
        phase = .active
        previous = [:]
        suggestions = [:]
        programRest = [:]
        let targets = try await programTargets(
            for: active.exercises.map(\.ref), routineId: active.routineId, dayId: active.routineDayId
        )
        for (exercise, target) in zip(active.exercises, targets) {
            programRest[exercise.id] = target?.restSeconds
        }
        for (exercise, target) in zip(active.exercises, targets) {
            let found = try await lookup(exercise.ref, target: target)
            previous[exercise.id] = found.last
            suggestions[exercise.id] = found.suggestion
        }
        return true
    }

    /// Starts an empty workout.
    public func startEmpty(name: String? = nil) async throws {
        try await ensureCanStart()
        let started = try await workouts.start(
            WorkoutDraft(name: name, startedAt: clock(), source: .manual), userId: userId
        )
        workout = started
        previous = [:]
        suggestions = [:]
        programRest = [:]
        phase = .active
    }

    /// Starts a workout from a routine day: one exercise per routine row, sets pre-filled from the row's targets and
    /// last time's values (`WorkoutPrefill`).
    public func start(routineId: UUID, dayId: UUID) async throws {
        try await ensureCanStart()
        guard let routine = try await routines?.routine(id: routineId),
              let day = routine.days.first(where: { $0.id == dayId })
        else { throw WorkoutSessionError.unknownRoutineDay }
        var drafts: [WorkoutExerciseDraft] = []
        var found: [ProgressionLookup.Result] = []
        for row in day.exercises {
            let entry = try await lookup(row.ref, target: row.input)
            found.append(entry)
            drafts.append(
                WorkoutExerciseDraft(
                    ref: row.ref, supersetGroup: row.input.supersetGroup,
                    sets: prefill(row.ref, target: row.input, found: entry)
                )
            )
        }
        let started = try await workouts.start(
            WorkoutDraft(
                name: day.name, startedAt: clock(), routineId: routineId, routineDayId: dayId, source: .routine,
                exercises: drafts
            ),
            userId: userId
        )
        workout = started
        previous = Dictionary(uniqueKeysWithValues: zip(started.exercises.map(\.id), found.map(\.last)))
        suggestions = [:]
        for (exercise, entry) in zip(started.exercises, found) { suggestions[exercise.id] = entry.suggestion }
        programRest = [:]
        for (exercise, row) in zip(started.exercises, day.exercises) {
            programRest[exercise.id] = row.input.restSeconds
        }
        phase = .active
    }

    /// Starts a new workout that repeats a finished one ("Repeat", P042): the same name, routine day and exercises, with
    /// the old weights, reps and set types but nothing completed. Exercises the user no longer has sets for stay.
    public func startRepeating(_ source: WorkoutSnapshot) async throws {
        try await ensureCanStart()
        var drafts: [WorkoutExerciseDraft] = []
        var lastTimes: [[SetInput]] = []
        var found: [ProgressionLookup.Result] = []
        let targets = try await programTargets(
            for: source.exercises.map(\.ref), routineId: source.routineId, dayId: source.routineDayId
        )
        for (exercise, target) in zip(source.exercises, targets) {
            lastTimes.append(try await lastTime(exercise.ref))
            found.append(try await lookup(exercise.ref, target: target))
            let sets = exercise.sets.map(\.input.planned)
            drafts.append(
                WorkoutExerciseDraft(
                    ref: exercise.ref, supersetGroup: exercise.supersetGroup,
                    sets: sets.isEmpty ? prefill(exercise.ref, target: nil, found: .init(last: [], suggestion: nil)) : sets
                )
            )
        }
        let started = try await workouts.start(
            WorkoutDraft(
                name: source.name, startedAt: clock(), routineId: source.routineId, routineDayId: source.routineDayId,
                source: source.routineDayId == nil ? .manual : .routine, exercises: drafts
            ),
            userId: userId
        )
        workout = started
        previous = Dictionary(uniqueKeysWithValues: zip(started.exercises.map(\.id), lastTimes))
        suggestions = [:]
        programRest = [:]
        for ((exercise, entry), target) in zip(zip(started.exercises, found), targets) {
            suggestions[exercise.id] = entry.suggestion
            programRest[exercise.id] = target?.restSeconds
        }
        phase = .active
    }

    /// Refuses a second active workout. An active workout that is in the store but was never picked up (a failed
    /// `restore()`) is adopted first, so it is never shadowed by a new one.
    private func ensureCanStart() async throws {
        if phase == .active { throw WorkoutSessionError.alreadyActive }
        if try await workouts.activeWorkout(userId: userId) != nil {
            try await restore()
            throw WorkoutSessionError.alreadyActive
        }
    }

    /// Changes the rest the program plans for an exercise of this workout, from now on. Returns false when the exercise
    /// does not come from the program; nothing is changed then.
    public func setProgramRest(_ workoutExerciseId: UUID, seconds: Int) async throws -> Bool {
        guard let workout, let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseId }) else { throw activeOr(.unknownExercise) }
        let rows = try await programRows(for: workout.exercises.map(\.ref), routineId: workout.routineId, dayId: workout.routineDayId)
        guard let routines, let row = rows[index] else { return false }
        var input = row.input
        input.restSeconds = seconds
        try await routines.updateExercise(id: row.id, with: input)
        programRest[workoutExerciseId] = seconds
        return true
    }

    private func programTargets(
        for refs: [ExerciseRef], routineId: UUID?, dayId: UUID?
    ) async throws -> [RoutineExerciseInput?] {
        try await programRows(for: refs, routineId: routineId, dayId: dayId).map { $0?.input }
    }

    /// The program rows that belong to `refs`: the first unused one of the same exercise, whatever order the workout is
    /// in by now. Nil entries have no program row.
    private func programRows(
        for refs: [ExerciseRef], routineId: UUID?, dayId: UUID?
    ) async throws -> [RoutineExerciseSnapshot?] {
        var result = [RoutineExerciseSnapshot?](repeating: nil, count: refs.count)
        guard let routineId, let dayId,
              let day = try await routines?.routine(id: routineId)?.days.first(where: { $0.id == dayId })
        else { return result }
        var rows = day.exercises
        for (position, ref) in refs.enumerated() {
            guard let index = rows.firstIndex(where: { $0.ref == ref }) else { continue }
            result[position] = rows.remove(at: index)
        }
        return result
    }

    // MARK: Sets

    /// Completes a set. Returns the personal records it broke (best first), also sent as `.prAchieved` events.
    @discardableResult
    public func completeSet(_ setId: UUID) async throws -> [PersonalRecordHit] {
        let (exercise, set) = try locate(setId)
        guard !set.input.isCompleted else { return [] }
        var input = set.input
        input.isCompleted = true
        try await workouts.updateSet(id: setId, with: input)
        lastCompletedSet = setId
        try await carryForward(input, from: set, in: exercise)
        try await reload()
        send(.setCompleted(workoutExerciseId: exercise.id, setId: setId))
        if let updated = self.exercise(exercise.id), !updated.sets.isEmpty, updated.sets.allSatisfy(\.input.isCompleted) {
            send(.exerciseCompleted(workoutExerciseId: exercise.id))
        }
        guard let records, let workout, let stored = self.set(setId) else { return [] }
        let hits = try await records.records(for: stored, ref: exercise.ref, userId: userId, workoutId: workout.id)
        for hit in hits { send(.prAchieved(hit)) }
        return hits
    }

    /// An exercise done for the first time starts without a weight (and, outside a program, without reps). Its first
    /// completed set fills what is still zero in the open working sets after it, so the same numbers are not typed
    /// again. An exercise with history is left alone: its zeros are body weight, not gaps. What counts is the history the
    /// sets were filled from: on a new phone the older workouts may arrive while this one is running.
    private func carryForward(_ done: SetInput, from set: SetSnapshot, in exercise: WorkoutExerciseSnapshot) async throws {
        guard done.setType == .working, done.hasWork, let index = exercise.sets.firstIndex(where: { $0.id == set.id }) else { return }
        let gaps = exercise.sets[(index + 1)...].filter {
            $0.input.setType == .working && !$0.input.isCompleted && $0.input.isTimed == done.isTimed
                && (done.isTimed || $0.input.weightKg == 0 || $0.input.reps == 0)
        }
        guard !gaps.isEmpty, (previous[exercise.id] ?? []).isEmpty else { return }
        for gap in gaps {
            var input = gap.input
            if input.weightKg == 0 { input.weightKg = done.weightKg }
            if done.isTimed { input.durationSeconds = done.durationSeconds } else if input.reps == 0 { input.reps = done.reps }
            if input != gap.input { try await workouts.updateSet(id: gap.id, with: input) }
        }
    }

    /// Undo of `completeSet`.
    public func uncompleteSet(_ setId: UUID) async throws {
        try await editSet(setId) { $0.isCompleted = false }
    }

    public func setWeight(_ setId: UUID, kg: Double) async throws {
        try await editSet(setId) { $0.weightKg = kg }
    }

    public func setReps(_ setId: UUID, reps: Int) async throws {
        try await editSet(setId) { $0.reps = reps }
    }

    public func setDuration(_ setId: UUID, seconds: Int) async throws {
        try await editSet(setId) {
            $0.durationSeconds = seconds
            $0.reps = 0
        }
    }

    /// Half steps are kept (see `SetInput.repsLeft`).
    public func setRir(_ setId: UUID, rir: Double?) async throws {
        try await editSet(setId) { $0.repsLeft = rir }
    }

    public func setType(_ setId: UUID, to type: SetType) async throws {
        try await editSet(setId) { $0.setType = type }
    }

    /// Any change to one set's values (validated by the repository; invalid values throw and change nothing).
    public func editSet(_ setId: UUID, _ change: (inout SetInput) -> Void) async throws {
        let (exercise, set) = try locate(setId)
        var input = set.input
        change(&input)
        guard input != set.input else { return }
        try await workouts.updateSet(id: setId, with: input)
        try await reload()
        if set.input.countsForScore || input.countsForScore { try await recordsChanged(exercise.ref) }
    }

    /// History of the exercise changed: let the record engine rebuild its records.
    private func recordsChanged(_ ref: ExerciseRef) async throws {
        try await records?.exerciseChanged(ref: ref, userId: userId)
    }

    /// Appends a set copied from the exercise's last one (not completed).
    @discardableResult
    public func addSet(to workoutExerciseId: UUID) async throws -> UUID {
        guard let exercise = exercise(workoutExerciseId) else { throw activeOr(.unknownExercise) }
        let added = try await workouts.addSet(
            workoutExerciseId: workoutExerciseId, input: WorkoutPrefill.nextSet(after: exercise.sets.map(\.input))
        )
        try await reload()
        return added.id
    }

    /// Puts warm-up sets (not completed) in front of the exercise's existing sets. Existing sets keep their values and
    /// completion; they only move down, so the stored order stays warm-ups first.
    public func insertWarmups(_ warmups: [SetInput], into workoutExerciseId: UUID) async throws {
        guard exercise(workoutExerciseId) != nil else { throw activeOr(.unknownExercise) }
        guard !warmups.isEmpty else { return }
        try await workouts.insertSetsFirst(workoutExerciseId: workoutExerciseId, inputs: warmups.map { input in
            var input = input
            input.setType = .warmup
            input.isCompleted = false
            return input
        })
        try await reload()
    }

    /// Removes a set; removing the last one leaves the exercise in place with no sets.
    public func removeSet(_ setId: UUID) async throws {
        let (exercise, set) = try locate(setId)
        try await workouts.removeSet(id: setId)
        try await reload()
        if set.input.countsForScore { try await recordsChanged(exercise.ref) }
    }

    /// Undo of `removeSet`.
    public func restoreSet(_ setId: UUID) async throws {
        guard phase == .active else { throw WorkoutSessionError.notActive }
        try await workouts.restoreSet(id: setId)
        try await reload()
        if let (exercise, set) = try? locate(setId), set.input.countsForScore { try await recordsChanged(exercise.ref) }
    }

    // MARK: Exercises

    /// Appends an exercise with sets pre-filled from last time.
    @discardableResult
    public func addExercise(_ ref: ExerciseRef) async throws -> UUID {
        guard let workout, phase == .active else { throw WorkoutSessionError.notActive }
        return try await insertExercise(ref, into: workout.id)
    }

    public func removeExercise(_ workoutExerciseId: UUID) async throws {
        guard let removed = exercise(workoutExerciseId) else { throw activeOr(.unknownExercise) }
        try await workouts.removeExercise(id: workoutExerciseId)
        setAsideGuides(of: workoutExerciseId)
        try await reload()
        if removed.sets.contains(where: \.input.countsForScore) { try await recordsChanged(removed.ref) }
    }

    /// Swaps an exercise for another at the same position; its sets are replaced by the new exercise's pre-fill.
    @discardableResult
    public func replaceExercise(_ workoutExerciseId: UUID, with ref: ExerciseRef) async throws -> UUID {
        guard let workout, let old = exercise(workoutExerciseId) else { throw activeOr(.unknownExercise) }
        let newId = try await insertExercise(ref, into: workout.id, supersetGroup: old.supersetGroup)
        try await workouts.updateExerciseNotes(id: newId, notes: old.notes)
        try await workouts.removeExercise(id: workoutExerciseId)
        try await workouts.moveExercise(id: newId, to: old.position)
        setAsideGuides(of: workoutExerciseId)
        try await reload()
        if old.sets.contains(where: \.input.countsForScore) { try await recordsChanged(old.ref) }
        return newId
    }

    /// Undo of `removeExercise`, or with `replacement` of `replaceExercise`: the exercise is back in its place with its
    /// sets, and the one that took over is gone.
    public func restoreExercise(_ workoutExerciseId: UUID, replacement: UUID? = nil) async throws {
        guard phase == .active else { throw WorkoutSessionError.notActive }
        if let replacement, exercise(replacement) != nil { try await removeExercise(replacement) }
        try await workouts.restoreExercise(id: workoutExerciseId)
        try await reload()
        guard let restored = exercise(workoutExerciseId) else { throw activeOr(.unknownExercise) }
        let guides = setAside.removeValue(forKey: workoutExerciseId)
        previous[workoutExerciseId] = guides?.last
        suggestions[workoutExerciseId] = guides?.suggestion
        if restored.sets.contains(where: \.input.countsForScore) { try await recordsChanged(restored.ref) }
    }

    /// Keeps "last time" and the target of an exercise that is leaving, in case it is brought back.
    private func setAsideGuides(of id: UUID) {
        setAside[id] = ProgressionLookup.Result(last: previous[id] ?? [], suggestion: suggestions[id])
        previous[id] = nil
        suggestions[id] = nil
    }

    public func moveExercise(_ workoutExerciseId: UUID, to position: Int) async throws {
        guard exercise(workoutExerciseId) != nil else { throw activeOr(.unknownExercise) }
        try await workouts.moveExercise(id: workoutExerciseId, to: position)
        try await reload()
        try await tidySupersets()
    }

    public func setExerciseNotes(_ workoutExerciseId: UUID, notes: String?) async throws {
        guard exercise(workoutExerciseId) != nil else { throw activeOr(.unknownExercise) }
        try await workouts.updateExerciseNotes(id: workoutExerciseId, notes: Self.clean(notes))
        try await reload()
    }

    public func setNotes(_ notes: String?) async throws {
        guard let workout, phase == .active else { throw WorkoutSessionError.notActive }
        try await workouts.updateDetails(id: workout.id, name: workout.name, notes: Self.clean(notes))
        try await reload()
    }

    // MARK: End

    /// What `workout` broke, read from the stored history. Nil without a record service.
    public func recordsBroken(in workout: WorkoutSnapshot) async -> [PersonalRecordHit]? {
        try? await records?.records(in: workout)
    }

    /// Ends the workout. With `dropIncomplete` (default) sets that were never completed are removed first, and so are
    /// exercises left without sets. A workout without any completed set is discarded (soft-deleted) instead.
    @discardableResult
    public func finish(dropIncomplete: Bool = true, endedAt: Date? = nil) async throws -> FinishResult {
        guard let workout, phase == .active else { throw WorkoutSessionError.notActive }
        let completed = workout.exercises.flatMap(\.sets).filter(\.input.isCompleted)
        guard !completed.isEmpty else {
            try await workouts.delete(id: workout.id)
            end(.discarded)
            return .discarded
        }
        if dropIncomplete {
            for exercise in workout.exercises {
                let open = exercise.sets.filter { !$0.input.isCompleted }
                if open.count == exercise.sets.count {
                    try await workouts.removeExercise(id: exercise.id)
                } else {
                    for entry in open { try await workouts.removeSet(id: entry.id) }
                }
            }
        }
        let finished = try await workouts.finish(id: workout.id, at: max(endedAt ?? clock(), workout.startedAt))
        end(.finished(finished))
        send(.workoutFinished(finished))
        return .finished(finished)
    }

    /// A workout nobody touched for this long was most likely forgotten.
    public static let staleAfter: TimeInterval = 4 * 3600

    /// When the workout was last worked on: its newest completed set, else its start.
    public var lastActivity: Date? {
        guard let workout, phase == .active else { return nil }
        let times = workout.exercises.flatMap(\.sets).filter(\.input.isCompleted).compactMap(\.updatedAt)
        return max(times.max() ?? workout.startedAt, workout.startedAt)
    }

    /// True for an active workout whose last activity is older than `staleAfter` (offered "finish at last set / discard").
    public var isStale: Bool {
        guard let last = lastActivity else { return false }
        return clock().timeIntervalSince(last) > Self.staleAfter
    }

    /// Finishes a forgotten workout at the time of its last activity, so duration and Health data stay honest.
    public func finishAtLastActivity() async throws -> FinishResult {
        try await finish(endedAt: lastActivity)
    }

    /// Throws the workout away (soft delete with its exercises and sets).
    public func cancel() async throws {
        guard let workout, phase == .active else { throw WorkoutSessionError.notActive }
        try await workouts.delete(id: workout.id)
        end(.cancelled)
        for ref in Set(workout.exercises.filter { $0.sets.contains(where: \.input.countsForScore) }.map(\.ref)) {
            try await recordsChanged(ref)
        }
    }

    private func end(_ phase: Phase) {
        self.phase = phase
        setAside = [:]
        lastCompletedSet = nil
        workout = nil
        previous = [:]
        suggestions = [:]
        programRest = [:]
    }

    // MARK: Helpers

    private func insertExercise(_ ref: ExerciseRef, into workoutId: UUID, supersetGroup: Int? = nil) async throws -> UUID {
        let found = try await lookup(ref, target: nil)
        let row = try await workouts.addExercise(workoutId: workoutId, ref: ref, supersetGroup: supersetGroup)
        for input in prefill(ref, target: nil, found: found) {
            try await workouts.addSet(workoutExerciseId: row.id, input: input)
        }
        previous[row.id] = found.last
        suggestions[row.id] = found.suggestion
        try await reload()
        return row.id
    }

    private func prefill(_ ref: ExerciseRef, target: RoutineExerciseInput?, found: ProgressionLookup.Result) -> [SetInput] {
        progression.isTimed(ref) ? WorkoutPrefill.holds(target: target, last: found.last)
            : WorkoutPrefill.sets(target: target, last: found.last, suggestion: found.suggestion)
    }

    private func lastTime(_ ref: ExerciseRef) async throws -> [SetInput] {
        try await workouts.lastSets(userId: userId, ref: ref).map(\.input)
    }

    /// Last time's completed sets plus the progression engine's target built from the recent sessions.
    private func lookup(_ ref: ExerciseRef, target: RoutineExerciseInput?) async throws -> ProgressionLookup.Result {
        try await ProgressionLookup(userId: userId, workouts: workouts, progression: progression)(ref, target: target)
    }

    func reload() async throws {
        guard let id = workout?.id else { return }
        workout = try await workouts.workout(id: id)
    }

    public func exercise(_ id: UUID) -> WorkoutExerciseSnapshot? {
        guard phase == .active else { return nil }
        return workout?.exercises.first { $0.id == id }
    }

    public func set(_ id: UUID) -> SetSnapshot? {
        guard phase == .active else { return nil }
        return workout?.exercises.lazy.flatMap(\.sets).first { $0.id == id }
    }

    private func locate(_ setId: UUID) throws -> (WorkoutExerciseSnapshot, SetSnapshot) {
        guard phase == .active, let workout else { throw WorkoutSessionError.notActive }
        for exercise in workout.exercises {
            if let set = exercise.sets.first(where: { $0.id == setId }) { return (exercise, set) }
        }
        throw WorkoutSessionError.unknownSet
    }

    func activeOr(_ error: WorkoutSessionError) -> WorkoutSessionError {
        phase == .active ? error : .notActive
    }

    private static func clean(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == false ? trimmed : nil
    }
}

/// What the progression engine needs from the app: the smallest loadable step and how big a jump each exercise takes.
public struct ProgressionContext: Sendable {
    public var roundingStepKg: Double
    public var loadClass: @Sendable (ExerciseRef) -> LoadClass
    /// Held for a time instead of repeated (plank).
    public var isTimed: @Sendable (ExerciseRef) -> Bool

    public init(
        roundingStepKg: Double = 2.5, loadClass: @escaping @Sendable (ExerciseRef) -> LoadClass = { _ in .upperCompound },
        isTimed: @escaping @Sendable (ExerciseRef) -> Bool = { _ in false }
    ) {
        self.roundingStepKg = roundingStepKg
        self.loadClass = loadClass
        self.isTimed = isTimed
    }
}
