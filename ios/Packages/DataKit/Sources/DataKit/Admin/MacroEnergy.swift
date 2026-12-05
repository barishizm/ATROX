import Foundation

/// Calories from macros (Atwater: 4 kcal/g protein and carbs, 9 kcal/g fat), for the admin editors' sanity check.
public enum MacroEnergy {
    public static func estimate(protein: Double, carbs: Double, fat: Double) -> Double {
        4 * protein + 4 * carbs + 9 * fat
    }

    /// True when `kcal` is off from the macro estimate by more than 15 % and 20 kcal, which rounding never is.
    /// Fibre, alcohol and polyols can explain a small gap, so this only suggests a fix, it never blocks saving.
    public static func isOff(kcal: Double, protein: Double, carbs: Double, fat: Double) -> Bool {
        let estimate = estimate(protein: protein, carbs: carbs, fat: fat)
        return estimate > 0 && abs(estimate - kcal) > max(20, kcal * 0.15)
    }
}
