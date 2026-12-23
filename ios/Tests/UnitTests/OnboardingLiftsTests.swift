import DataKit
import Foundation
import StrengthKit
import Testing

@testable import ATROX

/// Onboarding part 3 — first strength profile (P021). Shares the harness of the part 1 tests.
@MainActor
struct OnboardingLiftsTests {
    private typealias Base = OnboardingViewModelTests

    /// Walks a fresh model through all earlier steps to the lifts screen.
    private static func atLifts(
        _ env: Base.Harness, equipment: EquipmentAccess = .fullGym, unit: UnitSystem = .metric
    ) async {
        await env.walk(to: .lifts) { model in
            switch model.step {
            case .body:
                model.setUnitSystem(unit)
                model.setWeight(kg: 80)
            case .equipment: model.setEquipment(equipment)
            default: break
            }
        }
    }

    @Test func consentsLeadToTheLiftsStep() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        #expect(env.model.step == .lifts)
        #expect(env.model.liftEntries.map(\.lift) == [.benchPress, .squat, .deadlift, .overheadPress])
        #expect(env.model.canAdvance && env.model.canGoBack)
    }

    @Test func skippingEverythingGoesOnWithoutAScore() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        for lift in OnboardingLifts.order { env.model.setLiftSkipped(lift, true) }
        await env.model.advance()
        #expect(env.model.isFinished)
        #expect(env.model.results.isEmpty)
        #expect(try await env.workouts.workouts(userId: env.userId, from: .distantPast, to: .distantFuture).isEmpty)
    }

    @Test func theSetIsNotAskedWhereItIsNotWanted() async throws {
        let env = try Base.harness(offersProgram: true)
        await env.walk(to: .program)
        env.model.back()
        #expect(env.model.step == .contribution)
    }

    @Test func advancingWithoutTouchingAnythingIsTheSameAsSkipping() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        await env.model.advance()
        #expect(env.model.isFinished)
        #expect(env.model.results.isEmpty)
    }

    @Test func notKnowingDropsWhatTheRulerShowed() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        env.model.setLiftWeight(.benchPress, value: 80)
        await env.model.skipLifts()
        #expect(env.model.isFinished)
        #expect(env.model.results.isEmpty)
        #expect(try await env.workouts.workouts(userId: env.userId, from: .distantPast, to: .distantFuture).isEmpty)
    }

    @Test func rulerTicksRoundTripInBothUnits() {
        let metric = LiftScale(unit: .kilograms), imperial = LiftScale(unit: .pounds)
        #expect(metric.value(metric.tick(kilograms: 82.5)) == 82.5)
        #expect(imperial.value(imperial.tick(kilograms: WeightUnit.pounds.kilograms(from: 185))) == 185)
        #expect(metric.tick(kilograms: 0) == metric.ticks.lowerBound)
        #expect(metric.tick(kilograms: 9_999) == metric.ticks.upperBound)
    }

    @Test func aDumbbellRulerEndsWhereDumbbellsDo() {
        let metric = LiftScale(unit: .kilograms, isOneDumbbell: true), imperial = LiftScale(unit: .pounds, isOneDumbbell: true)
        #expect(metric.value(metric.ticks.upperBound) == 100)
        #expect(imperial.value(imperial.ticks.upperBound) == 220)
    }

    /// 80 kg told for the barbell is not 80 kg in each hand.
    @Test func otherEquipmentAsksForTheSetAgain() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        env.model.setLiftWeight(.benchPress, value: 80)
        #expect(env.model.draft.lifts != nil)
        env.model.setEquipment(.fullGym)
        #expect(env.model.draft.lifts != nil, "the same answer changes nothing")
        env.model.setEquipment(.homeDumbbell)
        #expect(env.model.draft.lifts == nil)
    }

    @Test func theRulerRestsOnAPlausibleWeightForEveryone() {
        for lift in OnboardingLifts.order {
            for implement in LiftImplement.allCases {
                let kg = OnboardingLifts.startingWeightKg(lift, implement: implement, bodyweightKg: 60)
                #expect(kg >= 5 && kg <= 60, "\(lift) \(implement)")
            }
        }
    }

    @Test func aSetGivesAScoreAndIsStored() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        env.model.setLiftWeight(.benchPress, value: 80)
        env.model.setLiftReps(.benchPress, reps: 1)
        env.model.setLiftSkipped(.squat, true)
        await env.model.advance()
        #expect(env.model.step == .result)
        let result = try #require(env.model.results.first)
        #expect(env.model.results.count == 1 && result.lift == .benchPress)
        #expect(result.score > 1 && result.score < 99)  // real model (P062): a 1RM of bodyweight is mid-range
        let stored = try await env.workouts.workouts(userId: env.userId, from: .distantPast, to: .distantFuture)
        let workout = try #require(stored.first)
        #expect(stored.count == 1 && workout.source == .onboarding && !workout.isActive)
        #expect(workout.exercises.map(\.ref) == [.catalog("barbell-bench-press-medium-grip")])
        #expect(workout.scoringSets.map(\.input.weightKg) == [80] && workout.scoringSets.map(\.input.reps) == [1])
    }

    /// The ruler goes on rolling for a moment after the button was pressed.
    @Test func aRulerStillRollingDoesNotChangeTheStoredSet() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        env.model.setLiftWeight(.benchPress, value: 70)
        await env.model.advance()
        env.model.setLiftWeight(.benchPress, value: 95)
        #expect(env.model.entry(for: .benchPress).weightKg == 70)
    }

    @Test func unfinishedCardsAreIgnored() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        env.model.setLiftWeight(.squat, value: 100)
        env.model.setLiftSkipped(.squat, true)  // typed, then skipped
        env.model.setLiftWeight(.deadlift, value: nil)
        env.model.setLiftWeight(.overheadPress, value: -5)
        #expect(env.model.reportedSets.isEmpty)
    }

    @Test func poundsAreConvertedToKilograms() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env, unit: .imperial)
        #expect(env.model.weightUnit == .pounds)
        env.model.setLiftWeight(.benchPress, value: 220)
        let kg = try #require(env.model.entry(for: .benchPress).weightKg)
        #expect(abs(kg - 99.79) < 0.01)
    }

    @Test func absurdWeightsAndRepsAreClamped() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        env.model.setLiftWeight(.benchPress, value: 9_999)
        env.model.setLiftReps(.benchPress, reps: 500)
        #expect(env.model.entry(for: .benchPress).weightKg == OnboardingLifts.maximumWeightKg)
        #expect(env.model.entry(for: .benchPress).reps == OnboardingLifts.repsRange.upperBound)
        env.model.setLiftReps(.benchPress, reps: 0)
        #expect(env.model.entry(for: .benchPress).reps == 1)
    }

    @Test func equipmentPicksTheImplement() {
        #expect(OnboardingLifts.implement(for: .fullGym) == .barbell)
        #expect(OnboardingLifts.implement(for: .homeBarbell) == .barbell)
        #expect(OnboardingLifts.implement(for: .homeDumbbell) == .dumbbell)
        #expect(OnboardingLifts.implement(for: .bodyweightOnly) == .dumbbell)
    }

    @Test func dumbbellUsersGetDumbbellSets() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env, equipment: .homeDumbbell)
        env.model.setLiftWeight(.benchPress, value: 30)
        #expect(env.model.reportedSets.first?.implement == .dumbbell)
        #expect(env.model.results.count == 1)
    }

    @Test func goingBackFromTheResultKeepsTheEnteredSets() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        env.model.setLiftWeight(.squat, value: 100)
        await env.model.advance()
        env.model.back()
        #expect(env.model.step == .lifts)
        #expect(env.model.entry(for: .squat).weightKg == 100)
    }

    @Test func enteredSetsSurviveARelaunch() async throws {
        let userId = UUID()
        let defaults = UserDefaults(suiteName: "onboarding-lifts-\(UUID().uuidString)")!
        let first = try Base.harness(userId: userId, defaults: defaults, asksBestSets: true)
        await Self.atLifts(first)
        first.model.setLiftWeight(.deadlift, value: 140)
        let second = try Base.harness(userId: userId, defaults: defaults, asksBestSets: true)
        #expect(second.model.step == .lifts)
        #expect(second.model.entry(for: .deadlift).weightKg == 140)
    }

    @Test func finishingClearsTheDraft() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        await env.model.advance()
        env.model.finish()
        #expect(env.store.load(userId: env.userId) == nil)
    }

    @Test func aDraftSavedBeforeTheLiftsExistedStillLoads() throws {
        // Raw value 12 was `trainingDone` before P021, and such drafts have no `lifts` key at all.
        let userId = UUID()
        let defaults = UserDefaults(suiteName: "onboarding-legacy-lifts-\(UUID().uuidString)")!
        var draft = OnboardingDraft()
        draft.firstName = "Ada"
        draft.birthDate = Base.date(1995, 3, 2)
        draft.sex = .male
        draft.goal = .strength
        draft.experience = .noExperience
        draft.equipment = .fullGym
        draft.step = try #require(OnboardingStep(rawValue: 12))
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any])
        json.removeValue(forKey: "lifts")
        defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: "onboarding.draft.\(userId.uuidString)")
        let env = try Base.harness(userId: userId, defaults: defaults, asksBestSets: true)
        #expect(env.model.step == .lifts)
        #expect(env.model.liftEntries.count == 4)
    }

    @Test func liftStepsAreNotQuestions() {
        #expect(!OnboardingStep.questions.contains(.lifts))
        #expect(OnboardingStep.lifts.rawValue < OnboardingStep.result.rawValue)
    }
}

@Suite struct OnboardingWorkoutTests {
    @Test func everyBasicLiftMapsToADistinctCatalogExercise() {
        let ids = BasicLift.allCases.flatMap { lift in LiftImplement.allCases.map { OnboardingWorkout.catalogId(lift: lift, implement: $0) } }
        #expect(Set(ids).count == 8)
    }

    @Test func nothingReportedMeansNoWorkout() {
        #expect(OnboardingWorkout.draft(from: [], at: Date()) == nil)
    }
}

@MainActor
extension OnboardingLiftsTests {
    @Test func comingBackAndChangingTheAnswersKeepsOneWorkout() async throws {
        let env = try Base.harness(asksBestSets: true)
        await Self.atLifts(env)
        env.model.setLiftWeight(.benchPress, value: 60)
        await env.model.advance()
        env.model.back()
        env.model.setLiftWeight(.benchPress, value: 70)
        await env.model.advance()
        let stored = try await env.workouts.workouts(userId: env.userId, from: .distantPast, to: .distantFuture)
        #expect(stored.count == 1 && stored[0].scoringSets.map(\.input.weightKg) == [70])
    }
}
