import Foundation
import Testing

@testable import DataKit

@Suite struct WaterPlanTests {
    private func input(
        _ sex: Sex = .male, age: Int = 30, kg: Double? = 75, everyday: ActivityLevel = .light, exercise: [WaterPlanner.Exercise] = [],
        weather: WaterPlanner.Weather? = nil
    ) -> WaterPlanner.Input {
        .init(sex: sex, ageYears: age, weightKg: kg, everyday: everyday, exercise: exercise, weather: weather)
    }

    /// The examples printed in Yamada et al. 2022: 20 years old, PAL 1.75, 10 °C, 50 %.
    @Test func theEquationGivesThePapersExamples() {
        let day = WaterPlanner.Weather(celsius: 10, humidityPct: 50)
        let man = WaterPlanner.turnoverMl(pal: 1.75, weightKg: 70, male: 1, ageYears: 20, weather: day)
        let woman = WaterPlanner.turnoverMl(pal: 1.75, weightKg: 60, male: 0, ageYears: 20, weather: day)
        #expect((man / 100).rounded() == 32)
        #expect((woman / 100).rounded() == 27)
    }

    @Test func weightAndMovementRaiseTheGoal() {
        let ordinary = WaterPlanner.plan(for: input()).goalMl
        #expect(WaterPlanner.plan(for: input(kg: 100)).goalMl > ordinary)
        #expect(WaterPlanner.plan(for: input(everyday: .active)).goalMl > ordinary)
        #expect(WaterPlanner.plan(for: input(.female, kg: 60)).goalMl < ordinary)
    }

    @Test func nobodyGetsLessThanEFSA() {
        #expect(WaterPlanner.plan(for: input(.female, kg: 42, everyday: .sedentary)).goalMl == 1600)
        #expect(WaterPlanner.plan(for: input(.male, age: 90, kg: 50, everyday: .sedentary)).goalMl == 2000)
    }

    @Test func trainingAddsItsSweat() {
        // 7 ml × 75 kg × 1 h = 525; 12 ml × 75 kg × 0.5 h = 450.
        #expect(WaterPlanner.plan(for: input(exercise: [.init(minutes: 60)])).trainingMl == 550)
        #expect(WaterPlanner.plan(for: input(exercise: [.init(minutes: 30, isVigorous: true)])).trainingMl == 450)
        #expect(WaterPlanner.plan(for: input()).trainingMl == 0)
    }

    @Test func heatAddsAndColdTakesNothing() {
        func extra(_ celsius: Double, _ humidity: Double) -> Double {
            WaterPlanner.plan(for: input(weather: .init(celsius: celsius, humidityPct: humidity))).weatherMl
        }
        #expect(extra(-5, 95) == 0)
        #expect(extra(15, 95) == 0)
        // (1.865 × (900 − 225) − 19.66 × 15) × 0.68 = 655
        #expect(extra(30, 50) == 650)
        #expect(extra(30, 80) > extra(30, 50))
        #expect(extra(45, 100) == WaterPlanner.mostWeatherMl)
    }

    @Test func thePartsAddUpAndTheGoalHasALimit() {
        let plan = WaterPlanner.plan(for: input(exercise: [.init(minutes: 60)], weather: .init(celsius: 25, humidityPct: 50)))
        #expect(plan.goalMl == plan.baseMl + plan.trainingMl + plan.weatherMl)
        #expect(!plan.isLimited)
        let extreme = WaterPlanner.plan(for: input(
            kg: 120, everyday: .active, exercise: [.init(minutes: 500, isVigorous: true)], weather: .init(celsius: 38, humidityPct: 80)
        ))
        #expect(extreme.goalMl == WaterPlanner.mostMl)
        #expect(extreme.isLimited)
    }

    @Test func withoutAWeightAnOrdinaryOneCounts() {
        #expect(WaterPlanner.plan(for: input(kg: nil)) == WaterPlanner.plan(for: input(kg: 75)))
    }
}
