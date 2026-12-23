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
        if !kilograms.isEmpty { defaults.set(PlatePreferences.encode(kilograms), forKey: PlatePreferences.ownedKey(.kilograms)) }
        let pounds = PlateDefaults.denominations(for: .pounds).filter { platesKg.contains(Self.kilograms(fromPounds: $0)) }
        if !pounds.isEmpty { defaults.set(PlatePreferences.encode(pounds), forKey: PlatePreferences.ownedKey(.pounds)) }
    }

    /// Field by field: what was changed on this phone since the two last agreed wins, everything else comes from the
    /// account. Before they ever agreed, an account that still holds the defaults has nothing to say.
    static func merge(device: DeviceSettings, account: DeviceSettings, last: DeviceSettings?) -> DeviceSettings {
        let untouched = DeviceSettings(SettingsInput())
        func pick<Value: Equatable>(_ field: KeyPath<DeviceSettings, Value>) -> Value {
            let keepsDevice = if let last { device[keyPath: field] != last[keyPath: field] } else {
                account[keyPath: field] == untouched[keyPath: field]
            }
            return keepsDevice ? device[keyPath: field] : account[keyPath: field]
        }
        var merged = device
        merged.theme = pick(\.theme)
        merged.showsRir = pick(\.showsRir)
        merged.restSeconds = pick(\.restSeconds)
        merged.barKg = pick(\.barKg)
        merged.platesKg = pick(\.platesKg)
        return merged
    }

    /// The next person on this phone starts from the defaults; the theme stays, it is what the sign-in page wears.
    static func forget(in defaults: UserDefaults) {
        for key in [
            WorkoutPreferences.showRirKey, WorkoutPreferences.restSecondsKey, PlatePreferences.barTypeKey, PlatePreferences.customBarKgKey,
            PlatePreferences.ownedKey(.kilograms), PlatePreferences.ownedKey(.pounds),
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

    /// What the row holds afterwards.
    @discardableResult
    func run(userId: UUID) async throws -> SettingsInput {
        var stored = try await repository.settings(userId: userId).input
        let device = DeviceSettings(defaults: defaults, theme: appearance.theme)
        let merged = DeviceSettings.merge(device: device, account: DeviceSettings(stored), last: last(userId))
        if merged != device {
            merged.write(to: defaults)
            if let theme = ThemePreference(rawValue: merged.theme), theme != appearance.theme { appearance.theme = theme }
        }
        if merged != DeviceSettings(stored) { stored = try await repository.update(merged.applied(to: stored), userId: userId).input }
        // Only now: a change that could not be saved must still count as one next time.
        defaults.set(try? JSONEncoder().encode(merged), forKey: Self.key(userId))
        return stored
    }

    private func last(_ userId: UUID) -> DeviceSettings? {
        defaults.data(forKey: Self.key(userId)).flatMap { try? JSONDecoder().decode(DeviceSettings.self, from: $0) }
    }

    private static func key(_ userId: UUID) -> String { "settings.agreed.v1.\(userId.uuidString)" }
}

extension AppContainer {
    /// Called when the main screens appear, after every pull and when a page with these settings closes. Waits for the
    /// first restore: before it, the account's row is not here yet and a new one would stand in its way.
    func syncDeviceSettings() async {
        guard let modelContainer, let user = await currentUser() else { return }
        if !isGuest, let sync, await !sync.hasEverything { return }
        let settings = DeviceSettingsSync(repository: SwiftDataSettingsRepository(modelContainer: modelContainer), appearance: appearance)
        do { try await settings.run(userId: user.id) } catch { Log.app.error("Settings could not be merged: \(error)") }
    }
}
