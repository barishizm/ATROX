import DataKit
import Foundation
import Testing

@testable import ATROX

/// The weekly look back in the diary: when it is offered, and what the answer does.
@MainActor
@Suite struct NutritionCheckInTests {
    private let user = UUID()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// 80 kg and steady on what is meant to be a deficit: this person uses less than the formula says.
    private func model(startedDaysAgo: Double) async throws -> NutritionModel {
        let store = try DataStore.inMemory()
        let profile = NutritionProfile(
            sex: .male, ageYears: 30, heightCm: 180, weightKg: 80, goal: .fatLoss, weeklyFrequency: 4,
            training: TrainingLoad(minutesPerWeek: 240, isMeasured: true)
        )
        let input = profile.input(weightKg: 80, everyday: .sedentary)
        let plan = WeightPlan(direction: .lose, goalWeightKg: 70)
        let values = EnergyPlanner.plan(for: input, wanting: plan).values
        let food = SwiftDataNutritionRepository(modelContainer: store)
        _ = try await food.setTarget(NutritionTargetInput(mode: .auto, values: values, activity: .sedentary), userId: user)
        let diary = SwiftDataDiaryRepository(modelContainer: store, clock: { Date() })
        let record = TargetRecord(
            plan: plan, startWeightKg: 80, startedAt: now.addingTimeInterval(-startedDaysAgo * 86_400),
            basis: .init(input: input, values: values, goal: .fatLoss)
        )
        _ = try await diary.add(record.log, userId: user)
        let measurements = SwiftDataMeasurementRepository(modelContainer: store)
        let today = calendar.startOfDay(for: now)
        for day in 1...28 {
            let date = today.addingTimeInterval(Double(-day) * 86_400 + 43_200)
            _ = try await food.add(FoodEntryInput(eatenAt: date, meal: .lunch, name: "Rice", calories: 2090, source: .manual), userId: user)
            if day % 3 == 0 || day == 28 { _ = try await measurements.add(MeasurementInput(date: date, weightKg: 80), userId: user) }
        }
        let fixed = now
        let model = NutritionModel(
            userId: user, repository: food, diary: diary, measurements: measurements, calendar: calendar, now: { fixed }
        ) { profile }
        await model.load()
        return model
    }

    @Test func itIsOfferedOnceThePlanHadTimeToShow() async throws {
        #expect(try await model(startedDaysAgo: 60).checkInIsReady)
        #expect(try await !model(startedDaysAgo: 20).checkInIsReady)
    }

    @Test func theNewTargetIsUsedAndRemembered() async throws {
        let model = try await model(startedDaysAgo: 60)
        let old = try #require(model.target?.values.calories)
        let look = try #require(model.checkIn)
        #expect(await model.answer(look, accepts: true))
        await model.load()
        let new = try #require(model.target)
        #expect(new.values.calories < old && new.mode == .auto)
        #expect(model.record?.basis.input.learned == -150, "one step takes no more")
        #expect(!model.checkInIsReady, "a week until the next one")
        // The plan page starts from what was learnt, for the same everyday life only.
        let profile = try #require(model.profile)
        let defaults = try #require(UserDefaults(suiteName: "checkin-\(UUID().uuidString)"))
        let page = NutritionPlanModel(profile: profile, record: model.record, userId: user, defaults: defaults)
        #expect(page.input.learned == -150)
        page.setEveryday(.active)
        #expect(page.input.learned == nil)
        page.setEveryday(.sedentary)
        page.forgetLearned()
        #expect(page.input.learned == nil)
    }

    /// Another plan is no way around "once a week".
    @Test func aNewPlanDoesNotBringAnotherStepTheSameDay() async throws {
        let model = try await model(startedDaysAgo: 60)
        #expect(await model.answer(try #require(model.checkIn), accepts: true))
        let input = try #require(model.record?.basis.input)
        #expect(await model.use(WeightPlan(direction: .maintain), input: input))
        #expect(model.record?.basis.learnedAt == now && model.record?.basis.input.learned == -150)
        #expect(await model.makeCheckIn()?.result == nil)
    }

    @Test func keepingTheOldTargetChangesNothingButTheDate() async throws {
        let model = try await model(startedDaysAgo: 60)
        let old = model.target?.values
        #expect(await model.answer(try #require(model.checkIn), accepts: false))
        await model.load()
        #expect(model.target?.values == old && !model.checkInIsReady && model.record?.basis.input.learned == nil)
        #expect(await model.makeCheckIn()?.result != nil, "it can still be opened from the menu")
    }
}
