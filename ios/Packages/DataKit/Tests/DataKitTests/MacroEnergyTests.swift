@testable import DataKit
import Testing

struct MacroEnergyTests {
    @Test func estimateUsesAtwaterFactors() {
        #expect(MacroEnergy.estimate(protein: 10, carbs: 20, fat: 5) == 165)
    }

    @Test func labelRoundingIsNotFlagged() {
        // Greek yogurt bowl: 31.8 P, 48.1 C, 16.8 F is 471 kcal by macros, labelled 457.
        #expect(!MacroEnergy.isOff(kcal: 457, protein: 31.8, carbs: 48.1, fat: 16.8))
        // Small foods: a 20 kcal gap is within tolerance even when it is far over 15 %.
        #expect(!MacroEnergy.isOff(kcal: 30, protein: 2, carbs: 10, fat: 0))
    }

    @Test func realMistakesAreFlagged() {
        #expect(MacroEnergy.isOff(kcal: 457, protein: 31.8, carbs: 48.1, fat: 23))
        #expect(MacroEnergy.isOff(kcal: 0, protein: 6.3, carbs: 57.5, fat: 30.9))
    }

    @Test func noMacrosIsNeverFlagged() {
        #expect(!MacroEnergy.isOff(kcal: 250, protein: 0, carbs: 0, fat: 0))
    }
}
