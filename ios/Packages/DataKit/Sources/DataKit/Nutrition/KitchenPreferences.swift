import Foundation

/// The nutrition quiz's kitchen answers. Raw values are stored on the device, so they never change.
public enum CookingSkill: String, Sendable, Codable, CaseIterable {
    case beginner, comfortable, expert

    /// The hardest recipe this cook is offered.
    public var maxDifficulty: RecipeDifficulty {
        switch self {
        case .beginner: .easy
        case .comfortable: .medium
        case .expert: .hard
        }
    }
}

public enum CookingTime: String, Sendable, Codable, CaseIterable {
    /// Up to 15 minutes, about 30 minutes, an hour or more (the quiz's labels).
    case quick, medium, relaxed

    public var maxBand: RecipeTimeBand {
        switch self {
        case .quick: .quick
        case .medium: .medium
        case .relaxed: .relaxed
        }
    }
}

/// A person's diet, and a recipe's diet tag (derived from its ingredients by the catalog build).
public enum DietStyle: String, Sendable, Codable, CaseIterable {
    case anything, vegetarian, vegan

    /// Whether someone eating this way can eat a recipe tagged `recipeDiet`.
    public func allows(_ recipeDiet: DietStyle) -> Bool {
        switch self {
        case .anything: true
        case .vegetarian: recipeDiet != .anything
        case .vegan: recipeDiet == .vegan
        }
    }
}
