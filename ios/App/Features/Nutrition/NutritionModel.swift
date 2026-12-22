import DataKit
import Foundation
import Observation

/// What the automatic target needs from the profile and the latest weigh-in.
struct NutritionProfile: Sendable, Equatable {
    var sex: Sex
    var ageYears: Int
    var heightCm: Double
    var weightKg: Double?
    var goal: Goal
    var weeklyFrequency: Int
    var weightUnit: WeightUnit = .kilograms

    /// The automatic target; nil until there is a weight.
    var autoTarget: NutritionTargetValues? { autoTarget(activity: activity) }

    func autoTarget(activity: ActivityLevel) -> NutritionTargetValues? {
        guard let weightKg else { return nil }
        return NutritionTargetCalculator.target(for: .init(
            sex: sex, ageYears: ageYears, heightCm: heightCm, weightKg: weightKg, goal: goal,
            activity: activity
        ))
    }

    var activity: ActivityLevel { ActivityLevel.from(weeklyFrequency: weeklyFrequency) }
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
    private(set) var target: NutritionTargetInput?
    var profile: NutritionProfile?
    /// The shown day's water and note logs, oldest first.
    var dayLogs: [DiaryLogSnapshot] = []
    /// Recent fasts, newest first.
    var fasts: [DiaryLogSnapshot] = []
    /// Weigh-ins, newest day first.
    var weights: [MeasurementSnapshot] = []
    /// Start-of-day of every day with food logged, for the streak.
    private(set) var trackedDays: Set<Date> = []
    private(set) var isLoading = true
    private(set) var failed = false
    /// AI analyses left today, known after the first analysis (the server counts).
    var analysesLeft: Int?
    /// Active energy Apple Health recorded on the shown day, in kcal. nil until read (or without Health).
    private(set) var burnedKcal: Double?
    /// Whether the user was already shown the Health permission sheet for energy.
    private(set) var askedHealthEnergy = false

    @ObservationIgnored private let repository: any NutritionRepository
    @ObservationIgnored let diary: (any DiaryRepository)?
    @ObservationIgnored let health: (any HealthService)?
    @ObservationIgnored let healthConnection: HealthConnection
    /// Called once the user connected Health, so the first import runs at once.
    @ObservationIgnored var onHealthConnected: (@MainActor () async -> Void)?
    @ObservationIgnored let measurementRepository: (any MeasurementRepository)?
    @ObservationIgnored let loadProfile: @Sendable () async -> NutritionProfile?
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored let now: @Sendable () -> Date
    /// Called after the user logged food, water or a weigh-in, so the rewards can count it.
    @ObservationIgnored var onLogged: (@MainActor () -> Void)?

    init(
        userId: UUID, repository: any NutritionRepository, diary: (any DiaryRepository)? = nil,
        measurements: (any MeasurementRepository)? = nil, health: (any HealthService)? = nil,
        healthConnection: HealthConnection = HealthConnection(), calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { Date() },
        loadProfile: @escaping @Sendable () async -> NutritionProfile?
    ) {
        self.userId = userId
        self.repository = repository
        self.diary = diary
        self.measurementRepository = measurements
        self.health = health
        self.healthConnection = healthConnection
        self.calendar = calendar
        self.now = now
        self.loadProfile = loadProfile
        day = now()
    }

    var isToday: Bool { calendar.isDate(day, inSameDayAs: now()) }
    var canGoForward: Bool { !isToday }

    /// Days in a row with food logged, ending today (or yesterday while today is still open).
    var streak: Int { NutritionStreak.current(trackedDays: trackedDays, now: now(), calendar: calendar) }

    /// Calories the day's target allows per meal; nil without a target.
    var mealBudgets: [MealType: Int]? { target.map { MealBudget.calories(total: $0.values.calories) } }

    func calories(for meal: MealType) -> Double { entries(for: meal).reduce(0) { $0 + $1.input.calories } }

    /// Calories left to the target (negative = over); nil without a target.
    var caloriesLeft: Double? { target.map { Double($0.values.calories) - summary.calories } }

    /// Progress of the day toward the calorie target, 0…∞.
    var calorieProgress: Double {
        guard let target, target.values.calories > 0 else { return 0 }
        return summary.calories / Double(target.values.calories)
    }

    func entries(for meal: MealType) -> [FoodEntrySnapshot] { summary.entries.filter { $0.input.meal == meal } }

    func load() async {
        failed = false
        if followsToday, !isToday { day = now() }
        profile = await loadProfile()
        await reloadDiary()
        await reloadBurned()
        do {
            target = try await repository.target(userId: userId)
            try await reloadDay()
            try await reloadTrackedDays()
        } catch {
            failed = true
        }
        isLoading = false
    }

    func shiftDay(by days: Int) async {
        guard let next = calendar.date(byAdding: .day, value: days, to: day), next <= now() || days < 0 else { return }
        day = next
        try? await reloadDay()
    }

    func select(day newDay: Date) async {
        day = min(newDay, now())
        try? await reloadDay()
    }

    func goToToday() async {
        day = now()
        try? await reloadDay()
    }

    func save(_ input: FoodEntryInput) async -> Bool {
        do {
            _ = try await repository.add(input, userId: userId)
            // Show the day the food was eaten on.
            if !calendar.isDate(input.eatenAt, inSameDayAs: day) { day = input.eatenAt }
            try await reloadDay()
            try await reloadTrackedDays()
            onLogged?()
            return true
        } catch {
            return false
        }
    }

    /// What was logged before, best guess for `meal` first.
    func loggedFoods(for meal: MealType) async -> [FoodEntryInput] {
        (try? await repository.loggedFoods(userId: userId, since: now().addingTimeInterval(-LoggedFoods.window), for: meal)) ?? []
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

    @discardableResult
    func setTarget(_ input: NutritionTargetInput) async -> Bool {
        do {
            target = try await repository.setTarget(input, userId: userId)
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

    /// Never asked yet: the figure invites a tap instead of showing a number.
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
