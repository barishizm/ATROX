import CoachKit
import DataKit
import Foundation
import SwiftData

/// Food tracking wiring of the composition root.
extension AppContainer {
    /// Admin-curated barcodes first, then Open Food Facts; the barcode or search words go straight from the device.
    var packagedFoods: any PackagedFoodService {
        #if DEBUG
        if ScriptedCamera.isOn { return ScriptedPackagedFoods() }
        #endif
        guard let contentStore else { return OpenFoodFactsClient() }
        return CuratedPackagedFoodService(base: OpenFoodFactsClient(), curated: { await contentStore.packagedFood(barcode: $0) })
    }

    /// Asks the server whether the signed-in account is an admin; see `AdminAccess` for who keeps which answer.
    func refreshAdmin() async {
        let user = await currentUser()?.id
        guard let contentRemote, user != nil else { adminAccess = .none; return }
        adminAccess = adminAccess.keeping(user: user)
        let answer = try? await contentRemote.isAdmin()
        adminAccess = adminAccess.answered(answer, for: user, currentUser: await currentUser()?.id)
    }

    /// The nutrition screen's model; nil without a user or a local store.
    func makeNutritionModel() async -> NutritionModel? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        let measurements = SwiftDataMeasurementRepository(modelContainer: modelContainer)
        let userId = user.id
        let model = NutritionModel(
            userId: userId, repository: SwiftDataNutritionRepository(modelContainer: modelContainer),
            diary: SwiftDataDiaryRepository(modelContainer: modelContainer, clock: { Date() }), measurements: measurements,
            health: health, weather: Self.dayWeather
        ) { await Self.nutritionProfile(userId: userId, in: modelContainer) }
        model.onLogged = { [weak self] in self?.rewardsDidLog() }
        model.onWaterGoalChanged = { [weak self] in self?.rewards.scheduleQuietRefresh() }
        model.onBodyChanged = { [weak self] in self?.bodyChanged() }
        model.onHealthConnected = { [weak self] in await self?.healthConnected() }
        return model
    }

    private static var dayWeather: any DayWeatherService {
        #if DEBUG
        if ScriptedDayWeather.isOn { return ScriptedDayWeather() }
        #endif
        return AppleDayWeather()
    }

    /// What the daily target is calculated from: the profile, the latest weigh-in and four weeks of training.
    nonisolated static func nutritionProfile(userId: UUID, in store: ModelContainer, now: Date = Date()) async -> NutritionProfile? {
        guard let profile = try? await SwiftDataProfileRepository(modelContainer: store).profile(userId: userId)?.input else { return nil }
        let weight = try? await SwiftDataMeasurementRepository(modelContainer: store).latest(userId: userId)?.input.weightKg
        let calendar = Calendar.current
        let age = calendar.dateComponents([.year], from: profile.birthDate, to: now).year ?? 30
        let log = SwiftDataWorkoutRepository(modelContainer: store)
        let recent = ((try? await log.workouts(userId: userId, from: now.addingTimeInterval(-28 * 86_400), to: now)) ?? []).filter { !$0.isTold }
        let done = recent.compactMap { workout -> (start: Date, end: Date)? in
            guard let end = workout.endedAt else { return nil }
            // Files from other apps often carry no length: such a workout counts as an ordinary hour.
            let isUntimed = workout.source == .imported && end.timeIntervalSince(workout.startedAt) < 300
            return (workout.startedAt, isUntimed ? workout.startedAt.addingTimeInterval(3600) : end)
        }
        let first = try? await log.finishedDates(userId: userId).last
        let today = calendar.startOfDay(for: now)
        let lifted = done.filter { $0.start >= today }.map { WaterPlanner.Exercise(minutes: $0.end.timeIntervalSince($0.start) / 60) }
        let cardio = ((try? await SwiftDataDiaryRepository(modelContainer: store, clock: { Date() })
            .logs(userId: userId, kinds: [.activity], from: today, to: today.addingTimeInterval(86_400))) ?? [])
            .compactMap { CardioInput(log: $0.input) }
            .map { WaterPlanner.Exercise(minutes: Double($0.minutes), isVigorous: CardioMath.isVigorous($0)) }
        return NutritionProfile(
            sex: profile.sex, ageYears: max(age, 10), heightCm: profile.heightCm, weightKg: weight, goal: profile.goal,
            weeklyFrequency: profile.weeklyFrequency, weightUnit: profile.unitSystem == .imperial ? .pounds : .kilograms,
            training: .from(workouts: done, firstWorkout: first, weeklyFrequency: profile.weeklyFrequency, now: now),
            trainedDays: Set(done.map { calendar.startOfDay(for: $0.start) }), todaysExercise: lifted + cardio
        )
    }

    /// The weight, the profile or the training changed: a calculated target goes along even when nobody opens the diary,
    /// because the coach and the server read it too.
    func followNutritionTarget() async {
        guard let model = await makeNutritionModel() else { return }
        await model.follow()
    }

    /// The person changed the profile or weighed in; screens that calculate with it reload.
    func bodyChanged() { bodyRevision += 1 }

    /// The user's food-photo consent; one per user.
    func foodConsent() async -> FoodConsentModel? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        if let existing = foodConsentState, existing.userId == user.id { return existing }
        let model = FoodConsentModel(
            service: ConsentService(repository: SwiftDataConsentRepository(modelContainer: modelContainer)), userId: user.id,
            upload: coach?.uploadAISharingConsent
        )
        foodConsentState = model
        await model.load()
        return model
    }
}
