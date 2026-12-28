import Foundation

/// Percentages the way the language writes them: "12%" in English, "%12" in Turkish.
enum PercentFormat {
    /// - Parameter percent: 12 for "12%".
    static func text(_ percent: Double, maxFraction: Int = 1, signed: Bool = true, locale: Locale) -> String {
        let size = pow(10, Double(maxFraction)), value = (percent * size).rounded() / size
        let number = (abs(value) / 100).formatted(.percent.precision(.fractionLength(0...maxFraction)).locale(locale))
        guard signed, value != 0 else { return number }
        return (value < 0 ? "−" : "+") + number
    }
}

/// A difference with its sign in front, a real minus and not a hyphen: "+1.5", "−2", "0".
enum SignedNumber {
    static func text(_ value: Double, maxFraction: Int = 1, locale: Locale) -> String {
        let size = pow(10, Double(maxFraction)), rounded = (value * size).rounded() / size
        let number = abs(rounded).formatted(.number.precision(.fractionLength(0...maxFraction)).locale(locale))
        return rounded == 0 ? number : (rounded < 0 ? "−" : "+") + number
    }
}
