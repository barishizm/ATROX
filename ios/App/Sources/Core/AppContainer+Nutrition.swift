import CoachKit
import DataKit
import Foundation

/// Food tracking wiring of the composition root.
extension AppContainer {
    /// Admin-curated barcodes first, then Open Food Facts; the barcode or search words go straight from the device.
    var packagedFoods: any PackagedFoodService {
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
        let profiles = SwiftDataProfileRepository(modelContainer: modelContainer)
        let measurements = SwiftDataMeasurementRepository(modelContainer: modelContainer)
        let userId = user.id
        let model = NutritionModel(
            userId: userId, repository: SwiftDataNutritionRepository(modelContainer: modelContainer),
            diary: SwiftDataDiaryRepository(modelContainer: modelContainer, clock: { Date() }), measurements: measurements,
            health: health
        ) {
            guard let profile = try? await profiles.profile(userId: userId)?.input else { return nil }
            let weight = try? await measurements.latest(userId: userId)?.input.weightKg
            let age = Calendar.current.dateComponents([.year], from: profile.birthDate, to: Date()).year ?? 30
            return NutritionProfile(
                sex: profile.sex, ageYears: max(age, 10), heightCm: profile.heightCm, weightKg: weight, goal: profile.goal,
                weeklyFrequency: profile.weeklyFrequency, weightUnit: profile.unitSystem == .imperial ? .pounds : .kilograms
            )
        }
        model.onLogged = { [weak self] in self?.rewardsDidLog() }
        model.onHealthConnected = { [weak self] in await self?.healthConnected() }
        return model
    }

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
