import DataKit
import Foundation
import Observation

/// What the target needs from the profile, the latest weigh-in and the training log.
struct NutritionProfile: Sendable, Equatable {
    var sex: Sex
    var ageYears: Int
    var heightCm: Double
    var weightKg: Double?
    var goal: Goal
    var weeklyFrequency: Int
    var weightUnit: WeightUnit = .kilograms
    /// Nil: only the plan is known, no training yet.
    var training: TrainingLoad?
    /// Start-of-day of the days with a workout in the last four weeks.
    var trainedDays: Set<Date> = []
    /// Workouts and cardio finished today, for the water goal.
    var todaysExercise: [WaterPlanner.Exercise] = []

    var isMinor: Bool { ageYears < EnergyPlanner.adultAge }

    /// Nil until there is a weight.
    func input(everyday: ActivityLevel) -> EnergyPlanner.Input? { weightKg.map { input(weightKg: $0, everyday: everyday) } }

    func input(weightKg: Double, everyday: ActivityLevel) -> EnergyPlanner.Input {
        .init(
            sex: sex, ageYears: ageYears, heightCm: heightCm, weightKg: weightKg, everyday: everyday,
            training: training ?? .from(workouts: [], firstWorkout: nil, weeklyFrequency: weeklyFrequency, now: .distantPast)
        )
    }
}

/// The nutrition screen: one day's entries against the user's target.
@MainActor
@Observable
final class NutritionModel {
    let userId: UUID
    private(set) var day: Date { didSet { followsToday = isToday } }
    /// The diary was left open on what was today at the time, not on a day somebody picked: after midnight it moves on.
    @ObservationIgnored private var followsToday = true
    private(set) var summary: NutritionDay = .empty
    var target: NutritionTargetInput?
    /// The plan behind the target, and the diary row it is kept in.
    var record: TargetRecord?
    @ObservationIgnored var recordId: UUID?
    var profile: NutritionProfile?
    /// The weekly look back, once it is due.
    var checkIn: EnergyCheckIn?
    /// The shown day's water and note logs, oldest first.
    var dayLogs: [DiaryLogSnapshot] = []
    /// Today's calculated water goal; nil without a profile.
    var waterPlan: WaterPlan?
    /// The number that counts today: `waterPlan`, or the person's own.
    var todaysWaterGoalMl = WaterNeed.drinksMl(sex: nil)
    /// What `water` remembers, as the page shows it.
    var customWaterGoalMl: Double?
    var usesWeather = false
    var todaysWeather: WaterPlanner.Weather?
    var chosenWaterEveryday: ActivityLevel?
    /// Why the weather is missing although the person wants it.
    var weatherProblem: WeatherAnswer?
    var isLoadingWeather = false
    /// Recent fasts, newest first.
    var fasts: [DiaryLogSnapshot] = []
    /// Weigh-ins, newest day first.
    var weights: [MeasurementSnapshot] = []
    /// Start-of-day of every day with food logged, for the streak.
    private(set) var trackedDays: Set<Date> = []
    /// The last food added or deleted, while it can be taken back.
    var undo: FoodUndo?
    private(set) var isLoading = true
    private(set) var failed = false
    /// Active energy Apple Health recorded on the shown day, in kcal. nil until read (or without Health).
    private(set) var burnedKcal: Double?
    /// Whether the user was already shown the Health permission sheet for energy.
    private(set) var askedHealthEnergy = false

    @ObservationIgnored let repository: any NutritionRepository
    @ObservationIgnored let diary: (any DiaryRepository)?
    @ObservationIgnored let health: (any HealthService)?
    @ObservationIgnored let healthConnection: HealthConnection
    /// Called once the user connected Health, so the first import runs at once.
    @ObservationIgnored var onHealthConnected: (@MainActor () async -> Void)?
    @ObservationIgnored let water: WaterGoalStore
    @ObservationIgnored let weather: (any DayWeatherService)?
    @ObservationIgnored let measurementRepository: (any MeasurementRepository)?
    @ObservationIgnored let loadProfile: @Sendable () async -> NutritionProfile?
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored let now: @Sendable () -> Date
    /// Called after the user logged food, water or a weigh-in, so the rewards can count it.
    @ObservationIgnored var onLogged: (@MainActor () -> Void)?
    /// Called when the water goal moved without anything being logged.
    @ObservationIgnored var onWaterGoalChanged: (@MainActor () -> Void)?
    @ObservationIgnored var lastWeatherTry: Date?
    /// Called after a weigh-in: other screens calculate with it.
    @ObservationIgnored var onBodyChanged: (@MainActor () -> Void)?

    init(
        userId: UUID, repository: any NutritionRepository, diary: (any DiaryRepository)? = nil,
        measurements: (any MeasurementRepository)? = nil, health: (any HealthService)? = nil,
        healthConnection: HealthConnection = HealthConnection(), waterStore: WaterGoalStore? = nil, weather: (any DayWeatherService)? = nil,
        calendar: Calendar = .autoupdatingCurrent, now: @escaping @Sendable () -> Date = { Date() },
        loadProfile: @escaping @Sendable () async -> NutritionProfile?
    ) {
        self.userId = userId
        self.repository = repository
        self.diary = diary
        self.measurementRepository = measurements
        self.health = health
        self.healthConnection = healthConnection
        water = waterStore ?? WaterGoalStore(userId: userId, calendar: calendar)
        self.weather = weather
        self.calendar = calendar
        self.now = now
        self.loadProfile = loadProfile
        day = now()
    }

    var isToday: Bool { calendar.isDate(day, inSameDayAs: now()) }

    /// The runs of days with food logged and the freezes that hold them together.
    var streakHistory: StreakHistory { StreakHistory(trackedDays: trackedDays, now: now(), calendar: calendar) }
    var streak: Int { streakHistory.current }

    /// Calories the day's target allows per meal; nil without a target.
    var mealBudgets: [MealType: Int]? { target.map { MealBudget.calories(total: $0.values.calories) } }

    func calories(for meal: MealType) -> Double { entries(for: meal).reduce(0) { $0 + $1.input.calories } }

    func entries(for meal: MealType) -> [FoodEntrySnapshot] { summary.entries.filter { $0.input.meal == meal } }

    func load() async {
        failed = false
        if followsToday, !isToday { day = now() }
        profile = await loadProfile()
        await reloadDiary()
        await reloadBurned()
        do {
            try await reloadTarget()
            await reloadCheckIn()
            reloadWaterGoal()
            try await reloadDay()
            try await reloadTrackedDays()
        } catch {
            failed = true
        }
        isLoading = false
        recordWater()
        await refreshWeather()
    }

    func select(day newDay: Date) async {
        day = min(newDay, now())
        try? await reloadDay()
    }

    func save(_ input: FoodEntryInput) async -> Bool { await add(input) != nil }

    /// Saves a food and says which entry it became, so it can be taken back.
    func add(_ input: FoodEntryInput) async -> FoodEntrySnapshot? {
        do {
            let saved = try await repository.add(input, userId: userId)
            // Show the day the food was eaten on.
            if !calendar.isDate(input.eatenAt, inSameDayAs: day) { day = input.eatenAt }
            try await reloadDay()
            try await reloadTrackedDays()
            onLogged?()
            return saved
        } catch {
            return nil
        }
    }

    /// The same meal of the last day it was logged on, up to a week back; empty when the shown day has it already.
    func previousMeal(_ meal: MealType) async -> (day: Date, foods: [FoodEntryInput])? {
        guard entries(for: meal).isEmpty else { return nil }
        let end = calendar.startOfDay(for: day)
        guard let start = calendar.date(byAdding: .day, value: -7, to: end),
              let found = try? await repository.entries(userId: userId, from: start, to: end).filter({ $0.input.meal == meal }),
              let last = found.last else { return nil }
        let foods = found.filter { calendar.isDate($0.input.eatenAt, inSameDayAs: last.input.eatenAt) }.map(\.input)
        return (calendar.startOfDay(for: last.input.eatenAt), foods)
    }

    /// What was logged before, best guess for `meal` first.
    func loggedFoods(for meal: MealType) async -> [FoodEntryInput] {
        (try? await repository.loggedFoods(userId: userId, since: now().addingTimeInterval(-LoggedFoods.window), for: meal)) ?? []
    }

    /// Knows the last weeks and the shown day, for food that comes in without a meal.
    func mealGuesser() async -> MealGuesser {
        let shown = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: max(shown, calendar.startOfDay(for: now()))) ?? now()
        let eaten = try? await repository.eatenMeals(userId: userId, from: shown.addingTimeInterval(-MealGuesser.window), to: end)
        return MealGuesser(eaten: eaten ?? [], calendar: calendar)
    }

    func update(id: UUID, with input: FoodEntryInput) async -> Bool {
        do {
            _ = try await repository.update(id: id, with: input)
            try await reloadDay()
            try await reloadTrackedDays()
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func delete(id: UUID) async -> Bool {
        do {
            try await repository.delete(id: id)
            try await reloadDay()
            try await reloadTrackedDays()
            return true
        } catch {
            return false
        }
    }

    private func reloadDay() async throws {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return }
        let entries = try await repository.entries(userId: userId, from: start, to: end)
        summary = NutritionDay.summarize(entries, on: day, calendar: calendar)
        await reloadDayLogs()
        await reloadBurned()
    }

    /// Logging history is read a year back; a streak longer than that stops growing on screen.
    /// Only after loading and writing: moving between days does not change it. Reads dates only, no thumbnails.
    private func reloadTrackedDays() async throws {
        let today = calendar.startOfDay(for: now())
        guard let from = calendar.date(byAdding: .day, value: -365, to: today), let to = calendar.date(byAdding: .day, value: 1, to: today) else { return }
        let dates = try await repository.eatenDates(userId: userId, from: from, to: to)
        trackedDays = NutritionStreak.trackedDays(dates, calendar: calendar)
    }
}

// MARK: Apple Health energy

extension NutritionModel {
    /// Health exists on this device, so the screen can show a Burned figure.
    var showsBurned: Bool { health?.isAvailable == true }

    /// Never asked yet: a tap on the figure connects Health.
    var needsHealthConnect: Bool { showsBurned && !askedHealthEnergy }

    func reloadBurned() async {
        guard let health, health.isAvailable else { burnedKcal = nil; return }
        askedHealthEnergy = healthConnection.isConnected(userId: userId)
        burnedKcal = askedHealthEnergy ? await health.activeEnergyBurned(on: day) : nil
    }

    /// Shows the Health permission sheet for the first time, then reads the day's energy. Call it from a button.
    /// This connects Health for the whole app: weigh-ins entered there are imported from then on.
    func connectHealthEnergy() async {
        guard let health, health.isAvailable else { return }
        _ = await health.requestAuthorization()
        healthConnection.markConnected(userId: userId)
        await onHealthConnected?()
        await reloadBurned()
    }
}
