import Foundation

/// How water is written and which cups are offered: litres, or fluid ounces for people who use pounds. Stored in ml.
enum WaterUnit {
    case liters, fluidOunces

    static let mlPerFluidOunce = 29.5735

    init(weightUnit: WeightUnit?) { self = weightUnit == .pounds ? .fluidOunces : .liters }

    /// Tea glass, glass, large glass, jug.
    var cupsMl: [Double] {
        switch self {
        case .liters: [125, 250, 500, 1000]
        case .fluidOunces: [4, 8, 16, 32].map { $0 * Self.mlPerFluidOunce }
        }
    }

    /// "1.25 L" or "42 fl oz".
    func total(ml: Double, locale: Locale) -> String {
        switch self {
        case .liters: (ml / 1000).formatted(.number.precision(.fractionLength(2)).locale(locale)) + " L"
        case .fluidOunces: ounces(ml, locale: locale)
        }
    }

    /// "250 ml", "1 L" or "8 fl oz".
    func cup(ml: Double, locale: Locale) -> String {
        switch self {
        case .liters: ml >= 1000 ? "\(Int(ml / 1000)) L" : "\(Int(ml)) ml"
        case .fluidOunces: ounces(ml, locale: locale)
        }
    }

    private func ounces(_ ml: Double, locale: Locale) -> String {
        (ml / Self.mlPerFluidOunce).formatted(.number.precision(.fractionLength(0)).locale(locale)) + " fl oz"
    }
}
