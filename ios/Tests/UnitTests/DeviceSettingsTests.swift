import DataKit
import Foundation
import StrengthKit
import Testing

@testable import ATROX

/// Theme, rest, bar and plates belong to the person: they reach the next phone and nobody else's.
@MainActor
@Suite struct DeviceSettingsTests {
    private let user = UUID()

    private func phone() -> UserDefaults { UserDefaults(suiteName: "device-\(UUID().uuidString)")! }

    private func sync(_ repository: any SettingsRepository, _ defaults: UserDefaults) -> DeviceSettingsSync {
        DeviceSettingsSync(repository: repository, appearance: AppearanceSettings(defaults: defaults), defaults: defaults)
    }

    private func repository() throws -> SwiftDataSettingsRepository { SwiftDataSettingsRepository(modelContainer: try DataStore.inMemory()) }

    @Test func aNewPhoneTakesOverWhatTheOldOneHad() async throws {
        let account = try repository()
        let old = phone()
        old.set(false, forKey: WorkoutPreferences.showRirKey)
        old.set(180, forKey: WorkoutPreferences.restSecondsKey)
        old.set(BarType.custom.rawValue, forKey: PlatePreferences.barTypeKey)
        old.set(12.5, forKey: PlatePreferences.customBarKgKey)
        old.set(PlatePreferences.encode([20, 10, 5]), forKey: PlatePreferences.ownedKey(.kilograms))
        old.set(PlatePreferences.encode([45, 25]), forKey: PlatePreferences.ownedKey(.pounds))
        let stored = try await sync(account, old).run(userId: user)
        #expect(stored.restTimerSeconds == 180 && !stored.rirEnabled && stored.defaultBarKg == 12.5)

        let new = phone()
        try await sync(account, new).run(userId: user)
        #expect(WorkoutPreferences.restSeconds(new) == 180 && !WorkoutPreferences.showsRir(new))
        #expect(PlatePreferences.barWeight(unit: .kilograms, defaults: new) == 12.5)
        #expect(PlatePreferences.ownedPlates(unit: .kilograms, defaults: new) == [20, 10, 5])
        #expect(PlatePreferences.ownedPlates(unit: .pounds, defaults: new) == [45, 25])
    }

    @Test func theSideThatChangedWins() async throws {
        let account = try repository()
        let first = phone(), second = phone()
        try await sync(account, first).run(userId: user)
        try await sync(account, second).run(userId: user)
        first.set(240, forKey: WorkoutPreferences.restSecondsKey)
        try await sync(account, first).run(userId: user)
        second.set(false, forKey: WorkoutPreferences.showRirKey)
        let stored = try await sync(account, second).run(userId: user)
        #expect(stored.restTimerSeconds == 240 && !stored.rirEnabled, "both changes are kept")
        #expect(WorkoutPreferences.restSeconds(second) == 240)
        // Going back to the default is a change as well.
        second.set(120, forKey: WorkoutPreferences.restSecondsKey)
        try await sync(account, second).run(userId: user)
        try await sync(account, first).run(userId: user)
        #expect(WorkoutPreferences.restSeconds(first) == 120)
    }

    @Test func anAccountThatWasNeverAskedChangesNothing() {
        let defaults = phone()
        defaults.set(90, forKey: WorkoutPreferences.restSecondsKey)
        let device = DeviceSettings(defaults: defaults, theme: .dark)
        #expect(DeviceSettings.merge(device: device, account: DeviceSettings(SettingsInput()), last: nil) == device)
    }

    @Test func unitsAndComparisonAreLeftAlone() async throws {
        let account = try repository()
        try await account.update(SettingsInput(weightUnit: .lb, lengthUnit: .inch), userId: user)
        let defaults = phone()
        defaults.set(150, forKey: WorkoutPreferences.restSecondsKey)
        let stored = try await sync(account, defaults).run(userId: user)
        #expect(stored.weightUnit == .lb && stored.lengthUnit == .inch && stored.restTimerSeconds == 150)
    }

    @Test func theNextPersonStartsFromTheDefaults() {
        let defaults = phone()
        defaults.set(300, forKey: WorkoutPreferences.restSecondsKey)
        defaults.set(PlatePreferences.encode([20]), forKey: PlatePreferences.ownedKey(.kilograms))
        DeviceSettings.forget(in: defaults)
        #expect(DeviceSettings(defaults: defaults, theme: .dark) == DeviceSettings(defaults: phone(), theme: .dark))
    }
}
