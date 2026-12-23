import SwiftUI

/// What the lifted total weighs about as much as. A number of kilograms says little; eight pianos do.
struct LiftedWeight: Equatable {
    enum Thing: String, CaseIterable {
        case motorcycle, piano, car, elephant, bus, locomotive, airliner

        /// Typical weights, rounded: a mid-size motorcycle, a concert grand, a small car, an African elephant, a city bus, an
        /// electric locomotive, a fully loaded long-haul airliner.
        var kilograms: Double {
            switch self {
            case .motorcycle: 200
            case .piano: 480
            case .car: 1_200
            case .elephant: 5_000
            case .bus: 12_000
            case .locomotive: 85_000
            case .airliner: 350_000
            }
        }
    }

    let thing: Thing
    let count: Int

    /// The thing whose whole multiple comes closest, at most nine of them; nil below the lightest one.
    init?(kilograms: Double) {
        let options = Thing.allCases.compactMap { thing -> (thing: Thing, count: Int, error: Double)? in
            let count = Int((kilograms / thing.kilograms).rounded())
            guard (1...9).contains(count) else { return nil }
            return (thing, count, abs(Double(count) * thing.kilograms - kilograms) / kilograms)
        }
        // "About" is only true within a tenth.
        guard let best = options.min(by: { $0.error < $1.error }), best.error <= 0.1 else { return nil }
        thing = best.thing
        count = best.count
    }

    var text: LocalizedStringKey {
        switch thing {
        case .motorcycle: "lifted.motorcycle \(count)"
        case .piano: "lifted.piano \(count)"
        case .car: "lifted.car \(count)"
        case .elephant: "lifted.elephant \(count)"
        case .bus: "lifted.bus \(count)"
        case .locomotive: "lifted.locomotive \(count)"
        case .airliner: "lifted.airliner \(count)"
        }
    }

    /// The same words for a picture that is drawn outside a view tree.
    func string(locale: Locale) -> String {
        LocalizedText.string("lifted.\(thing.rawValue) %lld", locale: locale, count)
    }
}
