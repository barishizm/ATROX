import DesignSystem
import Foundation

extension Sequence where Element == Muscle {
    /// The muscles as one phrase: "Chest, forearms and triceps". Names stand with a capital where each has a line of its own;
    /// in a sentence only the first keeps it.
    func phrase(locale: Locale) -> String {
        enumerated().map { index, muscle in
            let name = muscle.localizedName(locale: locale)
            return index == 0 ? name : name.lowercased(with: locale)
        }
        .formatted(.list(type: .and).locale(locale))
    }
}
