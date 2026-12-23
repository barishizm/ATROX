import Foundation

public enum MealType: String, Sendable, Codable, CaseIterable {
    case breakfast, lunch, dinner, snack

    /// The meal a food eaten at `date` most likely belongs to (used to pre-select the picker).
    public static func suggested(for date: Date, calendar: Calendar = .current) -> MealType {
        switch calendar.component(.hour, from: date) {
        case 4..<11: .breakfast
        case 11..<16: .lunch
        case 16..<22: .dinner
        default: .snack
        }
    }
}

public enum FoodSource: String, Sendable, Codable, CaseIterable {
    case photo, text, barcode, manual
}

public enum TargetMode: String, Sendable, Codable, CaseIterable {
    /// Calculated from the profile, the weight and the training; see `EnergyPlanner`.
    case auto
    /// Typed in by the user.
    case manual
}

/// Movement outside the training: sitting, partly on the feet, mostly on the feet, physical work. The server knows a
/// fifth, older value.
public enum ActivityLevel: String, Sendable, Codable, CaseIterable {
    case sedentary, light, moderate, active
    case veryActive = "very_active"
}
