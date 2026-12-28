import DataKit
import Foundation

/// The water goal: calculated from the person, today's training and the weather, or set by hand.
extension NutritionModel {
    /// The shown day's goal. A past day keeps the one it had; days from before the goal was personal have the old one.
    var waterGoalMl: Double {
        isToday ? todaysWaterGoalMl : water.day(day)?.goalMl ?? WaterNeed.drinksMl(sex: profile?.sex)
    }

    /// Everyday movement comes from the calorie plan; without one it is asked on the water page.
    var waterEveryday: ActivityLevel { target?.activity ?? chosenWaterEveryday ?? .light }
    var canChooseWaterEveryday: Bool { target == nil }

    func reloadWaterGoal() {
        customWaterGoalMl = water.customMl
        usesWeather = water.usesWeather
        todaysWeather = water.weather(on: now())
        chosenWaterEveryday = water.everyday
        waterPlan = water.plan(for: profile, everyday: target?.activity, now: now())
        todaysWaterGoalMl = water.goalMl(plan: waterPlan, sex: profile?.sex)
    }

    /// Keeps today's goal for the days to come and for the XP.
    func recordWater() {
        guard isToday, !isLoading else { return }
        water.record(goalMl: todaysWaterGoalMl, drunkMl: waterMl, on: now())
    }

    private func waterGoalChanged() {
        reloadWaterGoal()
        recordWater()
        onWaterGoalChanged?()
    }

    func setWaterEveryday(_ level: ActivityLevel) {
        water.everyday = level
        waterGoalChanged()
    }

    /// Nil goes back to the calculated goal.
    func setCustomWaterGoal(_ ml: Double?) {
        water.customMl = ml.map { min(max($0, WaterPlanner.customRange.lowerBound), WaterPlanner.customRange.upperBound) }
        waterGoalChanged()
    }

    // MARK: Weather

    /// Call it from a button: it may ask for the location.
    func turnOnWeather() async {
        water.usesWeather = true
        waterGoalChanged()
        await refreshWeather(asking: true)
    }

    func turnOffWeather() {
        water.usesWeather = false
        weatherProblem = nil
        waterGoalChanged()
    }

    /// The weather could count, and the location was never asked for.
    var canAskForWeather: Bool { weather != nil && !usesWeather && AppleDayWeather.isUndecided }

    /// Waits for the answer about the location, not for the forecast after it. A refusal leaves the weather switched off.
    func askForWeather() async {
        let reading = Task { await turnOnWeather() }
        while AppleDayWeather.isUndecided, isLoadingWeather || !usesWeather, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard AppleDayWeather.isRefused else { return }
        await reading.value
        turnOffWeather()
    }

    /// Reads the weather once a day, if the person wants it to count.
    func refreshWeather(asking: Bool = false) async {
        guard let weather, water.usesWeather, water.weather(on: now()) == nil, !isLoadingWeather else { return }
        // The diary reloads after every log; without an answer it is not asked for each time.
        if !asking, let lastWeatherTry, now().timeIntervalSince(lastWeatherTry) < 900 { return }
        lastWeatherTry = now()
        isLoadingWeather = true
        let answer = await weather.today(asking: asking)
        isLoadingWeather = false
        guard water.usesWeather else { return }
        if case .weather(let today) = answer {
            water.setWeather(today, on: now())
            weatherProblem = nil
            waterGoalChanged()
        } else {
            weatherProblem = answer
        }
    }
}
