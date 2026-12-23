import DataKit
import Foundation
import Testing

@testable import ATROX

private func person(
    sex: Sex = .male, age: Int = 30, height: Double = 180, weight: Double? = 80, goal: Goal = .fatLoss, days: Int = 4,
    training: TrainingLoad? = nil
) -> NutritionProfile {
    NutritionProfile(
        sex: sex, ageYears: age, heightCm: height, weightKg: weight, goal: goal, weeklyFrequency: days, training: training
    )
}

/// The page where a target is made: what it asks, what it refuses and what it remembers.
@MainActor
@Suite struct NutritionPlanModelTests {
    private let user = UUID()
    private let defaults = UserDefaults(suiteName: "plan-\(UUID().uuidString)")!

    private func flow(_ profile: NutritionProfile, record: TargetRecord? = nil) -> NutritionPlanModel {
        NutritionPlanModel(profile: profile, record: record, userId: user, defaults: defaults)
    }

    private func record(_ profile: NutritionProfile, _ plan: WeightPlan, everyday: ActivityLevel = .light) -> TargetRecord {
        let input = profile.input(weightKg: profile.weightKg ?? 70, everyday: everyday)
        let values = EnergyPlanner.plan(for: input, wanting: plan).values
        return TargetRecord(
            plan: plan, startWeightKg: input.weightKg, startedAt: Date(timeIntervalSince1970: 0),
            basis: .init(input: input, values: values, goal: profile.goal)
        )
    }

    @Test func onlyWhatTheAppCannotKnowIsAsked() {
        #expect(flow(person()).steps == [.movement, .plan])
        #expect(flow(person(weight: nil)).steps == [.weight, .movement, .plan])
        let known = person()
        let again = flow(known, record: record(known, WeightPlan(direction: .lose)))
        #expect(again.steps == [.plan] && again.everyday == .light, "answered once is enough")
    }

    @Test func theDialOpensWhereTheGoalPoints() {
        #expect(flow(person(goal: .fatLoss)).stop < 0)
        #expect(flow(person(goal: .muscleGain)).stop > 0)
        #expect(flow(person(goal: .strength)).stop == 0)
    }

    @Test func aNewGoalInTheProfileMovesTheDial() {
        let before = person(goal: .fatLoss)
        let after = flow(person(goal: .muscleGain), record: record(before, WeightPlan(direction: .lose)))
        #expect(after.wanted.direction == .gain)
    }

    @Test func nobodyUnder18OrAlreadyLightCanAskToLoseWeight() {
        for profile in [person(age: 17), person(height: 180, weight: 58)] {
            let model = flow(profile)
            model.setStop(-3)
            #expect(model.stops.lowerBound == 0 && model.stop == 0)
            #expect(Double(model.plan.values.calories) >= Double(model.plan.maintenance) - 10)
        }
    }

    @Test func aGoalWeightStaysHealthyAndOnTheRightSide() throws {
        let model = flow(person(height: 180, weight: 80))
        model.setStop(-2)
        let ticks = try #require(model.goalTicks)
        #expect(model.scale.weightKg(ticks.lowerBound) >= EnergyPlanner.lowestGoalWeight(heightCm: 180) - 0.01)
        #expect(model.scale.weightKg(ticks.upperBound) < 80)
        model.setGoal(tick: ticks.lowerBound)
        let losing = model.goalTick
        model.setStop(2)
        #expect(try #require(model.goalTicks).contains(model.goalTick) && model.scale.weightKg(model.goalTick) > 80)
        model.setStop(0)
        #expect(model.goalTicks == nil && model.weeksToGoal == nil)
        model.setStop(-1)
        #expect(model.goalTick == losing, "swinging the dial over and back keeps the goal")
    }

    @Test func aClosedPageGoesOnWhereItWasLeft() {
        let first = flow(person())
        first.setEveryday(.moderate)
        first.next()
        first.setStop(-1)
        let second = flow(person())
        #expect(second.steps == [.plan] && second.everyday == .moderate && second.stop == -1)
    }

    @Test func anUnfinishedPageDoesNotOutliveItsGoal() {
        let first = flow(person(goal: .fatLoss))
        first.setEveryday(.moderate)
        first.next()
        first.setStop(-3)
        let second = flow(person(goal: .muscleGain))
        #expect(second.everyday == .moderate && second.stop > 0)
    }

    @Test func whatTheRulerShowsIsWhatIsUsed() throws {
        let heavy = person(weight: 95)
        // The goal of 90 lies above today's 80 kg.
        let model = flow(person(weight: 80), record: record(heavy, WeightPlan(direction: .lose, goalWeightKg: 90)))
        model.setStop(-1)
        let ticks = try #require(model.goalTicks)
        let goal = try #require(model.wanted.goalWeightKg)
        #expect(goal <= model.scale.weightKg(ticks.upperBound) + 0.001 && goal < 80)
    }

    @Test func aReachedGoalOpensOnKeepingIt() {
        var reached = record(person(weight: 72), WeightPlan(direction: .lose, goalWeightKg: 72))
        reached.basis.reached = true
        let model = flow(person(weight: 72), record: reached)
        #expect(model.hasReachedGoal && model.stop == 0 && model.wanted.direction == .maintain)
    }

    @Test func backGoesToTheQuestionBefore() {
        let model = flow(person(weight: nil))
        #expect(!model.canGoBack)
        model.next()
        #expect(model.step == .movement && model.canGoBack)
        model.back()
        #expect(model.step == .weight)
    }
}

private actor Person {
    var profile: NutritionProfile
    init(_ profile: NutritionProfile) { self.profile = profile }
    func change(_ edit: @Sendable (inout NutritionProfile) -> Void) { edit(&profile) }
}

/// A calculated target follows the weight, the profile and the training; a typed one never moves.
@MainActor
@Suite struct NutritionTargetFollowsTests {
    private let user = UUID()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func make(_ profile: NutritionProfile) throws -> (NutritionModel, Person) {
        let store = try DataStore.inMemory()
        let person = Person(profile)
        let model = NutritionModel(
            userId: user, repository: SwiftDataNutritionRepository(modelContainer: store),
            diary: SwiftDataDiaryRepository(modelContainer: store), now: { [now] in now }
        ) { await person.profile }
        return (model, person)
    }

    private func use(_ model: NutritionModel, _ plan: WeightPlan) async throws {
        let input = try #require(model.profile?.input(everyday: .light))
        #expect(await model.use(plan, input: input))
    }

    @Test func theTargetMovesWithTheWeightAndSaysWhy() async throws {
        let (model, person) = try make(person(weight: 95))
        await model.load()
        try await use(model, WeightPlan(direction: .lose, pace: .steady, goalWeightKg: 80))
        let first = try #require(model.target)
        #expect(first.mode == .auto && model.targetChange == nil && model.goalProgress == 0)
        await person.change { $0.weightKg = 88 }
        await model.follow()
        let moved = try #require(model.target)
        #expect(moved.values.calories < first.values.calories)
        #expect(model.targetChange?.old == first.values)
        #expect(abs((model.goalProgress ?? 0) - 7.0 / 15) < 0.001)
        await model.load()
        #expect(model.target == moved && model.targetChange != nil, "written down, and worked out once")
        await model.seenTargetChange()
        #expect(model.targetChange == nil && model.target == moved)
    }

    @Test func aSmallChangeLeavesTheTargetAlone() async throws {
        let (model, person) = try make(person())
        await model.load()
        try await use(model, WeightPlan(direction: .maintain))
        let first = model.target
        await person.change { $0.weightKg = 80.8 }
        await model.follow()
        #expect(model.target == first && model.targetChange == nil)
    }

    @Test func moreTrainingMeansMoreFood() async throws {
        let (model, person) = try make(person(training: TrainingLoad(minutesPerWeek: 60, isMeasured: true)))
        await model.load()
        try await use(model, WeightPlan(direction: .maintain))
        let first = try #require(model.target)
        await person.change { $0.training = TrainingLoad(minutesPerWeek: 420, isMeasured: true) }
        await model.follow()
        #expect(try #require(model.target).values.calories > first.values.calories)
    }

    @Test func undoKeepsTheOldNumbersForGood() async throws {
        let (model, person) = try make(person(weight: 95))
        await model.load()
        try await use(model, WeightPlan(direction: .lose, pace: .steady, goalWeightKg: 80))
        let first = try #require(model.target)
        await person.change { $0.weightKg = 88 }
        await model.follow()
        await model.takeBackTargetChange()
        #expect(model.target?.values == first.values && model.target?.mode == .manual && model.targetChange == nil)
        await person.change { $0.weightKg = 84 }
        await model.follow()
        #expect(model.target?.values == first.values)
    }

    /// A corrected birthday raised the target; the old one was a deficit, and nobody under 18 gets it back.
    @Test func undoStopsAtTheFloor() async throws {
        let (model, person) = try make(person(weight: 95))
        await model.load()
        try await use(model, WeightPlan(direction: .lose, pace: .steady, goalWeightKg: 80))
        await person.change { $0.ageYears = 17 }
        await model.follow()
        let moved = try #require(model.target)
        #expect(model.targetChange != nil && !model.canTakeBackTargetChange)
        await model.takeBackTargetChange()
        #expect(model.target == moved)
    }

    @Test func nothingBelowTheFloorIsSaved() async throws {
        let (model, _) = try make(person(sex: .female, height: 165, weight: 60))
        await model.load()
        let floor = try #require(model.targetFloor)
        #expect(floor >= 1200)
        #expect(await model.useTyped(NutritionTargetValues(calories: floor - 1, proteinG: 90, carbsG: 100, fatG: 40)) == false)
        #expect(model.target == nil)
        #expect(await model.useTyped(NutritionTargetValues(calories: floor, proteinG: 90, carbsG: 100, fatG: 40)))
        #expect(model.target?.mode == .manual)
    }

    /// A birthday corrected afterwards: the typed number stays, and the card says that it is too low.
    @Test func aTypedTargetThatBecameTooLowIsToldNotChanged() async throws {
        let (model, person) = try make(person(sex: .female, height: 165, weight: 60))
        await model.load()
        let typed = NutritionTargetValues(calories: try #require(model.targetFloor), proteinG: 90, carbsG: 100, fatG: 40)
        #expect(await model.useTyped(typed))
        #expect(!model.typedTargetIsTooLow)
        await person.change { $0.ageYears = 16 }
        await model.follow()
        #expect(model.typedTargetIsTooLow && model.target?.values == typed)
    }

    /// The page may have asked for another everyday life than the target in use has; its own floor counts.
    @Test func theFloorIsTheOneThePageShowed() async throws {
        let (model, _) = try make(person(age: 16))
        await model.load()
        let input = person(age: 16).input(weightKg: 80, everyday: .veryActive)
        let values = NutritionTargetValues(calories: EnergyPlanner.floor(input) - 1, proteinG: 90, carbsG: 100, fatG: 40)
        #expect(await model.useTyped(values, input: input) == false)
    }

    /// Targets from before this version have no plan behind them: they stay, and the page offers a look.
    @Test func anOldTargetIsNotChangedSilently() async throws {
        let store = try DataStore.inMemory()
        let repository = SwiftDataNutritionRepository(modelContainer: store)
        let old = NutritionTargetValues(calories: 2222, proteinG: 150, carbsG: 250, fatG: 70)
        _ = try await repository.setTarget(NutritionTargetInput(mode: .auto, values: old, activity: .moderate), userId: user)
        let model = NutritionModel(
            userId: user, repository: repository, diary: SwiftDataDiaryRepository(modelContainer: store), now: { [now] in now }
        ) { person() }
        await model.load()
        #expect(model.target?.values == old && model.targetIsOutdated)
    }

    @Test func anotherGoalAsksForAnotherPlan() async throws {
        let (model, person) = try make(person(goal: .fatLoss))
        await model.load()
        try await use(model, WeightPlan(direction: .lose, pace: .steady, goalWeightKg: 74))
        #expect(!model.goalAsksForNewPlan)
        await person.change { $0.goal = .muscleGain }
        await model.follow()
        #expect(model.goalAsksForNewPlan)
    }

    @Test func thePlanModelHandsItsPlanOver() async throws {
        let (model, _) = try make(person())
        await model.load()
        let defaults = try #require(UserDefaults(suiteName: "plan-\(UUID().uuidString)"))
        let flow = NutritionPlanModel(profile: person(), record: nil, userId: user, defaults: defaults)
        flow.setEveryday(.moderate)
        flow.setStop(-1)
        #expect(await flow.use(on: model))
        #expect(model.target?.values == flow.plan.values && model.record?.plan == flow.wanted)
        #expect(NutritionPlanModel.Draft.load(userId: user, defaults: defaults) == nil)
    }
}
