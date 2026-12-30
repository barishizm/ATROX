import DataKit
import Foundation
import StrengthKit

/// The settings that belong to the person and not to the phone: theme, effort column, rest length, bar and plates. The
/// workout screen reads them from `UserDefaults`; the account's `user_settings` row carries them to the next phone.
struct DeviceSettings: Codable, Equatable {
    var theme: ThemePreference.RawValue
    var showsRir: Bool
    var restSeconds: Int
    var barKg: Double
    /// Owned plates of both units in kilograms, lightest first.
    var platesKg: [Double]

    init(_ input: SettingsInput) {
        theme = input.theme.rawValue
        showsRir = input.rirEnabled
        restSeconds = input.restTimerSeconds
        barKg = input.defaultBarKg
        platesKg = input.availablePlatesKg.sorted()
    }

    init(defaults: UserDefaults, theme: ThemePreference) {
        self.theme = theme.rawValue
        showsRir = WorkoutPreferences.showsRir(defaults)
        restSeconds = WorkoutPreferences.restSeconds(defaults)
        barKg = PlatePreferences.barWeight(unit: .kilograms, defaults: defaults)
        var plates = PlatePreferences.ownedPlates(unit: .kilograms, defaults: defaults)
        // Pound plates only once the person has chosen some: nobody owns both sets by default.
        if defaults.string(forKey: PlatePreferences.ownedKey(.pounds)) != nil {
            plates += PlatePreferences.ownedPlates(unit: .pounds, defaults: defaults).map(Self.kilograms(fromPounds:))
        }
        platesKg = plates.sorted()
    }

    func applied(to input: SettingsInput) -> SettingsInput {
        var result = input
        result.theme = ThemePreference(rawValue: theme) ?? input.theme
        result.rirEnabled = showsRir
        result.restTimerSeconds = restSeconds
        result.defaultBarKg = barKg
        result.availablePlatesKg = platesKg
        return result
    }

    func write(to defaults: UserDefaults) {
        defaults.set(showsRir, forKey: WorkoutPreferences.showRirKey)
        defaults.set(restSeconds, forKey: WorkoutPreferences.restSecondsKey)
        let bar = BarType.allCases.first { $0.weight(in: .kilograms) == barKg } ?? .custom
        defaults.set(bar.rawValue, forKey: PlatePreferences.barTypeKey)
        if bar == .custom { defaults.set(barKg, forKey: PlatePreferences.customBarKgKey) }
        let kilograms = PlateDefaults.denominations(for: .kilograms).filter(platesKg.contains)
        // No plate at all is an answer too.
        defaults.set(PlatePreferences.encode(kilograms), forKey: PlatePreferences.ownedKey(.kilograms))
        let pounds = PlateDefaults.denominations(for: .pounds).filter { platesKg.contains(Self.kilograms(fromPounds: $0)) }
        if !pounds.isEmpty || defaults.string(forKey: PlatePreferences.ownedKey(.pounds)) != nil {
            defaults.set(PlatePreferences.encode(pounds), forKey: PlatePreferences.ownedKey(.pounds))
        }
    }

    /// Field by field: what was changed on this phone since it last saw the account wins, everything else comes from the
    /// account. The first time, an account that still holds the defaults has nothing to say. `themeIsOwn`: false when nobody
    /// chose the theme of this phone, or somebody else did.
    static func merge(device: DeviceSettings, account: DeviceSettings, last: DeviceSettings?, themeIsOwn: Bool = true) -> DeviceSettings {
        let untouched = DeviceSettings(SettingsInput())
        func pick<Value: Equatable>(_ field: KeyPath<DeviceSettings, Value>) -> Value {
            let keepsDevice = if let last { device[keyPath: field] != last[keyPath: field] } else {
                account[keyPath: field] == untouched[keyPath: field]
            }
            return keepsDevice ? device[keyPath: field] : account[keyPath: field]
        }
        var merged = device
        merged.theme = last == nil && !themeIsOwn ? account.theme : pick(\.theme)
        merged.showsRir = pick(\.showsRir)
        merged.restSeconds = pick(\.restSeconds)
        merged.barKg = pick(\.barKg)
        merged.platesKg = pick(\.platesKg)
        return merged
    }

    /// The next person on this phone starts from the defaults; the theme stays, it is what the sign-in page wears. What was
    /// last seen of the account goes too: otherwise the defaults would look like changes when the same person returns.
    static func forget(in defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(DeviceSettingsSync.seenPrefix) { defaults.removeObject(forKey: key) }
        defaults.removeObject(forKey: DeviceSettingsSync.ownerKey)
        defaults.set(true, forKey: DeviceSettingsSync.foreignThemeKey)
        for key in [
            WorkoutPreferences.showRirKey, WorkoutPreferences.restSecondsKey, PlatePreferences.barTypeKey, PlatePreferences.customBarKgKey,
            PlatePreferences.ownedKey(.kilograms), PlatePreferences.ownedKey(.pounds),
            TrainingReminder.enabledKey, TrainingReminder.hourKey, TrainingReminder.minuteKey,
        ] { defaults.removeObject(forKey: key) }
    }

    /// The server keeps two decimals.
    private static func kilograms(fromPounds pounds: Double) -> Double { (pounds * 45.359237).rounded() / 100 }
}

/// Brings the phone and the account's row together, in both directions.
@MainActor
struct DeviceSettingsSync {
    let repository: any SettingsRepository
    let appearance: AppearanceSettings
    var defaults: UserDefaults = .standard

    nonisolated static let seenPrefix = "settings.seen.v2."
    nonisolated static let ownerKey = "settings.owner"
    nonisolated static let foreignThemeKey = "settings.theme.foreign"
    private static let guest = "guest"

    /// What the row holds afterwards.
    @discardableResult
    func run(userId: UUID, isGuest: Bool = false) async throws -> SettingsInput {
        // A session can end without a sign-out. Whoever comes next is somebody else, unless a guest opened an account.
        let owner = isGuest ? Self.guest : userId.uuidString
        if let before = defaults.string(forKey: Self.ownerKey), before != owner, before != Self.guest { DeviceSettings.forget(in: defaults) }
        defaults.set(owner, forKey: Self.ownerKey)

        let row = try await repository.settings(userId: userId)
        var stored = row.input
        let device = DeviceSettings(defaults: defaults, theme: appearance.theme)
        var merged = device
        // A row that was not sent yet was written here: there is nothing in it this phone does not know.
        if row.syncState == .synced {
            let themeIsOwn = defaults.string(forKey: AppearanceSettings.storageKey) != nil && !defaults.bool(forKey: Self.foreignThemeKey)
            merged = DeviceSettings.merge(device: device, account: DeviceSettings(stored), last: seen(userId), themeIsOwn: themeIsOwn)
            defaults.set(try? JSONEncoder().encode(DeviceSettings(stored)), forKey: Self.key(userId))
            defaults.removeObject(forKey: Self.foreignThemeKey)
        }
        if merged != device {
            merged.write(to: defaults)
            if let theme = ThemePreference(rawValue: merged.theme), theme != appearance.theme { appearance.theme = theme }
        }
        if merged != DeviceSettings(stored) { stored = try await repository.update(merged.applied(to: stored), userId: userId).input }
        return stored
    }

    /// The account as it was when this phone last looked: any difference to it is a change made here.
    private func seen(_ userId: UUID) -> DeviceSettings? {
        defaults.data(forKey: Self.key(userId)).flatMap { try? JSONDecoder().decode(DeviceSettings.self, from: $0) }
    }

    private static func key(_ userId: UUID) -> String { seenPrefix + userId.uuidString }
}

extension AppContainer {
    /// Called when the main screens appear, after every sync and when a page with these settings closes. Waits for the
    /// first restore: before it, the account's row is not here yet and a new one would stand in its way.
    func syncDeviceSettings() async {
        guard let modelContainer, let user = await currentUser() else { return }
        if hasServerAccount, let sync, await !sync.hasEverything { return }
        let settings = DeviceSettingsSync(repository: SwiftDataSettingsRepository(modelContainer: modelContainer), appearance: appearance)
        do { try await settings.run(userId: user.id, isGuest: isGuest) } catch { Log.app.error("Settings could not be merged: \(error)") }
    }
}
