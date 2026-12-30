import DataKit
import Foundation
import StrengthKit
import Testing

@testable import ATROX

@Suite struct WorkoutKeypadTests {
    @Test func firstDigitReplacesThePrefilledValueThenAppends() {
        var pad = WorkoutKeypad(field: .weight, value: 80)
        #expect(pad.text == "80")
        pad.digit(1)
        pad.digit(0)
        pad.digit(5)
        #expect(pad.text == "105")
    }

    @Test func decimalAndBackspace() {
        var pad = WorkoutKeypad(field: .weight, value: 80)
        pad.decimal()
        #expect(pad.text == "0.")
        pad.digit(5)
        pad.decimal()
        #expect(pad.text == "0.5")
        pad.backspace()
        pad.backspace()
        #expect(pad.text == "0")
        #expect(pad.value == 0)
    }

    @Test func repsHaveNoDecimalMark() {
        var pad = WorkoutKeypad(field: .reps, value: 8)
        pad.decimal()
        #expect(pad.text == "8")
        #expect(WorkoutKeypad(field: .reps, value: 7.6).text == "8")
    }

    @Test func stepsMoveByThePlateStepAndStopAtZero() {
        var pad = WorkoutKeypad(field: .weight, value: 1)
        pad.step(1, by: 2.5)
        #expect(pad.text == "3.5")
        pad.step(-1, by: 2.5)
        pad.step(-1, by: 2.5)
        #expect(pad.value == 0)
    }

    @Test func lengthIsCappedAndLeadingZeroReplaced() {
        var pad = WorkoutKeypad(field: .reps, value: 0)
        for _ in 0..<10 { pad.digit(1) }
        #expect(pad.text.count == WorkoutKeypad.maxLength)
        var zero = WorkoutKeypad(field: .reps, value: 0)
        zero.backspace()
        zero.digit(0)
        zero.digit(7)
        #expect(zero.text == "7")
    }

    @Test func displayUsesTheLocaleSeparator() {
        let pad = WorkoutKeypad(field: .weight, value: 82.5)
        #expect(pad.displayText(decimalSeparator: ",") == "82,5")
    }
}

@MainActor
@Suite struct ActiveWorkoutModelTests {
    private let user = UUID()
    private let bench = ExerciseRef.catalog("bench")
    private let items = [
        ExerciseListItem(
            id: "bench", nameEn: "Bench Press", nameTr: "Bench Press", primaryMuscles: ["chest"], equipment: "barbell", loadConvention: "total"
        ),
        ExerciseListItem(id: "fly", nameEn: "Cable Fly", nameTr: "Kablo Fly", primaryMuscles: ["chest"]),
    ]

    private func makeModel(unit: ATROX.WeightUnit = .kilograms, reps: Int = 0) async throws -> ActiveWorkoutModel {
        let repo = SwiftDataWorkoutRepository(modelContainer: try DataStore.inMemory())
        let session = WorkoutSession(userId: user, workouts: repo)
        try await session.startEmpty()
        let exercise = try await session.addExercise(bench)
        for set in session.exercise(exercise)?.sets ?? [] where reps > 0 {
            try await session.editSet(set.id) { $0.weightKg = 60; $0.reps = reps }
        }
        let entries = items.map { ActiveWorkoutModel.CatalogEntry(item: $0, pattern: "push") }
        let model = ActiveWorkoutModel(session: session, unit: unit, itemsProvider: { entries })
        await model.load()
        return model
    }

    @Test func aHoldIsTypedInSecondsAndReadAsATime() async throws {
        let plank = ExerciseRef.catalog("plank")
        let session = WorkoutSession(userId: user, workouts: SwiftDataWorkoutRepository(modelContainer: try DataStore.inMemory()))
        session.progression = ProgressionContext(isTimed: { $0 == .catalog("plank") })
        try await session.startEmpty()
        _ = try await session.addExercise(plank)
        let item = ExerciseListItem(id: "plank", nameEn: "Plank", nameTr: "Plank", primaryMuscles: ["abdominals"], isTimed: true)
        let model = ActiveWorkoutModel(
            session: session, unit: .kilograms, itemsProvider: { [ActiveWorkoutModel.CatalogEntry(item: item, pattern: "core")] }
        )
        await model.load()
        let row = try #require(model.cards.first?.rows.first)
        #expect(row.isTimed && row.repsText == "0:30" && !row.isBlank && model.willComplete(row.id))
        await model.beginEditing(row.id, field: .reps)
        #expect(model.editing?.keypad.field == .seconds && model.editing?.keypad.text == "30")
        model.pressStep(1)
        #expect(model.editing?.keypad.text == "35")
        for digit in [3, 6, 0, 1] { model.press(digit: digit) }
        #expect(!model.keypadIsValid, "an hour is the longest")
        for _ in 0..<4 { model.pressBackspace() }
        for digit in [9, 0] { model.press(digit: digit) }
        #expect(model.keypadIsValid && model.keypadCompletesSet)
        await model.advance()
        let input = try #require(session.set(row.id)?.input)
        #expect(input.isCompleted && input.durationSeconds == 90 && input.reps == 0)
        #expect(model.targetText(input) == "1:30" && model.previousText(input) == "1:30")
        #expect(model.targetText(SetInput(weightKg: 10, durationSeconds: 45)) == "10 kg × 0:45")
        #expect(model.targetText(SetInput(weightKg: 0, reps: 12)) == "× 12")
    }

    /// Between "Finish" and the summary the screen keeps showing what was done, not an empty workout.
    @Test func aFinishedWorkoutStaysOnScreenUntilTheSummaryTakesOver() async throws {
        let model = try await makeModel()
        let set = try #require(model.cards.first?.rows.first?.id)
        try await model.session.editSet(set) { $0.weightKg = 60; $0.reps = 5 }
        try await model.session.completeSet(set)
        _ = try await model.session.finish()
        #expect(!model.isActive)
        #expect(model.cards.first?.rows.first?.isCompleted == true)
        #expect(model.completedSetCount == 1)
    }

    @Test func suggestionTextLeadsWithTheTargetInTheDisplayUnit() async throws {
        let kg = try await makeModel()
        let up = ProgressionSuggestion(weightKg: 62.5, reps: 8, rationale: .addWeight(incrementKg: 2.5))
        #expect(kg.suggestionText(for: up).contains("62.5 kg × 8"))
        #expect(kg.suggestionText(for: up).contains("2.5 kg"))
        let bodyweight = ProgressionSuggestion(weightKg: 0, reps: 11, rationale: .addRepBodyweight)
        #expect(!kg.suggestionText(for: bodyweight).contains("kg"))
        let lb = try await makeModel(unit: .pounds)
        let step = ProgressionSuggestion(weightKg: 100.0 * 0.45359237, reps: 5, rationale: .deload)
        #expect(lb.suggestionText(for: step).contains("100 lb × 5"))
    }

    @Test func theBareIdsAreThoseOfTheCards() async throws {
        let model = try await makeModel()
        #expect(!model.exerciseIds.isEmpty)
        #expect(model.exerciseIds == model.cards.map(\.id))
        #expect(model.setIds == model.cards.map { $0.rows.map(\.id) })
    }

    @Test func cardsCarryTheSessionsSuggestionOnlyWhenThereIsOne() async throws {
        let model = try await makeModel()
        #expect(model.cards.first?.suggestionText == nil)
    }

    @Test func rowsShowBadgesAndNames() async throws {
        let model = try await makeModel()
        let card = try #require(model.cards.first)
        #expect(card.name == "Bench Press")
        #expect(card.rows.map(\.badge) == ["1", "2", "3"])
        let first = try #require(card.rows.first)
        await model.setType(first.id, .warmup)
        #expect(model.cards[0].rows.map(\.badge) == ["W", "1", "2"])
    }

    @Test func typingWeightThenRepsFinishesTheSet() async throws {
        let model = try await makeModel()
        let first = try #require(model.cards.first?.rows.first)
        await model.beginEditing(first.id, field: .weight)
        for digit in [8, 2] { model.press(digit: digit) }
        model.pressDecimal()
        model.press(digit: 5)
        await model.advance()
        #expect(model.editing?.keypad.field == .reps)
        model.press(digit: 6)
        #expect(model.keypadCompletesSet)
        await model.advance()
        #expect(model.editing == nil, "the keypad makes room for the rest timer")
        let stored = try #require(model.session.set(first.id)).input
        #expect(stored.weightKg == 82.5 && stored.reps == 6 && stored.isCompleted)
    }

    @Test func theScaleAboveTheKeysKeepsHalfStepsWithTheSet() async throws {
        let model = try await makeModel(reps: 8)
        let first = try #require(model.cards.first?.rows.first).id
        await model.beginEditing(first, field: .reps)
        model.slideRir(2.5)
        #expect(model.editing?.rir == 2.5 && model.cards[0].rows[0].rir != 2.5, "written when the finger is lifted")
        await model.saveRir()
        #expect(model.cards[0].rows[0].rir == 2.5)
        model.slideRir(4.5)
        await model.advance()
        let done = try #require(model.session.set(first)).input
        #expect(done.isCompleted && done.repsLeft == 4.5 && done.rir == 4)
        await model.setRir(first, nil)
        #expect(model.cards[0].rows[0].rir == nil)
    }

    @Test func clearingTheRirOfTheOpenSetIsNotUndoneByTheKeypad() async throws {
        let model = try await makeModel(reps: 8)
        let first = try #require(model.cards.first?.rows.first).id
        await model.setRir(first, 2)
        await model.beginEditing(first, field: .reps)
        await model.setRir(first, nil)
        await model.dismissKeypad()
        #expect(model.session.set(first)?.input.repsLeft == nil)
    }

    @Test func poundsAreStoredAsKilograms() async throws {
        let model = try await makeModel(unit: .pounds)
        let first = try #require(model.cards.first?.rows.first)
        await model.beginEditing(first.id, field: .weight)
        model.press(digit: 2)
        model.press(digit: 2)
        model.press(digit: 0)
        await model.dismissKeypad()
        let kg = try #require(model.session.set(first.id)).input.weightKg
        #expect(abs(kg - 99.79) < 0.01)
        #expect(model.cards[0].rows[0].weightText == "220")
    }

    @Test func completingAcceptsPrefilledValuesWithOneTapAndTogglesBack() async throws {
        let model = try await makeModel(reps: 8)
        let first = try #require(model.cards.first?.rows.first)
        await model.toggleComplete(first.id)
        #expect(model.cards[0].rows[0].isCompleted)
        #expect(model.completedSetCount == 1)
        await model.toggleComplete(first.id)
        #expect(model.completedSetCount == 0)
    }

    /// Zero repetitions are not a set: the check mark asks for the numbers instead of logging 0 kg × 0.
    @Test func checkingAnEmptySetOpensTheKeypad() async throws {
        let model = try await makeModel()
        let first = try #require(model.cards.first?.rows.first)
        await model.toggleComplete(first.id)
        #expect(model.completedSetCount == 0)
        #expect(model.editing?.setId == first.id)
    }

    /// The "done" haptic is promised before the set is saved, so the promise has to match what the tap does.
    @Test func theCheckKnowsWhetherItWillCompleteTheSet() async throws {
        let empty = try await makeModel()
        let blank = try #require(empty.cards.first?.rows.first).id
        #expect(!empty.willComplete(blank), "it opens the keypad")

        let model = try await makeModel(reps: 8)
        let first = try #require(model.cards.first?.rows.first).id
        #expect(model.willComplete(first))
        await model.beginEditing(first, field: .weight)
        #expect(model.willComplete(first), "a typed weight goes with the planned repetitions")
        await model.beginEditing(first, field: .reps)
        model.pressBackspace()
        #expect(!model.willComplete(first), "the repetitions were just cleared")
        await model.toggleComplete(first)
        #expect(model.completedSetCount == 0)
        model.press(digit: 6)
        #expect(model.willComplete(first))
        await model.toggleComplete(first)
        #expect(model.completedSetCount == 1)
        #expect(!model.willComplete(first), "a tap takes it back")
    }

    /// The boxes hold the target; the hint only says why. VoiceOver still hears the whole sentence.
    @Test func theHintIsShortAndLeavesTheTargetOut() async throws {
        let model = try await makeModel()
        let rationales: [ProgressionRationale] = [
            .addWeight(incrementKg: 2.5), .addWeightFast(incrementKg: 5), .addRep, .addRepsFast, .holdHard, .recovery, .deload, .addRepBodyweight,
        ]
        for rationale in rationales {
            let suggestion = ProgressionSuggestion(weightKg: 62.5, reps: 8, rationale: rationale)
            let hint = model.hintText(for: suggestion)
            #expect(!hint.hasPrefix("progression."), "\(rationale) has a text")
            #expect(!hint.contains("62.5") && hint.count <= 40, "\(hint)")
        }
        #expect(model.hintText(for: ProgressionSuggestion(weightKg: 62.5, reps: 8, rationale: .addWeight(incrementKg: 2.5))).contains("2.5 kg"))
    }

    /// The rest bar names the next set, numbers first; an exercise without numbers is only named.
    @Test func theRestBarSaysWhatComesNext() async throws {
        let blank = try await makeModel()
        #expect(blank.upNextText == "Next: Bench Press")
        // Repetitions from the program but no weight yet: "× 8" alone says nothing.
        let planned = try #require(blank.cards.first?.rows.first?.id)
        try await blank.session.setReps(planned, reps: 8)
        #expect(blank.upNextText == "Next: Bench Press")
        let model = try await makeModel(reps: 8)
        let ids = try #require(model.cards.first?.rows).map(\.id)
        try await model.session.editSet(ids[1]) { $0.weightKg = 60 }
        await model.toggleComplete(ids[0])
        #expect(model.upNextText == "Next: 60 kg × 8 · Bench Press")
        // The large rest says what goes on the bar: 20 on each side of the 20 kg bar.
        let defaults = try #require(UserDefaults(suiteName: "plates-\(UUID().uuidString)"))
        #expect(model.restNext(defaults: defaults)?.target == "60 kg × 8")
        #expect(model.restNext(defaults: defaults)?.load == .init(bar: 20, perSide: [20], total: 60, isExact: true))
        // The curl bar chosen for curls stays with them.
        defaults.set(BarType.ez.rawValue, forKey: PlatePreferences.barTypeKey)
        #expect(model.restNext(defaults: defaults)?.load?.bar == 20)
        // A weight the plates cannot make says what they do make.
        try await model.session.editSet(ids[1]) { $0.weightKg = 61 }
        #expect(model.restNext(defaults: defaults)?.load?.isExact == false)
        try await model.session.editSet(ids[1]) { $0.weightKg = 60 }
        #expect(!model.allSetsAreDone)
        for id in ids.dropFirst() { await model.toggleComplete(id) }
        #expect(model.allSetsAreDone)
        #expect(model.upNextText == nil)
    }

    @Test func onlyBarsWithTwoSidesAreLoadedOnBoth() throws {
        let defaults = try #require(UserDefaults(suiteName: "bars-\(UUID().uuidString)"))
        func bar(_ id: String, _ equipment: String?, _ convention: String? = "total") -> BarType? {
            PlatePreferences.bar(for: id, equipment: equipment, loadConvention: convention, defaults: defaults)
        }
        #expect(bar("barbell-full-squat", "barbell") == .olympic20)
        #expect(bar("ez-bar-curl", "ez_bar") == .ez)
        #expect(bar("close-grip-ez-bar-curl", "barbell") == .ez)
        #expect(bar("t-bar-row-with-handle", "barbell") == nil)
        #expect(bar("leg-press", "machine", "per_side") == nil)
        defaults.set(BarType.olympic15.rawValue, forKey: PlatePreferences.barTypeKey)
        #expect(bar("barbell-full-squat", "barbell") == .olympic15)
    }

    @Test func partnersOfASupersetAreDrawnAsOneBlock() async throws {
        let model = try await makeModel()
        await model.addExercise(.catalog("fly"))
        let ids = model.cards.map(\.id)
        #expect(!model.joinsNext(ids[0]))
        await model.supersetWithNext(ids[0])
        #expect(model.joinsNext(ids[0]))
        #expect(!model.joinsNext(ids[1]), "nothing below it")
    }

    /// Changing the unit in Settings during a workout reaches the workout screen; the stored weight stays.
    @Test func aNewUnitShowsInTheRunningWorkout() async throws {
        let model = try await makeModel(reps: 5)
        let first = try #require(model.cards.first?.rows.first).id
        try await model.session.editSet(first) { $0.weightKg = 100 }
        #expect(model.cards[0].rows[0].weightText == "100")
        await model.show(unit: .pounds, languageCode: "tr", decimalSeparator: ",")
        #expect(model.cards[0].rows[0].weightText.hasPrefix("220"))
        #expect(model.cards[0].name == "Bench Press")
        #expect(model.session.set(first)?.input.weightKg == 100)
    }

    /// The phone goes into the pocket in the middle of a number, and iOS ends the app there.
    @Test func leavingTheAppKeepsTheTypedNumber() async throws {
        let model = try await makeModel()
        let first = try #require(model.cards.first?.rows.first)
        await model.beginEditing(first.id, field: .weight)
        for digit in [6, 5] { model.press(digit: digit) }
        await model.saveTyped()
        #expect(model.session.set(first.id)?.input.weightKg == 65)
        #expect(model.editing != nil, "the keypad is still there to go on")

        await model.beginEditing(first.id, field: .reps)
        for digit in [9, 9, 9] { model.press(digit: digit) }
        let reps = model.session.set(first.id)?.input.reps
        await model.saveTyped()
        #expect(model.keypadIsValid || model.session.set(first.id)?.input.reps == reps, "no set holds this many")
    }

    @Test func sameAsPreviousCopiesTheSetAbove() async throws {
        let model = try await makeModel()
        let rows = try #require(model.cards.first?.rows)
        await model.beginEditing(rows[0].id, field: .weight)
        model.press(digit: 6)
        model.press(digit: 0)
        await model.dismissKeypad()
        await model.beginEditing(rows[1].id, field: .weight)
        model.pressSameAsPrevious()
        #expect(model.editing?.keypad.text == "60")
    }

    @Test func similarExercisesSkipWhatIsAlreadyInTheWorkout() async throws {
        let model = try await makeModel()
        #expect(model.similarExercises(to: bench).map(\.id) == ["fly"])
    }

    @Test func anEmptyOrImpossibleNumberNeverCompletesASet() async throws {
        let model = try await makeModel()
        let first = try #require(model.cards.first?.rows.first)
        await model.beginEditing(first.id, field: .reps)
        model.pressBackspace()
        #expect(!model.keypadIsValid)
        await model.advance()
        await model.toggleComplete(first.id)
        #expect(model.session.set(first.id)?.input.isCompleted == false)
        for digit in [1, 0, 8] { model.press(digit: digit) }
        #expect(!model.keypadIsValid, "108 reps")
        await model.advance()
        #expect(model.session.set(first.id)?.input.isCompleted == false)
    }

    @Test func undoGoesOnceTheReplacementHasASet() async throws {
        let model = try await makeModel()
        await model.replaceExercise(try #require(model.cards.first).id, with: .catalog("fly"))
        #expect(model.undo != nil)
        let set = try #require(model.cards.first?.rows.first).id
        try await model.session.editSet(set) { $0.weightKg = 60; $0.reps = 8 }
        await model.toggleComplete(set)
        #expect(model.undo == nil)
    }

    @Test func aRemovedExerciseCanBeTakenBack() async throws {
        let model = try await makeModel(reps: 8)
        let card = try #require(model.cards.first)
        await model.toggleComplete(try #require(card.rows.first).id)
        await model.removeExercise(card.id)
        #expect(model.cards.isEmpty)
        #expect(model.undo?.exerciseName == "Bench Press")
        await model.undoRemoval()
        #expect(model.undo == nil)
        #expect(model.cards.first?.rows.count == card.rows.count)
        #expect(model.cards.first?.rows.first?.isCompleted == true)
    }

    @Test func removingASetClosesItsKeypad() async throws {
        let model = try await makeModel()
        let first = try #require(model.cards.first?.rows.first)
        await model.beginEditing(first.id, field: .reps)
        await model.removeSet(first.id)
        #expect(model.editing == nil)
        #expect(model.cards[0].rows.count == 2)
    }
}

@MainActor
@Suite struct ActiveWorkoutRestTests {
    private let user = UUID()
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeModel(mechanic: String?, autoStart: Bool = true, sets: Int = 3) async throws -> (
        ActiveWorkoutModel, FakeNotificationService
    ) {
        let repo = SwiftDataWorkoutRepository(modelContainer: try DataStore.inMemory())
        let session = WorkoutSession(userId: user, workouts: repo)
        try await session.startEmpty()
        let exerciseId = try await session.addExercise(.catalog("bench"))
        while (session.exercise(exerciseId)?.sets.count ?? 0) > sets, let last = session.exercise(exerciseId)?.sets.last {
            try await session.removeSet(last.id)
        }
        let service = FakeNotificationService(status: .authorized)
        let rest = RestTimerController(clock: { Date(timeIntervalSince1970: 1_800_000_000) }, notifications: service)
        let entry = ActiveWorkoutModel.CatalogEntry(
            item: ExerciseListItem(id: "bench", nameEn: "Bench Press", nameTr: "Bench Press", primaryMuscles: ["chest"], loadConvention: "total"),
            pattern: "push", mechanic: mechanic
        )
        let model = ActiveWorkoutModel(
            session: session, unit: .kilograms, autoStartsRest: autoStart, rest: rest, itemsProvider: { [entry] }
        )
        await model.load()
        for set in model.cards.flatMap(\.rows) { try await session.editSet(set.id) { $0.weightKg = 60; $0.reps = 8 } }
        return (model, service)
    }

    /// Nobody has done it yet, so nobody knows the weight: it cannot be logged unseen.
    @Test func anExerciseWithoutAWeightIsNotOfferedOnTheLockScreen() async throws {
        let (model, _) = try await makeModel(mechanic: "compound")
        let set = try #require(model.cards.first?.rows.first).id
        try await model.session.editSet(set) { $0.weightKg = 0; $0.reps = 8 }
        #expect(model.lockScreenTarget(try #require(model.session.set(set))) == nil)
        // In the app the tap asks for it; a zero that was looked at is taken at its word.
        #expect(!model.willComplete(set))
        await model.toggleComplete(set)
        #expect(model.completedSetCount == 0 && model.editing?.setId == set && model.editing?.keypad.field == .weight)
        await model.toggleComplete(set)
        #expect(model.completedSetCount == 1)
        await model.toggleComplete(set)
        try await model.session.editSet(set) { $0.weightKg = 60 }
        #expect(model.lockScreenTarget(try #require(model.session.set(set))) == "60 kg × 8")
    }

    /// The next set is changed during the rest; the notification says what is on the screen.
    @Test func theNotificationFollowsAChangeDuringTheRest() async throws {
        let (model, service) = try await makeModel(mechanic: "compound")
        let sets = try #require(model.cards.first?.rows).map(\.id)
        await model.toggleComplete(sets[0])
        try await model.session.editSet(sets[1]) { $0.weightKg = 85; $0.reps = 5 }
        await model.rest.scenePhaseChanged(active: false)
        #expect(await service.scheduled[RestTimerController.notificationId]?.body == "Bench Press, 85 kg × 5")
    }

    @Test func theNotificationSaysWhatComesNext() async throws {
        let (model, service) = try await makeModel(mechanic: "compound")
        let sets = try #require(model.cards.first?.rows).map(\.id)
        try await model.session.editSet(sets[1]) { $0.weightKg = 82.5; $0.reps = 8 }
        await model.rest.scenePhaseChanged(active: false)
        await model.toggleComplete(sets[0])
        #expect(await service.scheduled[RestTimerController.notificationId]?.body == "Bench Press, 82.5 kg × 8")
    }

    /// Picked once in the exercise's menu, used from then on, also in the next workout.
    @Test func thePickedRestTimeIsRemembered() async throws {
        let defaults = try #require(UserDefaults(suiteName: "rest-\(UUID().uuidString)"))
        let user = UUID()
        let made = try await makeModel(mechanic: "compound")
        let model = made.0
        model.restTimes = RestTimes(userId: user, defaults: defaults)
        let exercise = try #require(model.session.workout?.exercises.first)
        #expect(model.restSeconds(forExercise: exercise.id) == 120)
        await model.setRest(exercise.id, seconds: 180)
        #expect(model.restSeconds(forExercise: exercise.id) == 180)
        #expect(RestTimes(userId: user, defaults: defaults)[exercise.ref] == 180)
        #expect(RestTimes(userId: UUID(), defaults: defaults)[exercise.ref] == nil, "another account has its own")
    }

    @Test func completingASetStartsTheRestForItsMovementType() async throws {
        let (compound, _) = try await makeModel(mechanic: "compound")
        await compound.toggleComplete(try #require(compound.cards.first?.rows.first).id)
        #expect(compound.rest.remaining() == 120)

        let (isolation, _) = try await makeModel(mechanic: "isolation")
        await isolation.toggleComplete(try #require(isolation.cards.first?.rows.first).id)
        #expect(isolation.rest.remaining() == 75)

        let (unknown, _) = try await makeModel(mechanic: nil)
        await unknown.toggleComplete(try #require(unknown.cards.first?.rows.first).id)
        #expect(unknown.rest.remaining() == 90)
    }

    @Test func noRestAfterTheLastOpenSetOrWhenAutoStartIsOff() async throws {
        let (single, _) = try await makeModel(mechanic: "compound", sets: 1)
        await single.toggleComplete(try #require(single.cards.first?.rows.first).id)
        #expect(!single.rest.isRunning)

        let (off, _) = try await makeModel(mechanic: "compound", autoStart: false)
        await off.toggleComplete(try #require(off.cards.first?.rows.first).id)
        #expect(!off.rest.isRunning)
    }

    @Test func correctingADoneSetOnTheKeypadKeepsItDone() async throws {
        let (model, _) = try await makeModel(mechanic: "compound")
        let id = try #require(model.cards.first?.rows.first).id
        await model.toggleComplete(id)
        await model.rest.skip()
        await model.beginEditing(id, field: .reps)
        model.press(digit: 9)
        #expect(!model.keypadCompletesSet)
        await model.advance()
        let stored = try #require(model.session.set(id)).input
        #expect(stored.reps == 9 && stored.isCompleted)
        #expect(!model.rest.isRunning && model.editing == nil)
    }

    @Test func aSupersetRestsAfterTheRoundAsLongAsItsLongestMemberAsks() async throws {
        let store = try DataStore.inMemory()
        let routines = SwiftDataRoutineRepository(modelContainer: store)
        let routine = try await routines.create(name: "P", notes: nil, userId: user)
        let day = try await routines.addDay(routineId: routine.id, name: "A")
        for (id, rest) in [("bench", 60), ("row", 150)] {
            let target = RoutineExerciseInput(targetSets: 2, targetRepsMin: 8, targetRepsMax: 8, supersetGroup: 1, restSeconds: rest)
            try await routines.addExercise(dayId: day.id, ref: .catalog(id), input: target)
        }
        let session = WorkoutSession(userId: user, workouts: SwiftDataWorkoutRepository(modelContainer: store), routines: routines)
        try await session.start(routineId: routine.id, dayId: day.id)
        let timer = RestTimerController(clock: { Date(timeIntervalSince1970: 1_800_000_000) }, notifications: FakeNotificationService())
        let model = ActiveWorkoutModel(session: session, unit: .kilograms, rest: timer, itemsProvider: { [] })
        let bench = model.cards[0].rows, row = model.cards[1].rows
        #expect(model.currentSetId == bench[0].id)
        await model.toggleComplete(bench[0].id)
        #expect(!model.rest.isRunning)
        #expect(model.currentSetId == row[0].id)
        await model.toggleComplete(row[0].id)
        #expect(model.rest.remaining() == 150)
        #expect(model.currentSetId == bench[1].id)
        await model.toggleComplete(bench[1].id)
        #expect(!model.rest.isRunning, "the rest of the last round does not ring into the partner's set")
    }

    @Test func undoingASetDoesNotStartARest() async throws {
        let (model, _) = try await makeModel(mechanic: "compound")
        let id = try #require(model.cards.first?.rows.first).id
        await model.toggleComplete(id)
        await model.rest.skip()
        await model.toggleComplete(id)
        #expect(!model.rest.isRunning)
    }

    @Test func finishingOrCancellingStopsTheRest() async throws {
        let (model, service) = try await makeModel(mechanic: "compound")
        await model.toggleComplete(try #require(model.cards.first?.rows.first).id)
        #expect(model.rest.isRunning)
        await model.cancel()
        #expect(!model.rest.isRunning)
        #expect(await service.scheduled.isEmpty)
    }
}

@MainActor
@Suite struct WarmupAndPlateTests {
    private let user = UUID()
    private let squat = ExerciseRef.catalog("squat")

    private func makeModel(unit: ATROX.WeightUnit = .kilograms) async throws -> (ActiveWorkoutModel, UUID) {
        let repo = SwiftDataWorkoutRepository(modelContainer: try DataStore.inMemory())
        let session = WorkoutSession(userId: user, workouts: repo)
        try await session.startEmpty()
        let exerciseId = try await session.addExercise(squat)
        let item = ExerciseListItem(id: "squat", nameEn: "Squat", nameTr: "Squat", primaryMuscles: ["quads"], equipment: "barbell")
        let model = ActiveWorkoutModel(session: session, unit: unit, itemsProvider: { [.init(item: item, pattern: "squat")] })
        await model.load()
        return (model, exerciseId)
    }

    private func defaults() -> UserDefaults {
        let suite = "warmup-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func previewNeedsAWorkingWeight() async throws {
        let (model, id) = try await makeModel()
        #expect(model.warmupPreview(forExercise: id, defaults: defaults()).isEmpty)
    }

    @Test func addingWarmupsPutsThemFirstAndLeavesWorkingSets() async throws {
        let (model, id) = try await makeModel()
        let first = try #require(model.cards.first?.rows.first)
        await model.applyPlateWeight(first.id, displayWeight: 100)
        let prefs = defaults()
        #expect(model.warmupPreview(forExercise: id, defaults: prefs).map(\.weight) == [20, 40, 60, 80])

        await model.addWarmups(to: id, defaults: prefs)
        let rows = try #require(model.cards.first?.rows)
        #expect(rows.count == 7)
        #expect(rows.prefix(4).map(\.badge) == ["W", "W", "W", "W"])
        #expect(rows.prefix(4).map(\.weightText) == ["20", "40", "60", "80"])
        #expect(rows.prefix(4).map(\.repsText) == ["10", "8", "5", "3"])
        #expect(rows[4].weightText == "100")
        #expect(rows.allSatisfy { !$0.isCompleted })
    }

    @Test func poundsRoundToFivePoundsAndStoreKilograms() async throws {
        let (model, id) = try await makeModel(unit: .pounds)
        let first = try #require(model.cards.first?.rows.first)
        await model.applyPlateWeight(first.id, displayWeight: 225)
        await model.addWarmups(to: id, defaults: defaults())
        let sets = try #require(model.session.exercise(id)?.sets)
        #expect(sets.prefix(4).map { Int(ATROX.WeightUnit.pounds.value(fromKilograms: $0.input.weightKg).rounded()) } == [45, 90, 135, 180])
    }

    @Test func customBarAndOwnedPlatesComeFromPreferences() {
        let prefs = defaults()
        #expect(PlatePreferences.barWeight(unit: .kilograms, defaults: prefs) == 20)
        #expect(PlatePreferences.ownedPlates(unit: .kilograms, defaults: prefs) == [25, 20, 15, 10, 5, 2.5, 1.25])
        prefs.set(BarType.ez.rawValue, forKey: PlatePreferences.barTypeKey)
        #expect(PlatePreferences.barWeight(unit: .pounds, defaults: prefs) == 20)
        prefs.set(BarType.custom.rawValue, forKey: PlatePreferences.barTypeKey)
        prefs.set(10.0, forKey: PlatePreferences.customBarKgKey)
        #expect(PlatePreferences.barWeight(unit: .kilograms, defaults: prefs) == 10)
        prefs.set(PlatePreferences.encode([20, 5]), forKey: PlatePreferences.ownedKey(.kilograms))
        #expect(PlatePreferences.ownedPlates(unit: .kilograms, defaults: prefs) == [20, 5])
    }
}

@Suite struct LastTimeMatchingTests {
    @Test func anAddedWarmupDoesNotShiftTheWorkingSets() {
        let last = [SetInput(weightKg: 60, reps: 8, setType: .working), SetInput(weightKg: 70, reps: 6, setType: .working)]
        let sets: [SetType] = [.warmup, .working, .working]
        #expect(ActiveWorkoutModel.lastTimeSet(types: sets, at: 0, in: last) == nil)
        #expect(ActiveWorkoutModel.lastTimeSet(types: sets, at: 1, in: last)?.weightKg == 60)
        #expect(ActiveWorkoutModel.lastTimeSet(types: sets, at: 2, in: last)?.weightKg == 70)
    }
}
