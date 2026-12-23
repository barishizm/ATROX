import DataKit
import Foundation
import StrengthKit

/// The words around a pre-filled target.
extension ActiveWorkoutModel {
    func previousText(_ input: SetInput) -> String {
        input.text { weightText(kg: $0) }
    }

    /// What to lift in a set, with its unit; without a weight only the reps ("× 12").
    func targetText(_ input: SetInput) -> String {
        input.text { "\(weightText(kg: $0)) \(unit.symbol)" }
    }

    /// How far one touch on the keypad's − and + goes.
    var keypadStep: Double {
        switch editing?.keypad.field {
        case .weight: plateStep
        case .seconds: 5
        default: 1
        }
    }

    /// "Target 62.5 kg × 8. Last time …" in the user's language (P043).
    func suggestionText(for suggestion: ProgressionSuggestion) -> String {
        let target = suggestion.weightKg > 0
            ? "\(weightText(kg: suggestion.weightKg)) \(unit.symbol) × \(suggestion.reps)" : "\(suggestion.reps)"
        let reason: String
        switch suggestion.rationale {
        case .addWeight(let kg): reason = LocalizedText.text("progression.addWeight \(increment(kg))", locale: locale)
        case .addWeightFast(let kg): reason = LocalizedText.text("progression.addWeightFast \(increment(kg))", locale: locale)
        case .addRep: reason = LocalizedText.text("progression.addRep", locale: locale)
        case .addRepsFast: reason = LocalizedText.text("progression.addRepsFast", locale: locale)
        case .holdHard: reason = LocalizedText.text("progression.holdHard", locale: locale)
        case .recovery: reason = LocalizedText.text("progression.recovery", locale: locale)
        case .deload: reason = LocalizedText.text("progression.deload", locale: locale)
        case .addRepBodyweight: reason = LocalizedText.text("progression.addRepBodyweight", locale: locale)
        }
        return LocalizedText.text("progression.target \(target) \(reason)", locale: locale)
    }

    /// "+1 rep on your weakest set": the target itself already stands in the boxes.
    func hintText(for suggestion: ProgressionSuggestion) -> String {
        switch suggestion.rationale {
        case .addWeight(let kg): LocalizedText.text("progression.hint.addWeight \(increment(kg))", locale: locale)
        case .addWeightFast(let kg): LocalizedText.text("progression.hint.addWeightFast \(increment(kg))", locale: locale)
        case .addRep: LocalizedText.text("progression.hint.addRep", locale: locale)
        case .addRepsFast: LocalizedText.text("progression.hint.addRepsFast", locale: locale)
        case .holdHard: LocalizedText.text("progression.hint.holdHard", locale: locale)
        case .recovery: LocalizedText.text("progression.hint.recovery", locale: locale)
        case .deload: LocalizedText.text("progression.hint.deload", locale: locale)
        case .addRepBodyweight: LocalizedText.text("progression.hint.addRepBodyweight", locale: locale)
        }
    }

    private func increment(_ kg: Double) -> String { "\(weightText(kg: kg)) \(unit.symbol)" }
}
