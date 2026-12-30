import DataKit
import Foundation

/// Profile wiring of the composition root.
extension AppContainer {
    /// Builds the Profile tab's model for the signed-in user; nil when there is no user or no local store.
    func makeProfileModel() async -> ProfileModel? {
        guard let modelContainer, let user = await currentUser() else { return nil }
        let model = ProfileModel(
            userId: user.id,
            email: user.email,
            isGuest: isGuest,
            isRestored: { [weak self] in
                guard let self, self.hasServerAccount, let sync = self.sync else { return true }
                return await sync.hasEverything
            },
            profiles: SwiftDataProfileRepository(modelContainer: modelContainer),
            measurements: SwiftDataMeasurementRepository(modelContainer: modelContainer),
            settings: SwiftDataSettingsRepository(modelContainer: modelContainer),
            consents: ConsentService(repository: SwiftDataConsentRepository(modelContainer: modelContainer)),
            appearance: appearance,
            health: health, contribution: contribution,
            workouts: SwiftDataWorkoutRepository(modelContainer: modelContainer)
        )
        model.onLogged = { [weak self] in self?.rewardsDidLog() }
        model.onBodyChanged = { [weak self] in self?.bodyChanged() }
        model.onHealthConnected = { [weak self] in await self?.healthConnected() }
        return model
    }
}
