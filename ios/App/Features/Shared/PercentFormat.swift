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
