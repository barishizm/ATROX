import Foundation

public enum RecipeDifficulty: String, Sendable, Codable, CaseIterable, Comparable {
    case easy, medium, hard

    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

/// How long a recipe takes to make, in the quiz's bands: up to 15, up to 45, or more active minutes.
public enum RecipeTimeBand: String, Sendable, Codable, CaseIterable, Comparable {
    case quick, medium, relaxed

    public init(activeMinutes: Int) {
        self = activeMinutes <= 15 ? .quick : activeMinutes <= 45 ? .medium : .relaxed
    }

    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

public enum RecipeCourse: String, Sendable, Codable, CaseIterable {
    case breakfast, soup, main, side, bowl
}

/// Waiting that needs no work and is not counted in the active minutes.
public enum RecipeWait: String, Sendable, Codable, CaseIterable {
    case marinate, overnight
}

/// Calories and macros of one serving; `grams` is the serving's raw ingredient weight.
public struct RecipeNutrition: Sendable, Equatable, Decodable {
    public let kcal: Int
    public let proteinG: Double
    public let carbsG: Double
    public let fatG: Double
    public let grams: Int
}

/// The kitchen unit an ingredient is measured in. Grams stay the source of truth for nutrition; this is for cooking.
public enum RecipeUnit: String, Sendable, Codable, CaseIterable {
    case gram = "g", kilogram = "kg", milliliter = "ml", liter = "l"
    case piece, clove, bunch, can, stalk, sheet, leaf, fillet, pack
    case centimeter = "cm"

    public var isMass: Bool { self == .gram || self == .kilogram }
    public var isVolume: Bool { self == .milliliter || self == .liter }

    /// The step a scaled count is rounded to: halves for small things, quarters for the rest.
    var countStep: Double {
        switch self {
        case .clove, .stalk, .sheet, .leaf, .fillet, .centimeter: 0.5
        default: 0.25
        }
    }
}

/// An amount in a unit, ready to show: `amountText` plus the unit's label.
public struct RecipeMeasure: Sendable, Equatable {
    public let amount: Double
    public let unit: RecipeUnit

    public init(amount: Double, unit: RecipeUnit) {
        self.amount = amount
        self.unit = unit
    }

    /// 1000 g or more as kilograms, 1000 ml or more as litres.
    public var normalized: RecipeMeasure {
        switch unit {
        case .gram where amount >= 1000: RecipeMeasure(amount: amount / 1000, unit: .kilogram)
        case .milliliter where amount >= 1000: RecipeMeasure(amount: amount / 1000, unit: .liter)
        default: self
        }
    }

    /// For the singular form of a unit's label (English "1 clove", "½ clove").
    public var isSingular: Bool { amount <= 1 }

    /// The amount as a cook writes it: "4", "1½", "¾", or "1.4" ("1,4" in Turkish) for kilograms and litres.
    public func amountText(locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        if unit == .kilogram || unit == .liter {
            return amount.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(locale))
        }
        let whole = amount.rounded(.down)
        let glyph: String? = switch amount - whole {
        case 0.2..<0.3: "¼"
        case 0.45..<0.55: "½"
        case 0.7..<0.8: "¾"
        default: nil
        }
        guard let glyph else { return String(Int(amount.rounded())) }
        return whole == 0 ? glyph : "\(Int(whole))\(glyph)"
    }

    /// `amount` rounded the way a recipe would print it.
    static func rounded(amount: Double, unit: RecipeUnit) -> Double {
        if unit.isMass || unit.isVolume {
            if amount < 1 { return 1 }
            return amount < 100 ? amount.rounded() : (amount / 5).rounded() * 5
        }
        let step = unit.countStep
        return max(step, (amount / step).rounded() * step)
    }
}

public struct RecipeIngredient: Sendable, Equatable, Decodable {
    public let id: String
    /// For the whole recipe (all servings). Nutrition is always computed from grams.
    public let grams: Double
    public let name: [String: String]
    /// A household measure such as "1 tbsp", by language, written for the recipe's own serving count.
    public let note: [String: String]?
    /// The cooking amount for the whole recipe, in `unit`; nil means "show grams".
    public let amount: Double?
    /// Nil when missing or not a unit this app version knows.
    public let unit: RecipeUnit?
    /// What kind or how it is cut, by language, such as "medium" or "drained"; true at any serving count.
    public let detail: [String: String]?

    private enum CodingKeys: String, CodingKey { case id, grams, name, note, amount, unit, detail }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        grams = try container.decode(Double.self, forKey: .grams)
        name = try container.decode([String: String].self, forKey: .name)
        note = try container.decodeIfPresent([String: String].self, forKey: .note)
        amount = try? container.decodeIfPresent(Double.self, forKey: .amount)
        unit = (try? container.decodeIfPresent(String.self, forKey: .unit)).flatMap { $0.flatMap(RecipeUnit.init(rawValue:)) }
        detail = try? container.decodeIfPresent([String: String].self, forKey: .detail)
    }

    /// The measure to show when the recipe is scaled by `scale` (servings wanted ÷ the recipe's servings).
    /// Falls back to grams when the ingredient has no usable amount and unit, and for weight units.
    public func measure(scale: Double) -> RecipeMeasure {
        // A weight is always read from `grams`, so an edited weight can never disagree with a stale `amount`.
        let base: RecipeMeasure = if let amount, let unit, amount > 0, !unit.isMass {
            RecipeMeasure(amount: amount * scale, unit: unit)
        } else {
            RecipeMeasure(amount: grams * scale, unit: .gram)
        }
        let small = base.unit == .kilogram ? RecipeMeasure(amount: base.amount * 1000, unit: .gram)
            : base.unit == .liter ? RecipeMeasure(amount: base.amount * 1000, unit: .milliliter) : base
        return RecipeMeasure(amount: RecipeMeasure.rounded(amount: small.amount, unit: small.unit), unit: small.unit).normalized
    }

    /// `grams` in ounces, to the nearest quarter, never below a quarter.
    public func ounces(grams: Double) -> Double {
        max(0.25, (grams / 28.349_523_125 * 4).rounded() / 4)
    }
}

public struct RecipeText: Sendable, Equatable, Decodable {
    public let name: String
    public let summary: String
    public let steps: [String]
    public let tip: String?
}

/// A recipe from the bundled catalog (`recipes.v1.json`).
public struct Recipe: Sendable, Equatable, Identifiable, Decodable {
    public let id: String
    /// ISO country code, or "INT" for dishes without one home.
    public let cuisine: String
    public let course: RecipeCourse
    public let difficulty: RecipeDifficulty
    public let activeMinutes: Int
    public let wait: RecipeWait?
    public let servings: Int
    public let diet: DietStyle
    public let perServing: RecipeNutrition
    public let ingredients: [RecipeIngredient]
    public let translations: [String: RecipeText]
    /// File name in the `recipe-photos` bucket when an admin uploaded a photo; the bundled photo is used otherwise.
    public let photoPath: String?

    public var timeBand: RecipeTimeBand { RecipeTimeBand(activeMinutes: activeMinutes) }

    /// The text in `language` (a language code such as "tr"), else English.
    public func text(language: String) -> RecipeText {
        translations[language] ?? translations["en"] ?? translations.values.first
            ?? RecipeText(name: id, summary: "", steps: [], tip: nil)
    }

    /// How much every ingredient is multiplied by when the recipe is made for `servings`.
    public func scale(servings: Int) -> Double { Double(servings) / Double(self.servings) }

    /// An ingredient's weight when the recipe is made for `servings`.
    public func grams(of ingredient: RecipeIngredient, servings: Int) -> Double {
        ingredient.grams * Double(servings) / Double(self.servings)
    }

    /// The diary entry for eating `servings` servings.
    public func entryInput(servings: Double, language: String, meal: MealType, eatenAt: Date) -> FoodEntryInput {
        let name = text(language: language).name
        let item = FoodItemDetail(
            name: name, grams: Double(perServing.grams) * servings, calories: Double(perServing.kcal) * servings,
            proteinG: perServing.proteinG * servings, carbsG: perServing.carbsG * servings, fatG: perServing.fatG * servings
        )
        return FoodEntryInput(eatenAt: eatenAt, meal: meal, name: name, source: .manual, items: [item])
    }
}

public enum RecipeCatalog {
    private struct File: Decodable { let recipes: [Recipe] }

    /// Decodes the catalog file written by `tools/recipes/build_recipes.py`.
    public static func decodeOne(_ data: Data) throws -> Recipe {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Recipe.self, from: data)
    }

    public static func decode(_ data: Data) throws -> [Recipe] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(File.self, from: data).recipes
    }
}
