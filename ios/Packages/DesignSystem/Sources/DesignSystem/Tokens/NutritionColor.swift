import SwiftUI

/// Colours for the Calories tab. Each diary block has its own hue so the screen reads at a glance:
/// leaf green for food, sky blue for water, the brand apricot (`DSColor.highlight`) for fasting.
/// They sit at the brand palette's muted-but-vivid chroma; a scoped exception recorded in `docs/00-KARARLAR.md` (16a).
public enum NutritionPalette {
    public struct Pair: Sendable {
        public let light: RGB
        public let dark: RGB
    }

    /// Food and calories: fresh leaf green, for text, icons, strokes and fills.
    public static let green = Pair(light: RGB(hex: 0x1F7A3E), dark: RGB(hex: 0x7AD08A))
    /// Water: clear sky blue, kept apart from the brand blue by hue.
    public static let water = Pair(light: RGB(hex: 0x0F6CA3), dark: RGB(hex: 0x5BB8F0))
    /// The deep end of the water fill: the bottom of the tank, so low water never greys into the black.
    public static let waterDeep = Pair(light: RGB(hex: 0x2A86C4), dark: RGB(hex: 0x2466B8))
    /// Macros, shared by the diary bars and recipe details.
    public static let protein = Pair(light: RGB(hex: 0x2850B4), dark: RGB(hex: 0x8CADFA))
    public static let carbs = Pair(light: RGB(hex: 0x7A5200), dark: RGB(hex: 0xE9B949))
    public static let fat = Pair(light: RGB(hex: 0xA03A6A), dark: RGB(hex: 0xE58AB4))
}

public extension DSColor {
    private static func nutrition(_ pair: NutritionPalette.Pair) -> Color { Color(light: pair.light, dark: pair.dark) }

    /// Calories block: leaf green.
    static let nutritionGreen = nutrition(NutritionPalette.green)
    /// Water block: sky blue.
    static let nutritionWater = nutrition(NutritionPalette.water)
    /// Bottom of the water fill.
    static let nutritionWaterDeep = nutrition(NutritionPalette.waterDeep)
    static let nutritionProtein = nutrition(NutritionPalette.protein)
    static let nutritionCarbs = nutrition(NutritionPalette.carbs)
    static let nutritionFat = nutrition(NutritionPalette.fat)
}
