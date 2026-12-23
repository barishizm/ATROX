import Foundation
import StrengthKit

/// Plate calculator settings (P039): default bar and the plates the user owns, kept per unit system.
enum PlatePreferences {
    static let barTypeKey = "workout.plates.bar"
    /// Custom bar weight, stored in kilograms like every other weight.
    static let customBarKgKey = "workout.plates.customBarKg"
    static func ownedKey(_ unit: PlateUnit) -> String { "workout.plates.owned.\(unit.rawValue)" }

    /// Pairs of each owned denomination used by the calculator.
    static let pairsPerPlate = 6

    static func plateUnit(_ unit: WeightUnit) -> PlateUnit { unit == .kilograms ? .kilograms : .pounds }

    static func barType(_ defaults: UserDefaults = .standard) -> BarType {
        defaults.string(forKey: barTypeKey).flatMap(BarType.init(rawValue:)) ?? .olympic20
    }

    /// The bar an exercise is loaded on; nil when no plates go on two sides of one: machines, dumbbells and bars held at
    /// one end. The catalogue calls these a barbell too, so they are named here.
    static func bar(for exerciseId: String, equipment: String?, loadConvention: String?, defaults: UserDefaults = .standard) -> BarType? {
        guard loadConvention == "total", !oneSided.contains(exerciseId) else { return nil }
        if equipment == "ez_bar" || shortBars.contains(exerciseId) { return .ez }
        guard equipment == "barbell" else { return nil }
        // The curl bar picked in the calculator for curls is not the one on the bench.
        let chosen = barType(defaults)
        return chosen == .ez ? .olympic20 : chosen
    }

    static let oneSided: Set<String> = [
        "t-bar-row-with-handle", "landmine-180s", "landmine-linear-jammer", "single-arm-linear-jammer", "one-arm-long-bar-row",
        "bent-over-one-arm-long-bar-row", "bent-over-two-arm-long-bar-row", "smith-incline-shoulder-raise",
    ]
    static let shortBars: Set<String> = ["close-grip-ez-bar-curl", "decline-ez-bar-triceps-extension"]

    /// Bar weight in the display unit.
    static func barWeight(unit: WeightUnit, defaults: UserDefaults = .standard) -> Double {
        barWeight(barType(defaults), unit: unit, defaults: defaults)
    }

    static func barWeight(_ type: BarType, unit: WeightUnit, defaults: UserDefaults = .standard) -> Double {
        if let fixed = type.weight(in: plateUnit(unit)) { return fixed }
        let kg = defaults.object(forKey: customBarKgKey) as? Double ?? 20
        return unit.value(fromKilograms: kg)
    }

    /// Owned denominations (display unit), heaviest first; every standard plate until the user changes it.
    static func ownedPlates(unit: PlateUnit, defaults: UserDefaults = .standard) -> [Double] {
        guard let text = defaults.string(forKey: ownedKey(unit)) else { return PlateDefaults.denominations(for: unit) }
        return decode(text).filter(PlateDefaults.denominations(for: unit).contains).sorted(by: >)
    }

    static func stock(unit: PlateUnit, defaults: UserDefaults = .standard) -> [PlateStock] {
        ownedPlates(unit: unit, defaults: defaults).map { PlateStock(weight: $0, pairs: pairsPerPlate) }
    }

    static func encode(_ plates: [Double]) -> String { plates.map { String($0) }.joined(separator: ",") }
    static func decode(_ text: String) -> [Double] { text.split(separator: ",").compactMap { Double($0) } }
}
