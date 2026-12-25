import DataKit
import Foundation

/// The weather the goal was calculated with, for one day. The place it belongs to is never kept.
struct WaterDayWeather: Codable, Equatable {
    var day: String
    var weather: WaterPlanner.Weather
}

/// What the water goal needs to remember, on this device: the person's own choices and the goal of every day.
struct WaterGoalStore: @unchecked Sendable {
    // UserDefaults is thread-safe.
    private let defaults: UserDefaults
    private let userId: UUID
    private let calendar: Calendar

    struct Day: Codable, Equatable {
        var goalMl: Double
        /// The lowest goal that was met that day. A workout logged afterwards raises the goal, but what was earned stays.
        var reachedMl: Double?
    }

    init(userId: UUID, defaults: UserDefaults = .device, calendar: Calendar = .autoupdatingCurrent) {
        self.userId = userId
        self.defaults = defaults
        self.calendar = calendar
    }

    /// A goal set by hand; nil = calculated.
    var customMl: Double? {
        get { defaults.object(forKey: key("custom")) as? Double }
        nonmutating set { defaults.set(newValue, forKey: key("custom")) }
    }

    /// The person asked for the weather to count.
    var usesWeather: Bool {
        get { defaults.bool(forKey: key("weather")) }
        nonmutating set { defaults.set(newValue, forKey: key("weather")) }
    }

    /// Everyday movement chosen here, for people without a calorie plan.
    var everyday: ActivityLevel? {
        get { defaults.string(forKey: key("everyday")).flatMap(ActivityLevel.init) }
        nonmutating set { defaults.set(newValue?.rawValue, forKey: key("everyday")) }
    }

    // MARK: Weather

    /// Nil when it is switched off or from another day.
    func weather(on date: Date) -> WaterPlanner.Weather? {
        guard usesWeather, let data = defaults.data(forKey: key("weather.day")),
              let stored = try? JSONDecoder().decode(WaterDayWeather.self, from: data), stored.day == name(date) else { return nil }
        return stored.weather
    }

    func setWeather(_ weather: WaterPlanner.Weather, on date: Date) {
        defaults.set(try? JSONEncoder().encode(WaterDayWeather(day: name(date), weather: weather)), forKey: key("weather.day"))
    }

    // MARK: Goal

    /// Today's goal and its parts.
    func plan(for profile: NutritionProfile?, everyday planned: ActivityLevel?, now: Date) -> WaterPlan? {
        guard let profile else { return nil }
        return WaterPlanner.plan(for: .init(
            sex: profile.sex, ageYears: profile.ageYears, weightKg: profile.weightKg, everyday: planned ?? everyday ?? .light,
            exercise: profile.todaysExercise, weather: weather(on: now)
        ))
    }

    /// The number that counts today: the person's own, else the calculated one.
    func goalMl(plan: WaterPlan?, sex: Sex?) -> Double { customMl ?? plan?.goalMl ?? WaterNeed.drinksMl(sex: sex) }

    // MARK: Days

    private var days: [String: Day] {
        defaults.data(forKey: key("days")).flatMap { try? JSONDecoder().decode([String: Day].self, from: $0) } ?? [:]
    }

    func day(_ date: Date) -> Day? { days[name(date)] }

    /// Keeps the goal of a day, and whether it has been met.
    func record(goalMl: Double, drunkMl: Double, on date: Date) {
        var all = days
        var day = all[name(date)] ?? Day(goalMl: goalMl)
        day.goalMl = goalMl
        if drunkMl >= goalMl { day.reachedMl = min(day.reachedMl ?? goalMl, goalMl) }
        guard all[name(date)] != day else { return }
        all[name(date)] = day
        defaults.set(try? JSONEncoder().encode(all), forKey: key("days"))
    }

    /// What each day had to reach, for the XP. `today` replaces today's goal unless it was met already.
    func rewardGoals(todayMl: Double, now: Date) -> [Date: Double] {
        var goals: [Date: Double] = [:]
        for (name, day) in days {
            guard let date = date(name) else { continue }
            goals[date] = day.reachedMl ?? day.goalMl
        }
        goals[calendar.startOfDay(for: now)] = day(now)?.reachedMl ?? todayMl
        return goals
    }

    // MARK: Keys

    private func key(_ name: String) -> String { "water.\(name).\(userId.uuidString)" }

    /// "2026-12-26", in the calendar of the device.
    private func name(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    private func date(_ name: String) -> Date? {
        let parts = name.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])).map { calendar.startOfDay(for: $0) }
    }
}
