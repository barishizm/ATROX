import Foundation

/// How water is written and which cups are offered: litres, or fluid ounces for people who use pounds. Stored in ml.
enum WaterUnit {
    case liters, fluidOunces

    static let mlPerFluidOunce = 29.5735

    init(weightUnit: WeightUnit?) { self = weightUnit == .pounds ? .fluidOunces : .liters }

    /// Glass, small bottle, bottle, sports bottle: what water is really sold and poured in. In ounces a cup, a small bottle, the
    /// standard 16.9 oz bottle and a sports bottle.
    var cupsMl: [Double] {
        switch self {
        case .liters: [200, 330, 500, 750]
        case .fluidOunces: [8, 12, 16.9, 24].map { $0 * Self.mlPerFluidOunce }
        }
    }

    /// "1.25 L" or "42 fl oz".
    func total(ml: Double, locale: Locale) -> String {
        switch self {
        case .liters: (ml / 1000).formatted(.number.precision(.fractionLength(2)).locale(locale)) + " L"
        case .fluidOunces: ounces(ml, locale: locale)
        }
    }

    /// A number on the ruler, without its unit: "2.5" or "85".
    func dial(ml: Double, locale: Locale) -> String {
        switch self {
        case .liters: (ml / 1000).formatted(.number.precision(.fractionLength(1)).locale(locale))
        case .fluidOunces: (ml / Self.mlPerFluidOunce).formatted(.number.precision(.fractionLength(0)).locale(locale))
        }
    }

    /// "250 ml", "1 L" or "16.9 fl oz".
    func cup(ml: Double, locale: Locale) -> String {
        switch self {
        case .liters: ml >= 1000 ? "\(Int(ml / 1000)) L" : "\(Int(ml)) ml"
        case .fluidOunces: ounces(ml, locale: locale, digits: 0...1)
        }
    }

    private func ounces(_ ml: Double, locale: Locale, digits: ClosedRange<Int> = 0...0) -> String {
        (ml / Self.mlPerFluidOunce).formatted(.number.precision(.fractionLength(digits)).locale(locale)) + " fl oz"
    }
}
