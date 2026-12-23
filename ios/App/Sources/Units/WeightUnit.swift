import Foundation

/// Display unit for body/barbell weight. Storage is ALWAYS kilograms; conversion happens only for display/input.
enum WeightUnit: String, CaseIterable, Codable, Sendable {
    case kilograms
    case pounds

    var unit: UnitMass { self == .kilograms ? .kilograms : .pounds }
    var symbol: String { self == .kilograms ? "kg" : "lb" }

    /// Stored kg -> value in this unit.
    func value(fromKilograms kg: Double) -> Double {
        Measurement(value: kg, unit: UnitMass.kilograms).converted(to: unit).value
    }

    /// What is on the bar for a stored set. 135 lb kept as 61.24 kg comes back as 135.01: within that rounding it is the
    /// weight that was typed.
    func loadValue(fromKilograms kg: Double) -> Double {
        let value = value(fromKilograms: kg)
        guard self == .pounds else { return value }
        let plate = (value * 4).rounded() / 4
        return abs(value - plate) < 0.0115 ? plate : value
    }

    /// Value in this unit -> stored kg.
    func kilograms(from value: Double) -> Double {
        Measurement(value: value, unit: unit).converted(to: .kilograms).value
    }

    /// Whether a number in this unit is what `kg` shows, to the two decimals of a field: nothing was changed then, and writing
    /// it back would only round the stored weight.
    func shows(_ value: Double, forKilograms kg: Double) -> Bool {
        abs(loadValue(fromKilograms: kg) - value) < 0.00501
    }

    /// Default for a region: pounds in the US, Liberia and Myanmar, kilograms elsewhere.
    static func `default`(for locale: Locale) -> WeightUnit {
        locale.measurementSystem == .us ? .pounds : .kilograms
    }
}

enum WeightFormat {
    /// A load on the bar: quarter kilos count ("31,25 kg"), so what a set shows is what is put on.
    static func load(kilograms: Double, unit: WeightUnit, locale: Locale) -> String {
        let number = unit.loadValue(fromKilograms: kilograms).formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        return "\(number) \(unit.symbol)"
    }

    /// "82,5 kg" / "220.5 lb" — at most one decimal, locale-aware separator.
    static func string(kilograms: Double, unit: WeightUnit, locale: Locale) -> String {
        let value = unit.value(fromKilograms: kilograms)
        let number = value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
        return "\(number) \(unit.symbol)"
    }

    /// The weight moved in many sets, "76.696 kg": nobody reads tenths of a kilogram in a total.
    static func total(kilograms: Double, unit: WeightUnit, locale: Locale) -> String {
        "\(unit.value(fromKilograms: kilograms).formatted(.number.precision(.fractionLength(0)).locale(locale))) \(unit.symbol)"
    }

    /// Parses user input in `unit` into stored kilograms. Returns nil for non-numeric or negative input.
    static func kilograms(from text: String, unit: WeightUnit) -> Double? {
        number(from: text).map(unit.kilograms(from:))
    }

    /// A typed number. The keyboard's decimal key follows the phone's region and not the app's language, so both "82,5"
    /// and "82.5" are eighty-two and a half everywhere; read by the language alone, one of them became 825.
    static func number(from text: String) -> Double? {
        let plain = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !plain.isEmpty, plain.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }) else { return nil }
        return Double(plain)
    }
}
