import Foundation

/// Body-composition figures shown next to the weigh-ins: BMI from weight and height, and the fat-free mass index
/// (FFMI) when a body-fat reading is known. Inputs are stored units (kg, cm, %); nil when an input is missing or
/// outside the ranges the measurement and profile forms accept.
public enum BodyComposition {
    /// Body-mass index, kg / m².
    public static func bmi(weightKg: Double?, heightCm: Double?) -> Double? {
        guard let weightKg, let meters = meters(heightCm), (30...300).contains(weightKg) else { return nil }
        return weightKg / (meters * meters)
    }

    /// The WHO adult band a BMI falls in: under 18.5, 18.5–25, 25–30, 30 and over.
    public enum BMICategory: String, Sendable, CaseIterable {
        case underweight, normal, overweight, obese

        public init(bmi: Double) {
            switch bmi {
            case ..<18.5: self = .underweight
            case ..<25: self = .normal
            case ..<30: self = .overweight
            default: self = .obese
            }
        }
    }

    /// Fat-free mass index, lean kg / m² (Kouri et al., 1995), without the height normalisation.
    public static func ffmi(weightKg: Double?, heightCm: Double?, bodyFatPct: Double?) -> Double? {
        guard let weightKg, let bodyFatPct, (2...70).contains(bodyFatPct),
              let meters = meters(heightCm), (30...300).contains(weightKg) else { return nil }
        return weightKg * (1 - bodyFatPct / 100) / (meters * meters)
    }

    private static func meters(_ heightCm: Double?) -> Double? {
        guard let heightCm, (100...250).contains(heightCm) else { return nil }
        return heightCm / 100
    }
}
