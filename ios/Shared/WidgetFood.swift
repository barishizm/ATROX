import AppIntents
import Foundation

/// The day's food and water for the Calories widget. A small document of its own beside `WidgetSnapshot`: it changes with
/// every bite, and the other widgets need not be drawn again for it.
struct WidgetFood: Codable, Equatable, Sendable {
    /// Whose day it is: water added on the widget is only ever saved for this person.
    var userId: UUID
    /// Start of the day the numbers belong to.
    var day: Date
    var eatenKcal: Int
    /// Nil until a daily target is set.
    var targetKcal: Int?
    var proteinG: Int
    var proteinTargetG: Int?
    var waterMl: Double
    var waterGoalMl: Double
    /// What one press on "+" adds.
    var cupMl: Double
    var usesOunces: Bool

    /// Nothing eaten yet on another day than the one written; the targets go on.
    func seen(at date: Date, calendar: Calendar = .current) -> WidgetFood {
        guard !calendar.isDate(day, inSameDayAs: date) else { return self }
        var fresh = self
        fresh.day = calendar.startOfDay(for: date)
        fresh.eatenKcal = 0
        fresh.proteinG = 0
        fresh.waterMl = 0
        return fresh
    }

    /// With the water that was added on the widget and that the app has not saved yet.
    func adding(_ taps: [WaterTap], calendar: Calendar = .current) -> WidgetFood {
        var sum = self
        for tap in taps where tap.userId == userId && calendar.isDate(tap.at, inSameDayAs: day) { sum.waterMl += tap.ml }
        return sum
    }

    /// What may still be eaten; negative above the target, nil without one.
    var leftKcal: Int? { targetKcal.map { $0 - eatenKcal } }
    var progress: Double { Self.share(Double(eatenKcal), of: targetKcal.map(Double.init)) }
    var proteinProgress: Double { Self.share(Double(proteinG), of: proteinTargetG.map(Double.init)) }
    var waterProgress: Double { Self.share(waterMl, of: waterGoalMl) }

    private static func share(_ value: Double, of target: Double?) -> Double {
        guard let target, target > 0 else { return 0 }
        return min(max(value / target, 0), 1)
    }

    /// "1.25 / 2.6 L" or "42 / 88 fl oz".
    func waterText(locale: Locale = .current) -> String { "\(number(waterMl, locale)) / \(number(waterGoalMl, locale)) \(usesOunces ? "fl oz" : "L")" }

    /// "+200 ml" or "+8 fl oz".
    func cupText(locale: Locale = .current) -> String { usesOunces ? "+\(number(cupMl, locale)) fl oz" : "+\(Int(cupMl)) ml" }

    private func number(_ ml: Double, _ locale: Locale) -> String {
        usesOunces
            ? (ml / 29.5735).formatted(.number.precision(.fractionLength(0)).locale(locale))
            : (ml / 1000).formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }
}

/// Reads and writes the document in the app group's `UserDefaults`.
struct WidgetFoodStore: Sendable {
    static let key = "widget.food.v1"
    private let defaults: SendableDefaults

    init(defaults: UserDefaults) { self.defaults = SendableDefaults(defaults) }

    static func appGroup() -> WidgetFoodStore? { AppGroupDefaults.shared().map(WidgetFoodStore.init) }

    func read() -> WidgetFood? { defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(WidgetFood.self, from: $0) } }

    /// True when the stored value changed.
    @discardableResult
    func write(_ food: WidgetFood) -> Bool {
        guard read() != food, let data = try? JSONEncoder().encode(food) else { return false }
        defaults.set(data, forKey: Self.key)
        return true
    }

    func clear() { defaults.removeObject(forKey: Self.key) }
}

/// The defaults the app and its widgets share; nil when the group is not available (a free Apple ID).
enum AppGroupDefaults {
    static func shared(id: String? = Bundle.main.infoDictionary?["AppGroupID"] as? String) -> UserDefaults? {
        guard let id, !id.isEmpty, !id.hasPrefix("$(") else { return nil }
        return UserDefaults(suiteName: id)
    }
}

// MARK: Water from the widget

/// One press on "+". The id becomes the id of the diary row, so it can never be saved twice.
struct WaterTap: Codable, Equatable, Sendable {
    var id = UUID()
    var userId: UUID
    var ml: Double
    var at: Date
}

/// Water added on the widget waits here until the app is in front and writes it to the diary: the extension has no access to
/// the database. Every press has a key of its own, so the widget and the app never overwrite each other's list.
struct WaterInbox: Sendable {
    static let prefix = "widget.water."
    private let defaults: SendableDefaults

    init(defaults: UserDefaults) { self.defaults = SendableDefaults(defaults) }

    static func appGroup() -> WaterInbox? { AppGroupDefaults.shared().map(WaterInbox.init) }

    func post(_ tap: WaterTap) {
        guard let data = try? JSONEncoder().encode(tap) else { return }
        defaults.set(data, forKey: Self.prefix + tap.id.uuidString)
    }

    /// Oldest first.
    func waiting() -> [WaterTap] {
        defaults.dictionaryRepresentation().filter { $0.key.hasPrefix(Self.prefix) }
            .compactMap { ($0.value as? Data).flatMap { try? JSONDecoder().decode(WaterTap.self, from: $0) } }
            .sorted { $0.at < $1.at }
    }

    func remove(_ tap: WaterTap) { defaults.removeObject(forKey: Self.prefix + tap.id.uuidString) }

    func clear() { waiting().forEach(remove) }
}

/// "+" on the Calories widget: one more cup, without opening the app.
struct AddWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.water.title"
    static let isDiscoverable = false
    static let openAppWhenRun = false

    @Parameter(title: "intent.water.title") var ml: Double
    @Parameter(title: "intent.water.title") var owner: String

    init() {}

    init(food: WidgetFood) {
        ml = food.cupMl
        owner = food.userId.uuidString
    }

    func perform() async throws -> some IntentResult {
        if let userId = UUID(uuidString: owner), ml > 0 { WaterInbox.appGroup()?.post(WaterTap(userId: userId, ml: ml, at: .now)) }
        return .result()
    }
}
