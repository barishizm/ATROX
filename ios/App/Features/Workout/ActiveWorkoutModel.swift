import DataKit
import DesignSystem
import Foundation
import Observation
import StrengthKit

/// Screen state of the active workout (P036): turns `WorkoutSession` snapshots into display rows and drives the
/// numeric keypad. Every change is written through the session (and so to SwiftData) immediately.
@MainActor
@Observable
final class ActiveWorkoutModel {
    struct SetRow: Identifiable, Equatable {
        let id: UUID
        let exerciseId: UUID
        let type: SetType
        /// "1", "2" … for working sets; "W" / "D" / "F" for warm-up, drop and failure sets.
        let badge: String
        let weightText: String
        /// Repetitions, or how long the set was held.
        let repsText: String
        var isTimed = false
        /// "Last time" for this set, e.g. "80 × 8"; nil when there is no history.
        let previousText: String?
        /// Repetitions left, in half steps.
        let rir: Double?
        let isCompleted: Bool
        /// The most important record this completed set broke (weight > e1RM > volume > reps); nil if none.
        var record: RecordKind?
        /// Done with a weight, and nobody has said which yet.
        var lacksWeight = false
        /// Nothing entered yet; zero repetitions are not a set.
        var isBlank: Bool { !isCompleted && repsText == "0" }
    }

    /// A record shown on a set. It holds only while the set still has the values that earned it.
    struct RecordBadge {
        let kind: RecordKind
        let input: SetInput
    }

    struct ExerciseCard: Identifiable, Equatable {
        let id: UUID
        let ref: ExerciseRef
        let name: String
        let notes: String?
        let supersetGroup: Int?
        let rows: [SetRow]
        /// One sentence explaining the pre-filled target (P043); nil without history.
        var suggestionText: String?
        /// Why the numbers in the boxes are what they are, in a few words; the full sentence is for VoiceOver.
        var hintText: String?
    }

    /// A catalog or custom exercise with its movement pattern (for "similar" suggestions).
    struct CatalogEntry: Sendable {
        let item: ExerciseListItem
        let pattern: String?
        /// "compound" / "isolation" (catalog); decides the default rest.
        var mechanic: String?
    }

    struct Editing: Equatable {
        let setId: UUID
        var keypad: WorkoutKeypad
        /// The RIR on the scale above the keys; it follows the finger and is written when that is lifted.
        var rir: Double?
    }

    let session: WorkoutSession
    private(set) var unit: WeightUnit
    /// Starts a rest countdown when a set is completed; read each time, so the switch in Settings counts at once.
    @ObservationIgnored private let autoStartsRest: () -> Bool
    @ObservationIgnored private let restBase: () -> Int
    let rest: RestTimerController
    /// Rest times picked for exercises outside a program.
    var restTimes: RestTimes?
    private(set) var editing: Editing?
    /// Sets whose weight field has been open: a zero left there is meant.
    @ObservationIgnored private var seenWeight: Set<UUID> = []
    /// An e1RM record that jumped more than 12% above the previous best, waiting for "Did you enter this set correctly?".
    var recordToConfirm: PersonalRecordHit?
    /// Counts the celebrated records of this session.
    var recordCelebrations = 0
    @ObservationIgnored var recordBadges: [UUID: RecordBadge] = [:]
    /// Sets far above everything before them that the person said "yes" to, with the values they said it about.
    @ObservationIgnored var confirmedSets: [UUID: SetInput] = [:]
    /// The last removal, offered back for a few seconds.
    var undo: Undo?
    /// Localization key of the last failed action, shown once.
    var errorKey: String?

    /// "Yes, it's right" about a set far above everything before it: the score takes it from here on.
    @ObservationIgnored var confirmed: (UUID, SetInput) -> Void = { _, _ in }
    @ObservationIgnored private let itemsProvider: @Sendable () async -> [CatalogEntry]
    @ObservationIgnored private var items: [String: ExerciseListItem] = [:]
    @ObservationIgnored private var patterns: [String: String] = [:]
    @ObservationIgnored private var mechanics: [String: String] = [:]
    private(set) var languageCode: String
    private(set) var decimalSeparator: String
    var locale: Locale { Locale(identifier: languageCode) }

    init(
        session: WorkoutSession, unit: WeightUnit, autoStartsRest: @escaping @autoclosure () -> Bool = true,
        restBase: @escaping @autoclosure () -> Int = RestDefaults.compoundSeconds,
        rest: RestTimerController? = nil, languageCode: String = "en",
        decimalSeparator: String = ".", itemsProvider: @escaping @Sendable () async -> [CatalogEntry]
    ) {
        self.session = session
        self.unit = unit
        self.autoStartsRest = autoStartsRest
        self.restBase = restBase
        self.rest = rest ?? RestTimerController(notifications: FakeNotificationService(status: .denied))
        self.languageCode = languageCode
        self.decimalSeparator = decimalSeparator
        self.itemsProvider = itemsProvider
    }

    func load() async {
        let fetched = await itemsProvider()
        items = Dictionary(fetched.map { ($0.item.id, $0.item) }, uniquingKeysWith: { first, _ in first })
        patterns = Dictionary(
            fetched.compactMap { entry in entry.pattern.map { (entry.item.id, $0) } }, uniquingKeysWith: { first, _ in first }
        )
        mechanics = Dictionary(
            fetched.compactMap { entry in entry.mechanic.map { (entry.item.id, $0) } }, uniquingKeysWith: { first, _ in first }
        )
    }

    /// The unit or language was changed in Settings. A number being typed is kept as what it was typed as.
    func show(unit: WeightUnit, languageCode: String, decimalSeparator: String) async {
        if editing != nil { await dismissKeypad() }
        self.unit = unit
        self.languageCode = languageCode
        self.decimalSeparator = decimalSeparator
    }

    // MARK: Display

    var isActive: Bool { session.phase == .active }
    var plateStep: Double { PlateRounding.step(for: unit) }

    var title: String { shownWorkout?.name ?? "" }

    var cards: [ExerciseCard] {
        guard let workout = shownWorkout else { return [] }
        return workout.exercises.map { exercise in
            let last = session.previous[exercise.id] ?? []
            var working = 0
            let rows = exercise.sets.enumerated().map { index, entry -> SetRow in
                if entry.input.setType == .working { working += 1 }
                return SetRow(
                    id: entry.id, exerciseId: exercise.id, type: entry.input.setType,
                    badge: Self.badge(entry.input.setType, workingNumber: working),
                    weightText: weightText(kg: entry.input.weightKg), repsText: entry.input.workText, isTimed: entry.input.isTimed,
                    previousText: Self.lastTimeSet(types: exercise.sets.map(\.input.setType), at: index, in: last).map(previousText),
                    rir: entry.input.repsLeft, isCompleted: entry.input.isCompleted, record: recordBadge(for: entry),
                    lacksWeight: !entry.input.isCompleted && lacksWeight(entry.id)
                )
            }
            return ExerciseCard(
                id: exercise.id, ref: exercise.ref, name: name(of: exercise.ref), notes: exercise.notes,
                supersetGroup: exercise.supersetGroup, rows: rows,
                suggestionText: session.suggestions[exercise.id].map(suggestionText(for:)),
                hintText: session.suggestions[exercise.id].map(hintText(for:))
            )
        }
    }

    /// The exercises on screen and the sets of each, in order: for whatever needs no more than that. `cards` writes every text
    /// of every exercise each time it is asked for.
    var exerciseIds: [UUID] { shownWorkout?.exercises.map(\.id) ?? [] }
    var setIds: [[UUID]] { shownWorkout?.exercises.map { $0.sets.map(\.id) } ?? [] }

    /// The workout on screen. A finished one stays until its summary has taken over: an empty workout in between reads as
    /// if everything were lost.
    private var shownWorkout: WorkoutSnapshot? {
        switch session.phase {
        case .active: session.workout
        case .finished(let workout): workout
        default: nil
        }
    }

    var completedSetCount: Int {
        shownWorkout?.exercises.flatMap(\.sets).filter(\.input.isCompleted).count ?? 0
    }

    var totalSetCount: Int { shownWorkout?.exercises.flatMap(\.sets).count ?? 0 }
    var allSetsAreDone: Bool { totalSetCount > 0 && completedSetCount == totalSetCount }

    func exerciseId(ofSet setId: UUID) -> UUID? {
        session.workout?.exercises.first { $0.sets.contains { $0.id == setId } }?.id
    }

    func name(of ref: ExerciseRef) -> String {
        items[Self.id(of: ref)]?.name(languageCode: languageCode) ?? "—"
    }

    func item(of ref: ExerciseRef) -> ExerciseListItem? { items[Self.id(of: ref)] }

    static func id(of ref: ExerciseRef) -> String {
        switch ref {
        case .catalog(let id): id
        case .custom(let id): id.uuidString
        }
    }

    static func badge(_ type: SetType, workingNumber: Int) -> String {
        switch type {
        case .working: String(workingNumber)
        case .warmup: "W"
        case .drop: "D"
        case .failure: "F"
        }
    }

    /// Stored kg → text in the display unit, without the unit symbol ("82.5").
    func weightText(kg: Double) -> String {
        WorkoutKeypad.format(unit.loadValue(fromKilograms: kg), field: .weight)
            .replacingOccurrences(of: ".", with: decimalSeparator)
    }

    // MARK: Completing

    /// The Lock Screen's button: completes the set, never takes one back.
    func completeFromLockScreen(_ setId: UUID) async {
        guard isActive, session.set(setId)?.input.isCompleted == false else { return }
        await toggleComplete(setId)
    }

    /// Whether a tap on the check completes this set: it takes a done one back, and asks an empty one for its numbers.
    func willComplete(_ setId: UUID) -> Bool {
        guard let input = session.set(setId)?.input, !input.isCompleted else { return false }
        guard let editing, editing.setId == setId else { return input.hasWork && !lacksWeight(setId) }
        guard keypadIsValid else { return false }
        return editing.keypad.field == .weight ? input.hasWork : !lacksWeight(setId)
    }

    /// Completes a set exactly as shown (the pre-filled values are accepted); completing a done set undoes it.
    func toggleComplete(_ setId: UUID) async {
        // The field of this very set is empty: the planned number behind it is not what was lifted.
        if editing?.setId == setId, !keypadIsValid, session.set(setId)?.input.isCompleted == false { return Haptics.play(.warning) }
        guard await commit() else { return }
        editing = nil
        // Nothing was entered yet: zero repetitions are not a set, and a barbell nobody gave a weight is not 0 kg.
        // The tap asks for the number instead.
        if let input = session.set(setId)?.input, !input.isCompleted, !input.hasWork || lacksWeight(setId) {
            return await beginEditing(setId, field: input.weightKg == 0 && isLoaded(setId) ? .weight : .reps)
        }
        if undoneBy(completing: setId) { undo = nil }
        await run {
            if self.session.set(setId)?.input.isCompleted == true {
                try await self.session.uncompleteSet(setId)
            } else {
                let hits = try await self.session.completeSet(setId)
                self.show(hits, for: setId)
                await self.startRestAfter(setId)
            }
        }
    }

    // MARK: Rest

    /// Sets in the order they are done, supersets in rounds.
    var order: WorkoutOrder? { session.order }

    /// "Bent Over Row, Face Pull": what alternates with this exercise in a superset; nil outside one.
    func partnerNames(of exerciseId: UUID) -> String? {
        guard let order else { return nil }
        let names = order.partners(of: exerciseId).filter { $0 != exerciseId }.compactMap { session.exercise($0) }.map { name(of: $0.ref) }
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    /// The exercise of the set to do now.
    var currentExerciseName: String? {
        order?.currentExercise.flatMap { session.exercise($0) }.map { name(of: $0.ref) }
    }

    /// The set to do now.
    var currentSetId: UUID? { order?.current }

    /// Seconds of rest after a set of this workout exercise: the routine's value, else by movement type.
    func restSeconds(forExercise exerciseId: UUID) -> Int {
        let ref = session.exercise(exerciseId)?.ref
        let mechanic = ref.flatMap { mechanics[Self.id(of: $0)] }
        return RestDefaults.seconds(
            program: session.programRest[exerciseId], chosen: ref.flatMap { restTimes?[$0] }, mechanic: mechanic, base: restBase()
        )
    }

    /// The rest after this exercise from now on, next time too: kept in the program when the exercise comes from one.
    func setRest(_ exerciseId: UUID, seconds: Int) async {
        await run {
            if try await self.session.setProgramRest(exerciseId, seconds: seconds) { return }
            guard let ref = self.session.exercise(exerciseId)?.ref else { return }
            self.restTimes?[ref] = seconds
        }
    }

    /// Starts the countdown after a completed set, unless that was the last open set or the partner of a superset is
    /// up next. A superset rests as long as its longest member asks for.
    private func startRestAfter(_ setId: UUID) async {
        guard let order, order.restsAfter(setId),
              let exercise = session.workout?.exercises.first(where: { $0.sets.contains { $0.id == setId } })
        else {
            // The next set follows at once (or there is none): a rest still running from before would ring into it.
            return await rest.skip()
        }
        guard autoStartsRest() else { return }
        await rest.start(
            seconds: order.partners(of: exercise.id).map(restSeconds(forExercise:)).max() ?? restSeconds(forExercise: exercise.id),
            title: LocalizedText.text("workout.rest.done.title", locale: locale), body: self.nextSetText
        )
    }

    /// The set that follows: whose, and what to lift (nil while its numbers are still empty).
    private var nextUp: (name: String, target: String?)? {
        guard let next = order?.current, let input = session.set(next)?.input,
              let exercise = session.workout?.exercises.first(where: { $0.sets.contains { $0.id == next } }) else { return nil }
        return (name(of: exercise.ref), input.hasWork && !lacksWeight(next) ? targetText(input) : nil)
    }

    /// "Bench Press, 80 kg × 8": what the notification says to do next.
    private var nextSetText: String {
        guard let nextUp, let target = nextUp.target else { return LocalizedText.text("workout.rest.done.body", locale: locale) }
        return "\(nextUp.name), \(target)"
    }

    /// "Next: 80 kg × 8 · Bench Press" in the rest bar: the numbers first, so a long name never pushes them out.
    var upNextText: String? {
        guard let nextUp else { return nil }
        guard let target = nextUp.target else { return LocalizedText.text("workout.rest.upnext.exercise \(nextUp.name)", locale: locale) }
        return LocalizedText.text("workout.rest.upnext \(target) \(nextUp.name)", locale: locale)
    }

    /// What the Lock Screen offers to log, or nil when the numbers have to be filled in first: an exercise done for the
    /// first time has no weight yet, and "0 kg" is not what will be lifted.
    func lockScreenTarget(_ set: SetSnapshot) -> String? {
        guard set.input.hasWork, let exercise = session.workout?.exercises.first(where: { $0.sets.contains { $0.id == set.id } }) else { return nil }
        let isNew = session.previous[exercise.id]?.isEmpty ?? true
        return set.input.weightKg == 0 && isLoaded(set.id) && isNew ? nil : targetText(set.input)
    }

    /// Whether the set's exercise is done with a weight (and not body weight alone).
    private func isLoaded(_ setId: UUID) -> Bool {
        let exercise = session.workout?.exercises.first { $0.sets.contains { $0.id == setId } }
        return exercise.flatMap { item(of: $0.ref)?.loadConvention }.map { $0 != "bodyweight_plus" } ?? false
    }

    func lacksWeight(_ setId: UUID) -> Bool {
        session.set(setId)?.input.weightKg == 0 && isLoaded(setId) && !seenWeight.contains(setId)
    }

    // MARK: Keypad

    func beginEditing(_ setId: UUID, field: WorkoutKeypad.Field) async {
        // A number no set can have is dropped, as it is when the keypad closes.
        if keypadIsValid { await commit() }
        guard let input = session.set(setId)?.input else { return }
        if field == .weight { seenWeight.insert(setId) }
        let field = field == .reps && input.isTimed ? .seconds : field
        let value = keypadValue(of: input, field: field)
        editing = Editing(setId: setId, keypad: WorkoutKeypad(field: field, value: value), rir: input.repsLeft)
    }

    private func keypadValue(of input: SetInput, field: WorkoutKeypad.Field) -> Double {
        switch field {
        case .weight: unit.loadValue(fromKilograms: input.weightKg)
        case .reps: Double(input.reps)
        case .seconds: Double(input.durationSeconds ?? 0)
        }
    }

    func press(digit: Int) { editing?.keypad.digit(digit) }
    func pressDecimal() { editing?.keypad.decimal() }
    func pressBackspace() { editing?.keypad.backspace() }

    func pressStep(_ direction: Int) {
        // Read first: the size of a step depends on the field, which must not be read while it is being changed.
        let step = keypadStep
        editing?.keypad.step(direction, by: step)
    }

    /// "Same as before": fills the field with this set's value from last time (or the previous set of this workout).
    func pressSameAsPrevious() {
        guard let editing, let reference = reference(for: editing.setId) else { return }
        self.editing?.keypad.replace(with: keypadValue(of: reference, field: editing.keypad.field))
    }

    /// Last time's set that lines up with `sets[index]`: the n-th set of the same type (warm-up with warm-up, working
    /// with working), so an added warm-up set never shifts the "last time" column.
    nonisolated static func lastTimeSet(types: [SetType], at index: Int, in last: [SetInput]) -> SetInput? {
        let type = types[index]
        let ordinal = types[..<index].filter { $0 == type }.count
        let sameType = last.filter { $0.setType == type }
        return ordinal < sameType.count ? sameType[ordinal] : nil
    }

    /// The set whose values "same as before" copies: last time's set at the same index, else the set above.
    func reference(for setId: UUID) -> SetInput? {
        guard let workout = session.workout else { return nil }
        for exercise in workout.exercises {
            guard let index = exercise.sets.firstIndex(where: { $0.id == setId }) else { continue }
            let last = session.previous[exercise.id] ?? []
            if let match = Self.lastTimeSet(types: exercise.sets.map(\.input.setType), at: index, in: last) { return match }
            return index > 0 ? exercise.sets[index - 1].input : nil
        }
        return nil
    }

    /// The keypad's main key: weight → reps of the same set → the set is done, which also closes the keypad and starts
    /// the rest. On a set that was done before, the last step only saves the correction.
    func advance() async {
        guard let current = editing, keypadIsValid else { return }
        if current.keypad.field == .weight {
            await beginEditing(current.setId, field: .reps)
        } else if session.set(current.setId)?.input.isCompleted == false {
            await toggleComplete(current.setId)
        } else {
            await dismissKeypad()
        }
    }

    /// False while the field is empty or holds a number no set can have; the main key waits for a real one.
    var keypadIsValid: Bool {
        guard let editing, let value = editing.keypad.value else { return false }
        return switch editing.keypad.field {
        case .weight: unit.kilograms(from: value) <= 1000
        case .reps: (1...100).contains(value)
        case .seconds: SetInput.durationRange.contains(Int(value))
        }
    }

    /// Whether the keypad's main key completes the set (else it moves on or saves).
    var keypadCompletesSet: Bool {
        guard let editing, editing.keypad.field != .weight else { return false }
        return session.set(editing.setId)?.input.isCompleted == false
    }

    /// The app is being left, perhaps for good: a number that is typed but not confirmed yet is kept. The keypad stays open.
    func saveTyped() async {
        if keypadIsValid { await commit() }
    }

    func dismissKeypad() async {
        if keypadIsValid { await commit() }
        editing = nil
    }

    /// Writes the typed number to the set; an empty field leaves the value as it was. False when it could not be saved,
    /// so nothing goes on as if the number on the screen counted.
    @discardableResult
    private func commit() async -> Bool {
        guard let editing, let typed = editing.keypad.value, session.set(editing.setId) != nil else { return true }
        let setId = editing.setId
        errorKey = nil
        // Usually written already, when the finger left the scale; the set must not be completed before that is done.
        if session.set(setId)?.input.repsLeft != editing.rir { await run { try await self.session.setRir(setId, rir: editing.rir) } }
        switch editing.keypad.field {
        case .weight:
            if let stored = session.set(setId)?.input.weightKg, stored > 0, unit.shows(typed, forKilograms: stored) { return true }
            let kg = (unit.kilograms(from: typed) * 1000).rounded() / 1000
            await run { try await self.session.setWeight(setId, kg: kg) }
        case .reps:
            await run { try await self.session.setReps(setId, reps: Int(typed)) }
        case .seconds:
            await run { try await self.session.setDuration(setId, seconds: Int(typed)) }
        }
        return errorKey == nil
    }

    // MARK: Sets and exercises

    func removeSet(_ setId: UUID) async {
        if editing?.setId == setId { editing = nil }
        let name = session.workout?.exercises.first { $0.sets.contains { $0.id == setId } }.map { self.name(of: $0.ref) }
        await run {
            try await self.session.removeSet(setId)
            Haptics.play(HapticMoment.removed)
            self.undo = Undo(kind: .set(setId), exerciseName: name ?? "")
        }
    }

    func addSet(to exerciseId: UUID) async {
        await run { _ = try await self.session.addSet(to: exerciseId) }
    }

    func addExercise(_ ref: ExerciseRef) async {
        await run { _ = try await self.session.addExercise(ref) }
    }

    func replaceExercise(_ exerciseId: UUID, with ref: ExerciseRef) async {
        editing = nil
        let name = session.exercise(exerciseId).map { self.name(of: $0.ref) } ?? ""
        await run {
            let replacement = try await self.session.replaceExercise(exerciseId, with: ref)
            self.undo = Undo(kind: .exercise(exerciseId, replacement: replacement), exerciseName: name)
        }
    }

    func removeExercise(_ exerciseId: UUID) async {
        editing = nil
        let name = session.exercise(exerciseId).map { self.name(of: $0.ref) } ?? ""
        await run {
            try await self.session.removeExercise(exerciseId)
            Haptics.play(HapticMoment.removed)
            self.undo = Undo(kind: .exercise(exerciseId, replacement: nil), exerciseName: name)
        }
    }

    // MARK: Order and supersets

    /// Moves an exercise to where it was dropped in the list (`List.onMove`: an index in the list before the move).
    func moveExercise(from source: Int, to destination: Int) async {
        guard let exercises = session.workout?.exercises, exercises.indices.contains(source) else { return }
        await run { try await self.session.moveExercise(exercises[source].id, to: destination > source ? destination - 1 : destination) }
    }

    /// Whether the rest of this exercise is kept in the program it comes from.
    func restIsPlanned(_ exerciseId: UUID) -> Bool { session.programRest[exerciseId] != nil }

    /// Whether the exercise below alternates with this one: the two are drawn as one block.
    func joinsNext(_ exerciseId: UUID) -> Bool {
        guard let exercises = session.workout?.exercises, let index = exercises.firstIndex(where: { $0.id == exerciseId }),
              index + 1 < exercises.count else { return false }
        return order?.partners(of: exerciseId).contains(exercises[index + 1].id) == true
    }

    /// The exercise below, when it is not trained together with this one yet.
    func supersetCandidate(for exerciseId: UUID) -> String? {
        guard let exercises = session.workout?.exercises, let index = exercises.firstIndex(where: { $0.id == exerciseId }),
              index + 1 < exercises.count, order?.partners(of: exerciseId).contains(exercises[index + 1].id) == false else { return nil }
        return name(of: exercises[index + 1].ref)
    }

    func supersetWithNext(_ exerciseId: UUID) async {
        await run { try await self.session.supersetWithNext(exerciseId) }
        // The partner's set is up at once now; the rest that was running would only hold it back.
        if let last = session.lastCompletedSet, order?.restsAfter(last) == false { await rest.skip() }
    }
    func leaveSuperset(_ exerciseId: UUID) async { await run { try await self.session.leaveSuperset(exerciseId) } }

    func setNotes(_ exerciseId: UUID, _ notes: String) async {
        await run { try await self.session.setExerciseNotes(exerciseId, notes: notes) }
    }

    /// Catalog exercises that train the same movement and main muscle as `ref` (not already in the workout).
    func similarExercises(to ref: ExerciseRef, limit: Int = 8) -> [ExerciseListItem] {
        guard let source = item(of: ref), let pattern = patterns[Self.id(of: ref)] else { return [] }
        let inWorkout = Set((session.workout?.exercises ?? []).map { Self.id(of: $0.ref) })
        return items.values
            .filter { candidate in
                !candidate.isCustom && !inWorkout.contains(candidate.id)
                    && candidate.primaryMuscle == source.primaryMuscle && patterns[candidate.id] == pattern
            }
            .sorted { $0.name(languageCode: languageCode) < $1.name(languageCode: languageCode) }
            .prefix(limit).map { $0 }
    }

    // MARK: End

    func finish() async -> WorkoutSession.FinishResult? {
        await dismissKeypad()
        undo = nil
        await rest.skip()
        do {
            return try await session.finish()
        } catch {
            errorKey = "workout.error.generic"
            return nil
        }
    }

    func cancel() async {
        editing = nil
        undo = nil
        await rest.skip()
        await run { try await self.session.cancel() }
    }

    // MARK: Warm-ups

    /// The warm-up ramp for an exercise: built from its first working set with a weight, rounded to the plate step.
    /// Barbell exercises start from the empty bar; the result is in the display unit.
    func warmupPreview(forExercise exerciseId: UUID, defaults: UserDefaults = .standard) -> [WarmupSet] {
        guard let exercise = session.exercise(exerciseId),
              let working = exercise.sets.first(where: { $0.input.setType != .warmup && $0.input.weightKg > 0 })
        else { return [] }
        let isBarbell = session.exercise(exerciseId).map { items[Self.id(of: $0.ref)]?.equipment == "barbell" } ?? false
        return WarmupGenerator.sets(
            workingWeight: unit.loadValue(fromKilograms: working.input.weightKg),
            bar: isBarbell ? PlatePreferences.barWeight(unit: unit, defaults: defaults) : 0, increment: plateStep
        )
    }

    /// Adds the warm-up ramp in front of the exercise's sets.
    func addWarmups(to exerciseId: UUID, defaults: UserDefaults = .standard) async {
        let sets = warmupPreview(forExercise: exerciseId, defaults: defaults)
        guard !sets.isEmpty else { return }
        editing = nil
        let inputs = sets.map { warmup in
            SetInput(weightKg: (unit.kilograms(from: warmup.weight) * 1000).rounded() / 1000, reps: warmup.reps, setType: .warmup)
        }
        await run { try await self.session.insertWarmups(inputs, into: exerciseId) }
    }

    /// Writes a weight chosen in the plate calculator to a set.
    func applyPlateWeight(_ setId: UUID, displayWeight: Double) async {
        if editing?.setId == setId { editing = nil }
        let kg = (unit.kilograms(from: displayWeight) * 1000).rounded() / 1000
        await run { try await self.session.setWeight(setId, kg: kg) }
    }

    func currentWeightKg(_ setId: UUID) -> Double { session.set(setId)?.input.weightKg ?? 0 }

    func run(_ work: @MainActor () async throws -> Void) async {
        do { try await work() } catch { errorKey = "workout.error.generic" }
    }
}

// MARK: Set type and RIR

extension ActiveWorkoutModel {
    func setType(_ setId: UUID, _ type: SetType) async {
        await run { try await self.session.setType(setId, to: type) }
    }

    /// The finger is on the scale above the keys.
    func slideRir(_ rir: Double?) { editing?.rir = rir }

    func saveRir() async {
        guard let editing else { return }
        await setRir(editing.setId, editing.rir)
    }

    func setRir(_ setId: UUID, _ rir: Double?) async {
        if editing?.setId == setId { editing?.rir = rir }
        await run { try await self.session.setRir(setId, rir: rir) }
    }
}

extension ActiveWorkoutModel.Editing {
    /// What decides how much of the list the keypad leaves: the scale stands there with the work, not with the weight.
    struct Place: Equatable {
        let setId: UUID
        let isWeight: Bool
    }
    var place: Place { Place(setId: setId, isWeight: keypad.field == .weight) }
}
