@testable import DataKit
import Foundation
import Testing

private func person(
    sex: Sex = .male, age: Int = 30, height: Double = 180, weight: Double = 80, everyday: ActivityLevel = .sedentary, minutes: Double = 240
) -> EnergyPlanner.Input {
    .init(sex: sex, ageYears: age, heightCm: height, weightKg: weight, everyday: everyday, training: .init(minutesPerWeek: minutes, isMeasured: true))
}

private func calories(_ input: EnergyPlanner.Input, _ direction: WeightDirection, _ pace: NutritionPace = .steady, goal: Double? = nil) -> Int {
    EnergyPlanner.plan(for: input, wanting: .init(direction: direction, pace: pace, goalWeightKg: goal)).values.calories
}

/// Every expected number here is worked out by hand from the formulas in docs/BESLENME-BILIMI.md.
@Suite struct EnergyPlannerTests {
    @Test func restingRateIsMifflinStJeorForAdults() {
        #expect(EnergyPlanner.restingRate(person()) == 1780) // 800 + 1125 - 150 + 5
        #expect(EnergyPlanner.restingRate(person(sex: .female)) == 1614)
        #expect(EnergyPlanner.restingRate(person(sex: .unspecified)) == 1697)
    }

    @Test func restingRateIsSchofieldUpToEighteen() {
        #expect(abs(EnergyPlanner.restingRate(person(age: 17, weight: 65)) - 1807.79) < 0.01) // 17.686 × 65 + 658.2
        #expect(abs(EnergyPlanner.restingRate(person(sex: .female, age: 18, weight: 60)) - 1495.64) < 0.01)
        #expect(EnergyPlanner.restingRate(person(age: 19)) == 1835)
    }

    @Test func thePartsAddUpToTheMaintenance() {
        let plan = EnergyPlanner.plan(for: person(), wanting: .init(direction: .maintain))
        #expect(plan.resting == 1780)
        #expect(abs(plan.everyday - 712) < 0.01)
        #expect(abs(plan.training - 114.29) < 0.01) // 2.5 MET × 80 kg × 4 h / 7 days
        #expect(plan.adjustment == 0)
        #expect(plan.values.calories == 2610)
        #expect(plan.guards.isEmpty)
    }

    @Test func directionAndPaceMoveTheTarget() {
        #expect(calories(person(), .lose) == 2090)
        #expect(calories(person(), .gain) == 2870)
        #expect(calories(person(), .lose, .gentle) > calories(person(), .lose, .steady))
        #expect(calories(person(), .lose, .steady) > calories(person(), .lose, .fast))
        #expect(calories(person(), .gain, .fast) > calories(person(), .gain, .steady))
        #expect(calories(person(), .maintain, .fast) == calories(person(), .maintain, .gentle))
    }

    @Test func moreTrainingMeansMoreFood() {
        #expect(calories(person(minutes: 360), .maintain) > calories(person(minutes: 120), .maintain))
        #expect(calories(person(minutes: 0), .maintain) == 2490)
    }

    @Test func aLargeDeficitIsMadeSmaller() {
        let heavy = EnergyPlanner.plan(
            for: person(age: 25, height: 190, weight: 120, everyday: .moderate, minutes: 300), wanting: .init(direction: .lose, pace: .fast)
        )
        #expect(heavy.adjustment == -750)
        #expect(heavy.guards == [.deficitLimited])
        let light = EnergyPlanner.plan(
            for: person(sex: .female, height: 160, weight: 50, everyday: .active, minutes: 420), wanting: .init(direction: .lose, pace: .fast)
        )
        #expect(abs(light.weeklyChangeKg + 0.5) < 0.001) // 1 % of 50 kg
        #expect(light.guards == [.deficitLimited])
    }

    @Test func nobodyLosesMoreThanOnePercentAWeekOrGoesUnderTheFloor() {
        for sex in Sex.allCases {
            for age in stride(from: 16, through: 90, by: 2) {
                for weight in stride(from: 40.0, through: 200, by: 10) {
                    for height in stride(from: 140.0, through: 210, by: 14) {
                        for pace in NutritionPace.allCases {
                            let input = person(sex: sex, age: age, height: height, weight: weight)
                            let plan = EnergyPlanner.plan(for: input, wanting: .init(direction: .lose, pace: pace))
                            #expect(plan.values.calories >= (sex == .female ? 1200 : 1500))
                            #expect(Double(plan.values.calories) >= plan.resting)
                            #expect(-plan.weeklyChangeKg <= weight * 0.01 + 0.0001)
                            #expect(plan.adjustment >= -750)
                            if age < 18 { #expect(plan.adjustment == 0) }
                        }
                    }
                }
            }
        }
    }

    @Test func theFloorHoldsForSmallPeople() {
        let woman = person(sex: .female, age: 60, height: 150, weight: 45, minutes: 0)
        let plan = EnergyPlanner.plan(for: woman, wanting: .init(direction: .lose))
        #expect(plan.values.calories == 1200)
        #expect(plan.guards.contains(.floor))
        #expect(calories(person(age: 70, height: 155, weight: 48, minutes: 0), .lose) == 1500)
    }

    @Test func minorsNeverGetADeficit() {
        let teen = person(age: 17, height: 175, weight: 85)
        let plan = EnergyPlanner.plan(for: teen, wanting: .init(direction: .lose, pace: .fast, goalWeightKg: 70))
        #expect(plan.guards == [.minor])
        #expect(plan.direction == .maintain)
        #expect(plan.values.calories >= calories(teen, .maintain))
        #expect(EnergyPlanner.floor(teen) >= Int(plan.maintenance))
        #expect(!EnergyPlanner.allowsLoss(teen))
        #expect(EnergyPlanner.weeksToGoal(for: teen, wanting: .init(direction: .lose, goalWeightKg: 70)) == nil)
    }

    @Test func nobodyUnderAHealthyWeightGetsADeficit() {
        let thin = person(weight: 55) // BMI 17
        #expect(EnergyPlanner.plan(for: thin, wanting: .init(direction: .lose)).guards == [.underweight])
        #expect(EnergyPlanner.floor(thin) >= Int(EnergyPlanner.plan(for: thin, wanting: .init(direction: .maintain)).maintenance))
        #expect(EnergyPlanner.lowestGoalWeight(heightCm: 180) == 60) // 18.5 × 3.24 = 59.94
        #expect(EnergyPlanner.suggestedGoalWeight(for: person(weight: 61), direction: .lose) == 60)
    }

    @Test func aReachedGoalKeepsTheWeight() {
        let plan = EnergyPlanner.plan(for: person(), wanting: .init(direction: .lose, goalWeightKg: 80))
        #expect(plan.guards == [.goalReached])
        #expect(plan.values.calories == 2610)
    }

    @Test func macrosAddUpAndProteinFollowsTheWeight() {
        let losing = EnergyPlanner.plan(for: person(), wanting: .init(direction: .lose)).values
        #expect(losing == NutritionTargetValues(calories: 2090, proteinG: 160, carbsG: 232, fatG: 58))
        #expect(EnergyPlanner.plan(for: person(), wanting: .init(direction: .maintain)).values.proteinG == 128)
        // Above a BMI of 30 the weight at 30 counts: 30 × 1.75² = 91.9 kg.
        #expect(EnergyPlanner.plan(for: person(height: 175, weight: 140), wanting: .init(direction: .lose)).values.proteinG == 184)
    }

    @Test func theForecastIsARange() {
        #expect(EnergyPlanner.weeksToGoal(for: person(), wanting: .init(direction: .lose, goalWeightKg: 76)) == 9...14)
        #expect(EnergyPlanner.weeksToGoal(for: person(), wanting: .init(direction: .lose)) == nil)
        #expect(EnergyPlanner.weeksToGoal(for: person(), wanting: .init(direction: .maintain, goalWeightKg: 76)) == nil)
    }

    @Test func theDialHasSevenStops() {
        for stop in -3...3 { #expect(WeightPlan(stop: stop).stop == stop) }
        #expect(WeightPlan(stop: -3).direction == .lose && WeightPlan(stop: -3).pace == .fast)
        #expect(WeightDirection(goal: .strength) == .maintain)
        #expect(WeightDirection(goal: .fatLoss) == .lose)
    }

    @Test func daysBeforeThePersonalWaterGoalKeepTheOldOne() {
        #expect(WaterNeed.drinksMl(sex: .female) == 1750)
        #expect(WaterNeed.drinksMl(sex: .male) == 2000)
        #expect(WaterNeed.drinksMl(sex: nil) == 2000)
    }
}

@Suite struct TrainingLoadTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func workout(daysAgo: Double, minutes: Double) -> (start: Date, end: Date) {
        let start = now.addingTimeInterval(-daysAgo * 86_400)
        return (start, start.addingTimeInterval(minutes * 60))
    }

    @Test func thePlanCountsUntilTheLogCoversFourWeeks() {
        let load = TrainingLoad.from(
            workouts: [workout(daysAgo: 3, minutes: 90)], firstWorkout: now.addingTimeInterval(-10 * 86_400), weeklyFrequency: 4, now: now
        )
        #expect(load == TrainingLoad(minutesPerWeek: 240, isMeasured: false))
        #expect(TrainingLoad.from(workouts: [], firstWorkout: nil, weeklyFrequency: 3, now: now).minutesPerWeek == 180)
    }

    @Test func thenTheLastFourWeeksCount() {
        let workouts = [
            workout(daysAgo: 1, minutes: 60), workout(daysAgo: 10, minutes: 80), workout(daysAgo: 20, minutes: 900), workout(daysAgo: 40, minutes: 60),
        ]
        let load = TrainingLoad.from(workouts: workouts, firstWorkout: workouts[3].start, weeklyFrequency: 4, now: now)
        #expect(load == TrainingLoad(minutesPerWeek: (60 + 80 + 150) / 4, isMeasured: true)) // a forgotten timer counts 150
    }

    @Test func aBreakLowersIt() {
        let load = TrainingLoad.from(workouts: [], firstWorkout: now.addingTimeInterval(-90 * 86_400), weeklyFrequency: 5, now: now)
        #expect(load == TrainingLoad(minutesPerWeek: 0, isMeasured: true))
    }
}

@Suite struct TargetKeeperTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func record(_ input: EnergyPlanner.Input = person(), goal: Double? = 70) -> TargetRecord {
        let plan = WeightPlan(direction: goal == nil ? .maintain : .lose, goalWeightKg: goal)
        return TargetRecord(
            plan: plan, startWeightKg: input.weightKg, startedAt: now, basis: .init(input: input, values: EnergyPlanner.plan(for: input, wanting: plan).values)
        )
    }

    @Test func aRecordSurvivesTheDiary() throws {
        var saved = record()
        saved.basis.change = .init(old: saved.basis.values, oldInput: person(weight: 85), at: now)
        saved.basis.reached = true
        #expect(DiaryLogLimits.isValid(saved.log))
        #expect(try #require(TargetRecord(saved.log)) == saved)
        let keeping = record(goal: nil)
        #expect(TargetRecord(keeping.log) == keeping)
    }

    @Test func aGoalWeightOfAnOlderVersionIsNoRecord() {
        #expect(TargetRecord(DiaryLogInput(kind: .goalWeight, at: now, amount: 70)) == nil)
    }

    @Test func aKilogramMoreOrLessChangesNothing() {
        #expect(TargetKeeper.updated(record(), input: person(weight: 79), now: now) == nil)
    }

    @Test func aRealChangeMovesTheTargetAndSaysWhy() throws {
        let moved = try #require(TargetKeeper.updated(record(), input: person(weight: 75), now: now))
        #expect(moved.basis.values.calories == 2020)
        #expect(moved.basis.change?.old.calories == 2090)
        #expect(moved.startWeightKg == 80)
        #expect(TargetKeeper.reasons(for: moved) == [.weight(old: 80, new: 75)])
        // The next small step is measured from the new target.
        #expect(TargetKeeper.updated(moved, input: person(weight: 74.5), now: now) == nil)
    }

    @Test func trainingLessLowersTheTarget() throws {
        let moved = try #require(TargetKeeper.updated(record(goal: nil), input: person(minutes: 60), now: now))
        #expect(moved.basis.values.calories < 2610)
        #expect(TargetKeeper.reasons(for: moved) == [.training(oldMinutes: 240, newMinutes: 60)])
    }

    @Test func theAnsweredMovementStays() throws {
        let moved = try #require(TargetKeeper.updated(record(person(everyday: .moderate)), input: person(weight: 70.5, everyday: .sedentary), now: now))
        #expect(moved.basis.input.everyday == .moderate)
    }

    @Test func reachingTheGoalEndsTheDeficit() throws {
        let moved = try #require(TargetKeeper.updated(record(), input: person(weight: 69.8), now: now))
        #expect(moved.basis.values.calories > 2090)
        #expect(TargetKeeper.reasons(for: moved).first == .goalReached)
    }

    /// The scale swings by a kilogram around the goal; the target must not swing by 500 kcal with it.
    @Test func aReachedGoalIsKeptUntilTheWeightClearlyMovesBack() throws {
        let reached = try #require(TargetKeeper.updated(record(), input: person(weight: 69.8), now: now))
        #expect(reached.hasReachedGoal && reached.progress(weightKg: 71) == 1)
        #expect(TargetKeeper.updated(reached, input: person(weight: 70.6), now: now) == nil)
        #expect(TargetKeeper.updated(reached, input: person(weight: 71.9), now: now) == nil)
        var seen = reached
        seen.basis.change = nil
        let keptOn = try #require(TargetKeeper.updated(seen, input: person(weight: 70.6, minutes: 60), now: now))
        #expect(keptOn.hasReachedGoal && !TargetKeeper.reasons(for: keptOn).contains(.goalReached), "said once")
        let back = try #require(TargetKeeper.updated(reached, input: person(weight: 72.5), now: now))
        #expect(!back.hasReachedGoal && back.basis.values.calories < reached.basis.values.calories - 300)
        #expect(back.energy.values == back.basis.values && reached.energy.values == reached.basis.values)
    }

    @Test func twoChangesNobodySawAreOne() throws {
        let first = try #require(TargetKeeper.updated(record(), input: person(weight: 76), now: now))
        let second = try #require(TargetKeeper.updated(first, input: person(weight: 71), now: now))
        #expect(second.basis.change?.old.calories == 2090)
    }

    /// "Your target moved: 2090 → 2090" tells nobody anything.
    @Test func thereAndBackIsNoNews() throws {
        let first = try #require(TargetKeeper.updated(record(), input: person(weight: 75), now: now))
        let back = try #require(TargetKeeper.updated(first, input: person(weight: 80), now: now))
        #expect(back.basis.values.calories == 2090 && back.basis.change == nil)
    }

    @Test func progressRunsFromStartToGoal() {
        #expect(record().progress(weightKg: 80) == 0)
        #expect(record().progress(weightKg: 75) == 0.5)
        #expect(record().progress(weightKg: 65) == 1)
        #expect(record(goal: nil).progress(weightKg: 75) == nil)
    }
}
