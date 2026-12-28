import DataKit
import Foundation

/// Apple Health wiring of the composition root: once a user connected Health, what they enter there (a scale, the
/// Health app, another app) reaches ATROX without a button press.
extension AppContainer {
    /// Called at launch, before any view: Health's background wake-ups deliver only to observers that already run.
    func startHealthObservers() {
        guard health.isAvailable, healthImporter == nil else { return }
        healthImporter = HealthAutoImporter(
            health: health,
            measurements: { [modelContainer] in modelContainer.map { SwiftDataMeasurementRepository(modelContainer: $0) } },
            currentUser: { [weak self] in await self?.currentUser()?.id },
            onChange: { [weak self] kind in await self?.healthDataChanged(kind) }
        )
        listenToHealth()
        Task { [weak self] in await self?.enableHealthBackgroundDelivery() }
    }

    /// Sign-in and foreground: catches up on anything Health got while the app could not hear it (background delivery is
    /// throttled and stops while the device is locked).
    func importFromHealth() async {
        await healthImporter?.importWeights()
    }

    /// A Health button was pressed (the permission sheet was shown): from now on imports run by themselves.
    func healthConnected() async {
        // Observers started before any permission end with an error; start them again now that reading is allowed.
        listenToHealth()
        await enableHealthBackgroundDelivery()
        await importFromHealth()
    }

    private func listenToHealth() {
        guard let healthImporter else { return }
        healthListening?.cancel()
        healthListening = Task { await healthImporter.listen() }
    }

    private func enableHealthBackgroundDelivery() async {
        guard let user = await currentUser(), HealthConnection().isConnected(userId: user.id) else { return }
        await health.enableBackgroundDelivery()
    }

    /// Something new came from Apple Health; the pages that show it reload.
    func healthDataChanged(_ kind: HealthDataKind) {
        switch kind {
        case .weight: healthRevision += 1
        case .activeEnergy: healthEnergyRevision += 1
        }
    }
}
