@testable import DataKit
import Testing

struct BodyCompositionTests {
    @Test func bmiIsWeightOverHeightSquared() throws {
        let bmi = try #require(BodyComposition.bmi(weightKg: 80, heightCm: 180))
        #expect(abs(bmi - 24.691) < 0.001)
    }

    @Test func ffmiUsesLeanMass() throws {
        // 80 kg at 15 % fat = 68 kg lean; 68 / 1.8² = 20.99.
        let ffmi = try #require(BodyComposition.ffmi(weightKg: 80, heightCm: 180, bodyFatPct: 15))
        #expect(abs(ffmi - 20.988) < 0.001)
    }

    @Test func missingOrImplausibleInputsGiveNothing() {
        #expect(BodyComposition.bmi(weightKg: nil, heightCm: 180) == nil)
        #expect(BodyComposition.bmi(weightKg: 80, heightCm: nil) == nil)
        #expect(BodyComposition.bmi(weightKg: 80, heightCm: 40) == nil)
        #expect(BodyComposition.ffmi(weightKg: 80, heightCm: 180, bodyFatPct: nil) == nil)
        #expect(BodyComposition.ffmi(weightKg: 80, heightCm: 180, bodyFatPct: 90) == nil)
    }

    @Test func bmiCategoryFollowsWHOBands() {
        #expect(BodyComposition.BMICategory(bmi: 18.4) == .underweight)
        #expect(BodyComposition.BMICategory(bmi: 18.5) == .normal)
        #expect(BodyComposition.BMICategory(bmi: 24.9) == .normal)
        #expect(BodyComposition.BMICategory(bmi: 25) == .overweight)
        #expect(BodyComposition.BMICategory(bmi: 29.9) == .overweight)
        #expect(BodyComposition.BMICategory(bmi: 30) == .obese)
    }
}
