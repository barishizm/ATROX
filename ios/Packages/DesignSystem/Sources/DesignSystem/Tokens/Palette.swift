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
    // Earned (streak, record), same split: `highlight` for foreground, `highlightFill` for fills with `onHighlight` on top.
    public let highlight: RGB
    public let highlightFill: RGB
    public let onHighlight: RGB
    // Status
    public let success: RGB
    public let warning: RGB
    public let error: RGB
    // Calories tab: food, water (and the bottom of the tank), macros
    public let food: RGB
    public let water: RGB
    public let waterDeep: RGB
    public let protein: RGB
    public let carbs: RGB
    public let fat: RGB
    // Score scale, indexed by `ScoreLevel.rawValue`
    public let levels: [RGB]

    public func level(_ level: ScoreLevel) -> RGB { levels[level.rawValue] }

    // Pine and brass: the action colour is a deep pine green, what you earned is brass, and the greys lean to the same
    // green. Worked out in OKLCH by docs/yayin/ui/palet.py, which also moves each tone until it holds 4.5:1.
    public static let dark = Palette(
        background: RGB(hex: 0x070E0B),
        surface: RGB(hex: 0x111B17),
        surfaceRaised: RGB(hex: 0x1C2924),
        surfaceOverlay: RGB(hex: 0x23312C),
        separator: RGB(hex: 0x26342F),
        surfaceTop: RGB(hex: 0x17231E),
        edgeTop: RGB(hex: 0x33423D),
        edgeBottom: RGB(hex: 0x111C18),
        textPrimary: RGB(hex: 0xF0F5F3),
        textSecondary: RGB(hex: 0xAFB8B4),
        textTertiary: RGB(hex: 0x949E9A),
        accent: RGB(hex: 0x8FC9B2),
        accentFill: RGB(hex: 0x157459),
        onAccent: RGB(hex: 0xFFFFFF),
        highlight: RGB(hex: 0xE6C36B),
        highlightFill: RGB(hex: 0xE6C36B),
        onHighlight: RGB(hex: 0x0B1B15),
        success: RGB(hex: 0x8DCB78),
        warning: RGB(hex: 0xFCB26F),
        error: RGB(hex: 0xF68482),
        food: RGB(hex: 0xA7D17C),
        water: RGB(hex: 0x6EC3EB),
        waterDeep: RGB(hex: 0x1B6A95),
        protein: RGB(hex: 0x6FC9A8),
        carbs: RGB(hex: 0xE6C36B),
        fat: RGB(hex: 0xE1966F),
        levels: [RGB(hex: 0x9EA7A3), RGB(hex: 0xAAA2DD), RGB(hex: 0x75BAE7), RGB(hex: 0x72CCAB), RGB(hex: 0xB6D674), RGB(hex: 0xF4C767)]
    )
    public static let light = Palette(
        background: RGB(hex: 0xEFF5F3),
        surface: RGB(hex: 0xFFFFFF),
        surfaceRaised: RGB(hex: 0xE7EFEC),
        surfaceOverlay: RGB(hex: 0xDCE5E2),
        separator: RGB(hex: 0xCED9D4),
        surfaceTop: RGB(hex: 0xFFFFFF),
        edgeTop: RGB(hex: 0xCED9D4),
        edgeBottom: RGB(hex: 0xCED9D4),
        textPrimary: RGB(hex: 0x0B1B15),
        textSecondary: RGB(hex: 0x41514B),
        textTertiary: RGB(hex: 0x50615A),
        accent: RGB(hex: 0x2D6652),
        accentFill: RGB(hex: 0x157459),
        onAccent: RGB(hex: 0xFFFFFF),
        highlight: RGB(hex: 0x735800),
        highlightFill: RGB(hex: 0xE6C36B),
        onHighlight: RGB(hex: 0x0B1B15),
        success: RGB(hex: 0x2F6915),
        warning: RGB(hex: 0x884D01),
        error: RGB(hex: 0x9A3135),
        food: RGB(hex: 0x42660A),
        water: RGB(hex: 0x026283),
        waterDeep: RGB(hex: 0x3E88B5),
        protein: RGB(hex: 0x04684E),
        carbs: RGB(hex: 0x735800),
        fat: RGB(hex: 0x89461F),
        levels: [RGB(hex: 0x525A57), RGB(hex: 0x5D558A), RGB(hex: 0x16618A), RGB(hex: 0x04684E), RGB(hex: 0x4C6303), RGB(hex: 0x705303)]
    )
}
