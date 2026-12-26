import SwiftUI

/// Colours for the Calories tab. Each diary block has its own hue so the screen reads at a glance: green for food, blue for
/// water, `DSColor.highlight` for fasting. The values live in `Palette`, at the same lightness and chroma as everything else.
public enum NutritionPalette {
    public struct Pair: Sendable {
        public let light: RGB
        public let dark: RGB
    }

    private static func pair(_ keyPath: KeyPath<Palette, RGB>) -> Pair {
        Pair(light: Palette.light[keyPath: keyPath], dark: Palette.dark[keyPath: keyPath])
    }

    /// Food and calories, for text, icons, strokes and fills.
    public static let green = pair(\.food)
    public static let water = pair(\.water)
    /// The deep end of the water fill: the bottom of the tank, so low water never greys into the ground.
    public static let waterDeep = pair(\.waterDeep)
    /// Macros, shared by the diary bars and recipe details.
    public static let protein = pair(\.protein)
    public static let carbs = pair(\.carbs)
    public static let fat = pair(\.fat)
}

public extension DSColor {
    static let nutritionGreen = pair(\.food)
    static let nutritionWater = pair(\.water)
    static let nutritionWaterDeep = pair(\.waterDeep)
    static let nutritionProtein = pair(\.protein)
    static let nutritionCarbs = pair(\.carbs)
    static let nutritionFat = pair(\.fat)
}
