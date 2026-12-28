import Foundation

/// sRGB color value with WCAG contrast math. Pure Foundation so it is unit-testable anywhere.
public struct RGB: Sendable, Equatable {
    public let r: Double
    public let g: Double
    public let b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// `0xRRGGBB`
    public init(hex: UInt32) {
        self.init(
            r: Double((hex >> 16) & 0xFF) / 255,
            g: Double((hex >> 8) & 0xFF) / 255,
            b: Double(hex & 0xFF) / 255
        )
    }

    /// WCAG 2.x relative luminance.
    public var relativeLuminance: Double {
        func channel(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    /// WCAG contrast ratio, 1...21.
    public static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let la = a.relativeLuminance
        let lb = b.relativeLuminance
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// `self` composited over `background` at `alpha` (for tinted chip backgrounds).
    public func blended(over background: RGB, alpha: Double) -> RGB {
        RGB(
            r: r * alpha + background.r * (1 - alpha),
            g: g * alpha + background.g * (1 - alpha),
            b: b * alpha + background.b * (1 - alpha)
        )
    }
}

/// Score level names — thresholds from docs/03-ML-MODEL.md:
/// 0–20 Beginner · 20–40 Developing · 40–60 Intermediate · 60–80 Advanced · 80–95 Expert · 95+ Elite.
public enum ScoreLevel: Int, CaseIterable, Sendable {
    case beginner, developing, intermediate, advanced, expert, elite

    public init(score: Double) {
        let s = score.isFinite ? score : 0
        switch s {
        case ..<20: self = .beginner
        case ..<40: self = .developing
        case ..<60: self = .intermediate
        case ..<80: self = .advanced
        case ..<95: self = .expert
        default: self = .elite
        }
    }

    /// String Catalog key (table: Localizable, bundle: DesignSystem).
    public var localizationKey: String {
        switch self {
        case .beginner: "ds.scoreLevel.beginner"
        case .developing: "ds.scoreLevel.developing"
        case .intermediate: "ds.scoreLevel.intermediate"
        case .advanced: "ds.scoreLevel.advanced"
        case .expert: "ds.scoreLevel.expert"
        case .elite: "ds.scoreLevel.elite"
        }
    }
}

/// Complete color set for one appearance. Single source of truth; `DSColor` wraps these
/// into dynamic SwiftUI colors, the widgets read them directly and tests assert WCAG AA on them.
public struct Palette: Sendable {
    // Backgrounds (low → high elevation)
    public let background: RGB
    public let surface: RGB
    public let surfaceRaised: RGB
    public let surfaceOverlay: RGB
    public let separator: RGB
    /// The lit upper part of a card and the two ends of its edge.
    public let surfaceTop: RGB
    public let edgeTop: RGB
    public let edgeBottom: RGB
    // Text
    public let textPrimary: RGB
    public let textSecondary: RGB
    public let textTertiary: RGB
    // Action. `accent` is the foreground-safe tone (text, icons, strokes: AA on every surface);
    // `accentFill` is for fills (main button, bars, selected chips) with `onAccent` on top.
    public let accent: RGB
    public let accentFill: RGB
    public let onAccent: RGB
    // Earned (record, goal, milestone), same split: `highlight` for foreground, `highlightFill` for fills with `onHighlight` on top.
    public let highlight: RGB
    public let highlightFill: RGB
    public let onHighlight: RGB
    // The day streak burns: `flame` for words, the other three for the picture of the flame, from its tip to its core.
    public let flame: RGB
    public let flameTip: RGB
    public let flameFill: RGB
    public let flameCore: RGB
    // The streak on a freeze: `ice` for words, the other three for the flame in ice. Paler and greener than the blue of XP.
    public let ice: RGB
    public let iceTip: RGB
    public let iceFill: RGB
    public let iceDeep: RGB
    // XP: `xp` for words, `xpFill` for the bolt, rings and bars. An electric blue, well away from the pale one of water.
    public let xp: RGB
    public let xpFill: RGB
    // Status
    public let success: RGB
    public let warning: RGB
    public let error: RGB
    /// A gauge nearing its limit and at it: fills only, stronger than the text tones above.
    public let nearLimit: RGB
    public let atLimit: RGB
    // Calories tab: food, water (and the bottom of the tank), macros
    public let food: RGB
    public let water: RGB
    public let waterDeep: RGB
    public let protein: RGB
    public let carbs: RGB
    public let fat: RGB
    // Score scale, indexed by `ScoreLevel.rawValue`
    public let levels: [RGB]
    /// The same steps for shapes (dots, bars, rings). Never for words: on the light ground they are too pale to read.
    public let levelFills: [RGB]

    public func level(_ level: ScoreLevel) -> RGB { levels[level.rawValue] }
    public func levelFill(_ level: ScoreLevel) -> RGB { levelFills[level.rawValue] }

    // The action is plain white (ink on the light ground) and the greys have no hue at all: colour is left to what it says
    // something about, the levels, the macros, water, the brass of what was earned, the fire of the streak and the blue of XP. Worked out in OKLCH by
    // docs/yayin/ui/palet.py, which also moves each tone until it holds 4.5:1.
    public static let dark = Palette(
        background: RGB(hex: 0x151515),
        surface: RGB(hex: 0x202020),
        surfaceRaised: RGB(hex: 0x2B2B2B),
        surfaceOverlay: RGB(hex: 0x353535),
        separator: RGB(hex: 0x383838),
        surfaceTop: RGB(hex: 0x282828),
        edgeTop: RGB(hex: 0x484848),
        edgeBottom: RGB(hex: 0x222222),
        textPrimary: RGB(hex: 0xF3F3F3),
        textSecondary: RGB(hex: 0xB6B6B6),
        textTertiary: RGB(hex: 0x9B9B9B),
        accent: RGB(hex: 0xFFFFFF),
        accentFill: RGB(hex: 0xFFFFFF),
        onAccent: RGB(hex: 0x111111),
        highlight: RGB(hex: 0xE6C36B),
        highlightFill: RGB(hex: 0xE6C36B),
        onHighlight: RGB(hex: 0x171717),
        flame: RGB(hex: 0xFF7738),
        flameTip: RGB(hex: 0xF72D23),
        flameFill: RGB(hex: 0xFE7824),
        flameCore: RGB(hex: 0xFFCD45),
        ice: RGB(hex: 0x69CEE6),
        iceTip: RGB(hex: 0xDCF8FB),
        iceFill: RGB(hex: 0x5CD0EA),
        iceDeep: RGB(hex: 0x068BC0),
        xp: RGB(hex: 0x60A7FF),
        xpFill: RGB(hex: 0x3692FE),
        success: RGB(hex: 0xFFFFFF),
        warning: RGB(hex: 0xF6B669),
        error: RGB(hex: 0xFB8276),
        nearLimit: RGB(hex: 0xFFA63D),
        atLimit: RGB(hex: 0xFF3B30),
        food: RGB(hex: 0xFFFFFF),
        water: RGB(hex: 0x6EC3EB),
        waterDeep: RGB(hex: 0x1B6A95),
        protein: RGB(hex: 0xB3ABEA),
        carbs: RGB(hex: 0xE6C36B),
        fat: RGB(hex: 0xE88E8E),
        levels: [RGB(hex: 0xA3A3A3), RGB(hex: 0x74B8DB), RGB(hex: 0xADA5E3),
                 RGB(hex: 0xEA95C1), RGB(hex: 0xF39B71), RGB(hex: 0xF2C867)],
        levelFills: [RGB(hex: 0xA3A3A3), RGB(hex: 0x74B8DB), RGB(hex: 0xADA5E3),
                 RGB(hex: 0xEA95C1), RGB(hex: 0xF39B71), RGB(hex: 0xF2C867)]
    )
    public static let light = Palette(
        background: RGB(hex: 0xF3F3F3),
        surface: RGB(hex: 0xFFFFFF),
        surfaceRaised: RGB(hex: 0xEDEDED),
        surfaceOverlay: RGB(hex: 0xE3E3E3),
        separator: RGB(hex: 0xD6D6D6),
        surfaceTop: RGB(hex: 0xFFFFFF),
        edgeTop: RGB(hex: 0xD6D6D6),
        edgeBottom: RGB(hex: 0xD6D6D6),
        textPrimary: RGB(hex: 0x171717),
        textSecondary: RGB(hex: 0x4D4D4D),
        textTertiary: RGB(hex: 0x5C5C5C),
        accent: RGB(hex: 0x111111),
        accentFill: RGB(hex: 0x111111),
        onAccent: RGB(hex: 0xFFFFFF),
        highlight: RGB(hex: 0x735800),
        highlightFill: RGB(hex: 0xE6C36B),
        onHighlight: RGB(hex: 0x171717),
        flame: RGB(hex: 0x9D3C03),
        flameTip: RGB(hex: 0xF72D23),
        flameFill: RGB(hex: 0xFE7824),
        flameCore: RGB(hex: 0xFFCD45),
        ice: RGB(hex: 0x056374),
        iceTip: RGB(hex: 0xDCF8FB),
        iceFill: RGB(hex: 0x5CD0EA),
        iceDeep: RGB(hex: 0x068BC0),
        xp: RGB(hex: 0x0159AE),
        xpFill: RGB(hex: 0x0278E7),
        success: RGB(hex: 0x111111),
        warning: RGB(hex: 0x825100),
        error: RGB(hex: 0x9E2D28),
        nearLimit: RGB(hex: 0xE07A10),
        atLimit: RGB(hex: 0xD8261C),
        food: RGB(hex: 0x111111),
        water: RGB(hex: 0x026283),
        waterDeep: RGB(hex: 0x3E88B5),
        protein: RGB(hex: 0x5D548D),
        carbs: RGB(hex: 0x735800),
        fat: RGB(hex: 0x8E3D40),
        levels: [RGB(hex: 0x585858), RGB(hex: 0x186181), RGB(hex: 0x5D548D),
                 RGB(hex: 0x8E426C), RGB(hex: 0x924317), RGB(hex: 0x6F5303)],
        levelFills: [RGB(hex: 0x808080), RGB(hex: 0x6DB5DA), RGB(hex: 0xAAA1E3),
                 RGB(hex: 0xE38AB8), RGB(hex: 0xEC9064), RGB(hex: 0xCFA438)]
    )
}
