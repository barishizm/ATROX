import SwiftUI

/// Colours for the Calories screen's blocks. Each block of the diary has its own hue, so the screen reads at a glance:
/// green for food, turquoise for water, the brand orange (`DSColor.highlight`) for fasting.
/// A scoped exception to the three-brand-colour rule, recorded in `docs/00-KARARLAR.md`.
public extension DSColor {
    /// Calories: vivid green. Used for text, icons and strokes on dark surfaces.
    static let nutritionGreen = Color(light: RGB(hex: 0x0B8A3E), dark: RGB(hex: 0x2EE66B))
    /// Water: turquoise, kept clear of the brand blue.
    static let nutritionTeal = Color(light: RGB(hex: 0x00857F), dark: RGB(hex: 0x1FE0D0))
}
