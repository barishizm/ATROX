import CoachKit
import DataKit
import Foundation
import Testing

@testable import ATROX

private struct StubFood: FoodAnalyzeService {
    let result: Result<FoodAnalysis, FoodAnalyzeError>
    func analyze(_ input: FoodAnalyzeInput, locale: String) async throws -> FoodAnalysis { try result.get() }
}

/// Answers in turn.
private actor ScriptedFood: FoodAnalyzeService {
    private var answers: [Result<FoodAnalysis, FoodAnalyzeError>]
    init(_ answers: [Result<FoodAnalysis, FoodAnalyzeError>]) { self.answers = answers }
    func analyze(_ input: FoodAnalyzeInput, locale: String) async throws -> FoodAnalysis { try answers.removeFirst().get() }
}

private let analysis = FoodAnalysis(
    mealName: "Chicken and rice",
    items: [
        FoodAnalysisItem(name: "Chicken", grams: 150, calories: 248, proteinG: 46, carbsG: 0, fatG: 5.4),
        FoodAnalysisItem(name: "Rice", grams: 200, calories: 260, proteinG: 5, carbsG: 56, fatG: 0.5),
    ],
    remaining: 2, limit: 3
)

@MainActor
struct FoodAnalyzeModelTests {
    @Test func photoAnalysisFillsTheEditor() async {
        let model = FoodAnalyzeModel(source: .photo(jpeg: Data([1]), thumbnail: Data([2])), service: StubFood(result: .success(analysis)), locale: "en")
        #expect(model.phase == .analyzing)
        await model.analyze()
        #expect(model.phase == .result)
        #expect(model.mealName == "Chicken and rice")
        #expect(model.items.count == 2)
        #expect(model.remaining == 2 && model.limit == 3)
        let input = model.makeInput()
        #expect(input.source == .photo && input.thumbnail == Data([2]))
        #expect(Int(input.calories.rounded()) == 508)
    }

    @Test func thePortionIsAlwaysWorkedOutFromTheEstimate() async {
        let model = await estimated()
        let rice = model.items[1]
        let start = model.tick(of: rice.id)
        let half = model.scale(of: rice.id).tick(factor: 0.5)
        model.setTick(half, of: rice.id)
        #expect(model.items[1].grams == 100 && model.items[1].calories == 130)
        model.rename(rice.id, to: "Bulgur")
        model.setTick(start, of: rice.id)
        #expect(model.items[1].grams == 200 && model.items[1].calories == 260, "back and forth loses nothing")
        #expect(model.items[1].name == "Bulgur")
    }

    @Test func aRemovedFoodComesBackToItsPlace() async {
        let model = await estimated()
        let chicken = model.items[0]
        model.remove(chicken.id)
        #expect(model.items.map(\.name) == ["Rice"])
        model.putBack()
        #expect(model.items.map(\.name) == ["Chicken", "Rice"] && model.removed == nil)
    }

    @Test func aMissedFoodIsAddedWithItsOwnRuler() async {
        let model = await estimated()
        let oil = FoodEntryInput(eatenAt: Date(), meal: .lunch, name: "Olive oil", calories: 120, fatG: 13.5, source: .manual)
        model.add(oil)
        model.add(oil)
        #expect(model.items.count == 4 && Set(model.items.map(\.id)).count == 4, "twice is two foods")
        #expect(Int(model.totals.calories.rounded()) == 748)
        let added = model.items[2].id
        model.setTick(model.scale(of: added).tick(factor: 2), of: added)
        #expect(Int(model.items[2].calories.rounded()) == 240)
    }

    @Test func whatTheServerDoubtsIsMarkedUntilItIsCorrected() async {
        let doubtful = FoodAnalysis(mealName: "Soup", items: [
            FoodAnalysisItem(name: "Lentil soup", grams: 250, calories: 150, proteinG: 9, carbsG: 22, fatG: 3, confidence: 0.3),
            FoodAnalysisItem(name: "Bread", grams: 50, calories: 130, proteinG: 4, carbsG: 25, fatG: 1, confidence: 0.9),
        ], remaining: 2, limit: 3)
        let model = await estimated(doubtful)
        #expect(model.unsure == [model.items[0].id])
        model.rename(model.items[0].id, to: "Tomato soup")
        #expect(model.unsure.isEmpty)
    }

    private func estimated(_ answer: FoodAnalysis = analysis) async -> FoodAnalyzeModel {
        let model = FoodAnalyzeModel(source: .photo(jpeg: Data([1]), thumbnail: nil), service: StubFood(result: .success(answer)), locale: "en")
        await model.analyze()
        return model
    }

    @Test func aCorrectionThatFailsLeavesTheEstimate() async {
        let service = ScriptedFood([.success(analysis), .failure(.offline)])
        let model = FoodAnalyzeModel(source: .photo(jpeg: Data([1]), thumbnail: nil), service: service, locale: "en")
        await model.analyze()
        let before = model.items
        model.hint = "yoghurt, not cream"
        await model.analyze()
        #expect(model.phase == .result && model.correctionError == .offline && model.items == before)
    }

    @Test func aCorrectionKeepsWhatThePersonAdded() async {
        let second = FoodAnalysis(
            mealName: "Chicken salad", items: [FoodAnalysisItem(name: "Salad", grams: 300, calories: 200, proteinG: 20, carbsG: 10, fatG: 9)],
            remaining: 1, limit: 3
        )
        let service = ScriptedFood([.success(analysis), .success(second), .success(analysis)])
        let model = FoodAnalyzeModel(source: .photo(jpeg: Data([1]), thumbnail: nil), service: service, locale: "en")
        await model.analyze()
        model.add(FoodEntryInput(eatenAt: Date(), meal: .lunch, name: "Olive oil", calories: 120, fatG: 13.5, source: .manual))
        let oil = model.items[2].id
        model.setTick(model.scale(of: oil).tick(factor: 2), of: oil)
        await model.analyze()
        #expect(model.items.map(\.name) == ["Salad", "Olive oil"] && model.mealName == "Chicken salad")
        #expect(Int(model.items[1].calories.rounded()) == 240, "with its portion")
        model.mealName = "My lunch"
        await model.analyze()
        #expect(model.mealName == "My lunch" && model.items.count == 3)
    }

    @Test func serverErrorsBecomeFailedPhases() async {
        for error in [FoodAnalyzeError.quotaExceeded(limit: 3), .notFood, .offline] {
            let model = FoodAnalyzeModel(source: .photo(jpeg: Data([1]), thumbnail: nil), service: StubFood(result: .failure(error)), locale: "en")
            await model.analyze()
            #expect(model.phase == .failed(error))
        }
    }

    @Test func noServiceMeansUnavailableNotACrash() async {
        let model = FoodAnalyzeModel(source: .photo(jpeg: Data([1]), thumbnail: nil), service: nil, locale: "en")
        await model.analyze()
        #expect(model.phase == .failed(.unavailable))
    }

    @Test func theMealIsGuessedUntilSomebodyPicksOne() async {
        let calendar = Calendar.current
        let noon = calendar.date(bySettingHour: 12, minute: 40, second: 0, of: Date()) ?? Date()
        let evening = calendar.date(bySettingHour: 19, minute: 30, second: 0, of: Date()) ?? Date()
        let model = FoodAnalyzeModel(source: .text, service: StubFood(result: .success(analysis)), locale: "en")
        model.eatenAt = noon
        model.guess(with: MealGuesser(eaten: []), knowsTime: true)
        #expect(model.meal == .lunch)
        model.eatenAt = evening
        #expect(model.meal == .dinner, "the time was corrected")
        model.description = "Chicken and rice for breakfast"
        await model.analyze()
        #expect(model.makeInput().meal == .breakfast, "the words say so")
        model.choose(.snack)
        model.eatenAt = noon
        #expect(model.meal == .snack, "a picked meal stays")
    }

    @Test func textSourceWaitsForADescriptionAndIgnoresShortOnes() async {
        let model = FoodAnalyzeModel(source: .text, service: StubFood(result: .success(analysis)), locale: "tr")
        #expect(model.phase == .input)
        model.description = "a"
        await model.analyze()
        #expect(model.phase == .input)
        model.description = "tavuk pilav"
        await model.analyze()
        #expect(model.phase == .result)
        #expect(model.makeInput().source == .text)
    }

    @Test func cannotSaveAnEmptyMeal() {
        let model = FoodAnalyzeModel(source: .text, service: nil, locale: "en")
        #expect(!model.canSave)
    }
}

private final class TestClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

@MainActor
struct NutritionModelTests {
    private let user = UUID()
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func make(now: Date = Date(timeIntervalSince1970: 1_800_000_000)) throws -> NutritionModel {
        let container = try DataStore.inMemory()
        let repository = SwiftDataNutritionRepository(modelContainer: container)
        let profile = NutritionProfile(sex: .male, ageYears: 30, heightCm: 180, weightKg: 80, goal: .muscleGain, weeklyFrequency: 4)
        return NutritionModel(userId: user, repository: repository, calendar: calendar, now: { now }) { profile }
    }

    private func entry(_ name: String, kcal: Double, at date: Date) -> FoodEntryInput {
        FoodEntryInput(eatenAt: date, meal: .lunch, name: name, calories: kcal, proteinG: 20, carbsG: 30, fatG: 10, source: .manual)
    }

    @Test func savedFoodShowsUpInTheDayTotalsAndLeft() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let model = try make(now: now)
        await model.load()
        #expect(model.target == nil)
        #expect(await model.useTyped(NutritionTargetValues(calories: 2600, proteinG: 150, carbsG: 300, fatG: 80)))
        #expect(await model.save(entry("Oats", kcal: 400, at: now)))
        #expect(await model.save(entry("Chicken", kcal: 600, at: now.addingTimeInterval(-600))))
        #expect(model.summary.calories == 1000)
        #expect(model.target?.values.calories == 2600)
        #expect(model.entries(for: .lunch).count == 2)
    }

    /// The day's list is in the order of the hours; what is taken back is what was added last.
    @Test func takingBackWaterTakesTheGlassAddedLast() async throws {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let container = try DataStore.inMemory()
        let diary = SwiftDataDiaryRepository(modelContainer: container, clock: { clock.now })
        let model = NutritionModel(
            userId: user, repository: SwiftDataNutritionRepository(modelContainer: container), diary: diary, calendar: calendar, now: { clock.now }
        ) { nil }
        await model.load()
        await model.addWater(ml: 250)
        clock.now += 60
        _ = try await diary.add(DiaryLogInput(kind: .water, at: clock.now.addingTimeInterval(-3600), amount: 500), userId: user)
        await model.load()
        #expect(model.waterMl == 750)
        await model.removeWater()
        #expect(model.waterMl == 250)
    }

    @Test func deleteRemovesTheEntry() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let model = try make(now: now)
        await model.load()
        _ = await model.save(entry("Oats", kcal: 400, at: now))
        let id = try #require(model.summary.entries.first?.id)
        await model.delete(id: id)
        #expect(model.summary.entries.isEmpty)
    }

    @Test func dayNavigationStopsAtToday() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let model = try make(now: now)
        await model.load()
        #expect(model.isToday)
        await model.select(day: now.addingTimeInterval(86_400))
        #expect(model.isToday, "cannot go into the future")
        await model.select(day: now.addingTimeInterval(-1 * 86_400))
        #expect(!model.isToday)
        await model.select(day: now)
        #expect(model.isToday)
    }

    /// The app stays in memory overnight: breakfast must not land in yesterday's diary.
    @Test func theDiaryMovesOnAfterMidnightUnlessADayWasPicked() async throws {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let repository = SwiftDataNutritionRepository(modelContainer: try DataStore.inMemory())
        let model = NutritionModel(userId: user, repository: repository, calendar: calendar, now: { clock.now }) { nil }
        await model.load()
        #expect(await model.save(entry("Dinner", kcal: 700, at: clock.now)))

        clock.now += 86_400
        await model.load()
        #expect(model.isToday && model.summary.calories == 0, "a new day starts empty")
        #expect(calendar.isDate(model.moment(), inSameDayAs: clock.now))

        await model.select(day: clock.now.addingTimeInterval(-1 * 86_400))
        clock.now += 86_400
        await model.load()
        #expect(!model.isToday && model.summary.calories == 700, "a day somebody opened stays open")
    }

    /// The plan of the last fast is offered for the next one; one that ended within the hour was a slip of the finger.
    @Test func theNextFastStartsFromThePlanOfTheLast() async throws {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let store = try DataStore.inMemory()
        let model = NutritionModel(
            userId: user, repository: SwiftDataNutritionRepository(modelContainer: store),
            diary: SwiftDataDiaryRepository(modelContainer: store), calendar: calendar, now: { clock.now }
        ) { nil }
        await model.load()
        #expect(model.usualFast.label == "16:8" && model.finishedFasts.isEmpty)
        #expect(await model.startFast(hours: 14, label: "14:10"))
        #expect(await model.startFast(hours: 18, label: "18:6") == false, "one at a time")
        clock.now += 14 * 3_600
        await model.endFast()
        #expect(model.activeFast == nil && model.finishedFasts.count == 1 && model.usualFast.hours == 14)
        #expect(await model.startFast(hours: 20, label: "20:4"))
        clock.now += 60
        await model.endFast()
        #expect(model.activeFast == nil && model.finishedFasts.count == 1)
    }

    @Test func foodSavedForAnotherDayJumpsToThatDay() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let model = try make(now: now)
        await model.load()
        let yesterday = now.addingTimeInterval(-86_400)
        #expect(await model.save(entry("Late snack", kcal: 300, at: yesterday)))
        #expect(!model.isToday)
        #expect(model.summary.calories == 300)
    }

    @Test func streakFollowsWritesAndSurvivesDayNavigation() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let model = try make(now: now)
        await model.load()
        #expect(model.streak == 0)
        #expect(await model.save(entry("Yesterday", kcal: 300, at: now.addingTimeInterval(-86_400))))
        await model.select(day: now)
        #expect(await model.save(entry("Today", kcal: 400, at: now)))
        #expect(model.streak == 2)
        await model.select(day: now.addingTimeInterval(-3 * 86_400))
        #expect(model.streak == 2, "moving between days keeps the streak")
        await model.select(day: now)
        let id = try #require(model.summary.entries.first?.id)
        await model.delete(id: id)
        #expect(model.streak == 1, "yesterday still counts while today is open")
    }

    @Test func invalidEntryIsNotSaved() async throws {
        let model = try make()
        await model.load()
        #expect(await model.save(entry("", kcal: 100, at: Date())) == false)
    }

    @Test func numbersAreWrittenForTheAppsLanguage() {
        #expect(NumberField.format(12.5, locale: Locale(identifier: "tr_TR")) == "12,5")
        #expect(NumberField.format(1234, locale: Locale(identifier: "en_US")) == "1234")
        #expect(NumberField.format(0, locale: Locale(identifier: "en_US")).isEmpty)
    }
}

struct FoodConsentStateTests {
    @Test func statusMapsToState() {
        #expect(FoodConsentModel.state(for: .granted) == .granted)
        #expect(FoodConsentModel.state(for: .declined) == .declined)
        #expect(FoodConsentModel.state(for: .notAsked) == .needed)
        #expect(FoodConsentModel.state(for: .outdated(previous: true)) == .needed)
    }
}
