import DataKit
import Foundation
import Testing

@testable import ATROX

private struct FixedWeather: DayWeatherService {
    let answer: WeatherAnswer
    func today(asking: Bool) async -> WeatherAnswer { answer }
}

@MainActor
struct WaterGoalTests {
    private let user = UUID()
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let defaults = UserDefaults(suiteName: "water-\(UUID().uuidString)")!
    private var store: WaterGoalStore { WaterGoalStore(userId: user, defaults: defaults, calendar: calendar) }

    private func model(_ answer: WeatherAnswer = .unavailable, exercise: [WaterPlanner.Exercise] = []) throws -> NutritionModel {
        let container = try DataStore.inMemory()
        var profile = NutritionProfile(sex: .male, ageYears: 30, heightCm: 180, weightKg: 75, goal: .generalHealth, weeklyFrequency: 3)
        profile.todaysExercise = exercise
        let now = now
        let result = profile
        return NutritionModel(
            userId: user, repository: SwiftDataNutritionRepository(modelContainer: container),
            diary: SwiftDataDiaryRepository(modelContainer: container, clock: { now }), waterStore: store,
            weather: FixedWeather(answer: answer), calendar: calendar, now: { now }
        ) { result }
    }

    @Test func aWorkoutRaisesTheGoal() async throws {
        let rest = try model()
        await rest.load()
        let trained = try model(exercise: [.init(minutes: 60)])
        await trained.load()
        #expect(trained.waterGoalMl == rest.waterGoalMl + 550)
    }

    @Test func theWeatherCountsOnlyWhenAskedFor() async throws {
        let model = try model(.weather(.init(celsius: 30, humidityPct: 50)))
        await model.load()
        let mild = model.waterGoalMl
        #expect(model.todaysWeather == nil)
        await model.turnOnWeather()
        #expect(model.waterGoalMl == mild + 650)
        model.turnOffWeather()
        #expect(model.waterGoalMl == mild)
        // Switched on again the same day, the weather is known already.
        await model.turnOnWeather()
        #expect(model.waterGoalMl == mild + 650)
    }

    @Test func aRefusedLocationIsSaid() async throws {
        let model = try model(.denied)
        await model.load()
        await model.turnOnWeather()
        #expect(model.weatherProblem == .denied)
        #expect(model.todaysWeather == nil)
    }

    @Test func theOwnGoalWinsUntilItIsSwitchedOff() async throws {
        let model = try model()
        await model.load()
        let calculated = model.waterGoalMl
        model.setCustomWaterGoal(3000)
        #expect(model.waterGoalMl == 3000)
        model.setCustomWaterGoal(9000)
        #expect(model.waterGoalMl == WaterPlanner.customRange.upperBound)
        model.setCustomWaterGoal(nil)
        #expect(model.waterGoalMl == calculated)
    }

    @Test func aMetGoalStaysMetWhenTheDayAsksForMore() {
        store.record(goalMl: 2300, drunkMl: 2400, on: now)
        store.record(goalMl: 2900, drunkMl: 2400, on: now)
        #expect(store.day(now) == .init(goalMl: 2900, reachedMl: 2300))
        #expect(store.rewardGoals(todayMl: 2900, now: now)[calendar.startOfDay(for: now)] == 2300)
    }

    @Test func everyDayKeepsItsOwnGoal() {
        let yesterday = now.addingTimeInterval(-86_400)
        store.record(goalMl: 2300, drunkMl: 500, on: yesterday)
        let goals = store.rewardGoals(todayMl: 3100, now: now)
        #expect(goals[calendar.startOfDay(for: yesterday)] == 2300)
        #expect(goals[calendar.startOfDay(for: now)] == 3100)
    }
}
