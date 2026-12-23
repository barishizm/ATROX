import DataKit
import Foundation
import StrengthKit
import SwiftData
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

    /// The account's row on a server that has received everything, unless told otherwise.
    private struct Account {
        let store: ModelContainer
        var repository: SwiftDataSettingsRepository { SwiftDataSettingsRepository(modelContainer: store) }

        func pushed() throws {
            let context = ModelContext(store)
            for row in try context.fetch(FetchDescriptor<UserSettings>()) { row.syncState = .synced }
            try context.save()
        }
    }

    private func repository() throws -> SwiftDataSettingsRepository { SwiftDataSettingsRepository(modelContainer: try DataStore.inMemory()) }

    /// The phone looks at the account, and what it writes is sent.
    @discardableResult
    private func visit(_ account: Account, _ defaults: UserDefaults, as person: UUID? = nil) async throws -> SettingsInput {
        let stored = try await sync(account.repository, defaults).run(userId: person ?? user)
        try account.pushed()
        return stored
    }

    @Test func aNewPhoneTakesOverWhatTheOldOneHad() async throws {
        let account = Account(store: try DataStore.inMemory())
        let old = phone()
        old.set(false, forKey: WorkoutPreferences.showRirKey)
        old.set(180, forKey: WorkoutPreferences.restSecondsKey)
        old.set(BarType.custom.rawValue, forKey: PlatePreferences.barTypeKey)
        old.set(12.5, forKey: PlatePreferences.customBarKgKey)
        old.set(PlatePreferences.encode([20, 10, 5]), forKey: PlatePreferences.ownedKey(.kilograms))
        old.set(PlatePreferences.encode([45, 25]), forKey: PlatePreferences.ownedKey(.pounds))
        let stored = try await visit(account, old)
        #expect(stored.restTimerSeconds == 180 && !stored.rirEnabled && stored.defaultBarKg == 12.5)

        let new = phone()
        try await visit(account, new)
        #expect(WorkoutPreferences.restSeconds(new) == 180 && !WorkoutPreferences.showsRir(new))
        #expect(PlatePreferences.barWeight(unit: .kilograms, defaults: new) == 12.5)
        #expect(PlatePreferences.ownedPlates(unit: .kilograms, defaults: new) == [20, 10, 5])
        #expect(PlatePreferences.ownedPlates(unit: .pounds, defaults: new) == [45, 25])
    }

    @Test func theSideThatChangedWins() async throws {
        let account = Account(store: try DataStore.inMemory())
        let first = phone(), second = phone()
        try await visit(account, first)
        try await visit(account, second)
        first.set(240, forKey: WorkoutPreferences.restSecondsKey)
        try await visit(account, first)
        // The phone looks again once its change was sent (`MainTabView`): from here on 240 is what both agree on.
        try await visit(account, first)
        second.set(false, forKey: WorkoutPreferences.showRirKey)
        let stored = try await visit(account, second)
        #expect(stored.restTimerSeconds == 240 && !stored.rirEnabled, "both changes are kept")
        #expect(WorkoutPreferences.restSeconds(second) == 240)
        // Going back to the default is a change as well.
        second.set(120, forKey: WorkoutPreferences.restSecondsKey)
        try await visit(account, second)
        try await visit(account, first)
        #expect(WorkoutPreferences.restSeconds(first) == 120)
    }

    @Test func anAccountThatWasNeverAskedChangesNothing() {
        let defaults = phone()
        defaults.set(90, forKey: WorkoutPreferences.restSecondsKey)
        let device = DeviceSettings(defaults: defaults, theme: .dark)
        #expect(DeviceSettings.merge(device: device, account: DeviceSettings(SettingsInput()), last: nil) == device)
    }

    /// Offline the row is not sent; the phone goes on changing its own settings.
    @Test func aRowThatWasNotSentYetNeverTakesAnythingBack() async throws {
        let account = try repository()
        let defaults = phone()
        for seconds in [180, 240] {
            defaults.set(seconds, forKey: WorkoutPreferences.restSecondsKey)
            #expect(try await sync(account, defaults).run(userId: user).restTimerSeconds == seconds)
        }
    }

    @Test func signingOutAndInAgainKeepsTheAccountsSettings() async throws {
        let account = Account(store: try DataStore.inMemory())
        let defaults = phone()
        defaults.set(180, forKey: WorkoutPreferences.restSecondsKey)
        try await visit(account, defaults)
        try await visit(account, defaults)
        DeviceSettings.forget(in: defaults)
        #expect(try await visit(account, defaults).restTimerSeconds == 180)
        #expect(WorkoutPreferences.restSeconds(defaults) == 180)
    }

    @Test func anotherPersonAfterAnExpiredSessionGetsNothingOfTheFirst() async throws {
        let account = Account(store: try DataStore.inMemory())
        let defaults = phone()
        defaults.set(300, forKey: WorkoutPreferences.restSecondsKey)
        defaults.set(true, forKey: TrainingReminder.enabledKey)
        try await visit(account, defaults)
        let other = try await visit(account, defaults, as: UUID())
        #expect(other.restTimerSeconds == SettingsInput().restTimerSeconds)
        #expect(!TrainingReminder.isEnabled(defaults), "a reminder is switched on by the person it is for")
    }

    @Test func whatAGuestChoseGoesAlongIntoTheAccount() async throws {
        let account = Account(store: try DataStore.inMemory())
        let defaults = phone()
        defaults.set(200, forKey: WorkoutPreferences.restSecondsKey)
        try await sync(account.repository, defaults).run(userId: UUID(), isGuest: true)
        #expect(try await visit(account, defaults).restTimerSeconds == 200)
    }

    /// "System" is also the default of the row; on a phone where nobody chose a theme it still counts.
    @Test func aThemeNobodyChoseDoesNotReplaceTheAccounts() async throws {
        let account = Account(store: try DataStore.inMemory())
        try await account.repository.update(SettingsInput(theme: .system), userId: user)
        try account.pushed()
        #expect(try await visit(account, phone()).theme == .system)
    }

    @Test func havingNoPlateReachesTheNextPhone() async throws {
        let account = Account(store: try DataStore.inMemory())
        let old = phone(), new = phone()
        old.set("", forKey: PlatePreferences.ownedKey(.kilograms))
        try await visit(account, old)
        try await visit(account, new)
        #expect(PlatePreferences.ownedPlates(unit: .kilograms, defaults: new).isEmpty)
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
