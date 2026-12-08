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
/// into dynamic SwiftUI colors and tests assert WCAG AA on them.
public struct Palette: Sendable {
    // Backgrounds (low → high elevation)
    public let background: RGB
    public let surface: RGB
    public let surfaceRaised: RGB
    public let surfaceOverlay: RGB
    public let separator: RGB
    // Text
    public let textPrimary: RGB
    public let textSecondary: RGB
    public let textTertiary: RGB
    // Brand blue. `accent` is the foreground-safe tone (text, icons, strokes: AA on every surface);
    // `accentFill` is the exact brand blue for fills (buttons, bars, selected chips) with `onAccent` on top.
    public let accent: RGB
    public let accentFill: RGB
    public let onAccent: RGB
    // Brand orange, same split: `highlight` for foreground, `highlightFill` for fills with `onHighlight` on top.
    public let highlight: RGB
    public let highlightFill: RGB
    public let onHighlight: RGB
    // Status
    public let success: RGB
    public let warning: RGB
    public let error: RGB
    // Score scale, indexed by `ScoreLevel.rawValue`
    public let levels: [RGB]

    public func level(_ level: ScoreLevel) -> RGB { levels[level.rawValue] }

    /// Brand palette (2026-12-08): black base with neutral graphite surfaces, #3A6BE0 blue, #F0904A apricot, #16181D ink.
    /// Every hue sits at the same muted-but-vivid chroma so they can share a screen without shouting.
    public static let dark = Palette(
        background: RGB(hex: 0x000000),
        surface: RGB(hex: 0x1E2026),
        surfaceRaised: RGB(hex: 0x282A31),
        surfaceOverlay: RGB(hex: 0x32353D),
        separator: RGB(hex: 0x3E414A),
        textPrimary: RGB(hex: 0xF3F4F6),
        textSecondary: RGB(hex: 0xB0B4BD),
        textTertiary: RGB(hex: 0x9599A3),
        accent: RGB(hex: 0x8CADFA), // #3A6BE0 lightened until it holds AA on every dark surface
        accentFill: RGB(hex: 0x3A6BE0),
        onAccent: RGB(hex: 0xFFFFFF),
        highlight: RGB(hex: 0xF0904A),
        highlightFill: RGB(hex: 0xF0904A),
        onHighlight: RGB(hex: 0x16181D),
        success: RGB(hex: 0x5CC98E),
        warning: RGB(hex: 0xE9B949),
        error: RGB(hex: 0xF07A70),
        levels: [
            RGB(hex: 0x9AA3B2), // beginner  – steel
            RGB(hex: 0x5BB8F0), // developing – sky
            RGB(hex: 0x4FCDB4), // intermediate – teal
            RGB(hex: 0xE9B949), // advanced – amber
            RGB(hex: 0xF0904A), // expert – apricot
            RGB(hex: 0xB79AF5)  // elite – violet
        ]
    )

    /// Same hues, darkened so they hold AA on white/light-gray surfaces.
    public static let light = Palette(
        background: RGB(hex: 0xF4F5F7),
        surface: RGB(hex: 0xFFFFFF),
        surfaceRaised: RGB(hex: 0xEEF0F3),
        surfaceOverlay: RGB(hex: 0xE3E6EA),
        separator: RGB(hex: 0xD6DAE0),
        textPrimary: RGB(hex: 0x16181D),
        textSecondary: RGB(hex: 0x4A4F59),
        textTertiary: RGB(hex: 0x575C66),
        accent: RGB(hex: 0x2850B4), // #3A6BE0 darkened so tinted chips hold AA
        accentFill: RGB(hex: 0x3A6BE0),
        onAccent: RGB(hex: 0xFFFFFF),
        highlight: RGB(hex: 0x95480A), // #F0904A darkened for AA text on light surfaces
        highlightFill: RGB(hex: 0xF0904A),
        onHighlight: RGB(hex: 0x16181D),
        success: RGB(hex: 0x186639),
        warning: RGB(hex: 0x7A5200),
        error: RGB(hex: 0x9E2F26),
        levels: [
            RGB(hex: 0x575C66),
            RGB(hex: 0x0B6396),
            RGB(hex: 0x0A6B5A),
            RGB(hex: 0x7A5200),
            RGB(hex: 0x95480A),
            RGB(hex: 0x6E43BF)
        ]
    )
}
