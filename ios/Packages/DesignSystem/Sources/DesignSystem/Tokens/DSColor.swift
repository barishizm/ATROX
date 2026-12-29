import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension Color {
    /// Dynamic color resolving to `light` or `dark` with the current appearance. With "Increase Contrast" on it takes the
    /// second pair, where one is given.
    init(light: RGB, dark: RGB, highContrast: (light: RGB, dark: RGB)? = nil, alpha: (light: Double, dark: Double) = (1, 1)) {
        #if canImport(UIKit)
        self = Color(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let strong = traits.accessibilityContrast == .high ? highContrast : nil
            let v = isDark ? strong?.dark ?? dark : strong?.light ?? light
            return UIColor(red: v.r, green: v.g, blue: v.b, alpha: isDark ? alpha.dark : alpha.light)
        })
        #else
        self = Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let v = isDark ? dark : light
            return NSColor(srgbRed: v.r, green: v.g, blue: v.b, alpha: isDark ? alpha.dark : alpha.light)
        })
        #endif
    }
}

/// Semantic color tokens (adapt to light/dark automatically). Never use raw hex in features.
public enum DSColor {
    static func pair(_ keyPath: KeyPath<Palette, RGB>) -> Color {
        Color(light: Palette.light[keyPath: keyPath], dark: Palette.dark[keyPath: keyPath])
    }

    /// For words and thin lines: with "Increase Contrast" on they move `share` of the way to the main text colour.
    private static func pair(_ keyPath: KeyPath<Palette, RGB>, contrast share: Double) -> Color {
        let light = Palette.light[keyPath: keyPath], dark = Palette.dark[keyPath: keyPath]
        return Color(light: light, dark: dark, highContrast: (
            Palette.light.textPrimary.blended(over: light, alpha: share), Palette.dark.textPrimary.blended(over: dark, alpha: share)
        ))
    }

    // Backgrounds
    public static let background = pair(\.background)
    public static let surface = pair(\.surface)
    public static let surfaceRaised = pair(\.surfaceRaised)
    public static let surfaceOverlay = pair(\.surfaceOverlay)
    /// The ground of a sheet: a step above the page in the dark, the page's own grey in the light, so white cards still show on it.
    public static let sheet = Color(light: Palette.light.background, dark: Palette.dark.surface)
    /// A field to type in, straight on the background: raised in the dark appearance, white in the light one, where
    /// `surfaceRaised` can hardly be told from the ground.
    public static let field = Color(light: Palette.light.surface, dark: Palette.dark.surfaceRaised)
    public static let separator = pair(\.separator, contrast: 0.3)
    // Text
    public static let textPrimary = pair(\.textPrimary)
    public static let textSecondary = pair(\.textSecondary, contrast: 0.6)
    public static let textTertiary = pair(\.textTertiary, contrast: 0.6)
    // Action: `accent` for text/icons/strokes, `accentFill` for fills with `onAccent` on top.
    public static let accent = pair(\.accent, contrast: 0.35)
    public static let accentFill = pair(\.accentFill)
    public static let onAccent = pair(\.onAccent)
    // Earned: `highlight` for text/icons, `highlightFill` for fills with `onHighlight` on top.
    public static let highlight = pair(\.highlight)
    public static let highlightFill = pair(\.highlightFill)
    public static let onHighlight = pair(\.onHighlight)
    // The day streak: `flame` for text, the rest for the picture of the flame (tip, body, core).
    public static let flame = pair(\.flame)
    public static let flameTip = pair(\.flameTip)
    public static let flameFill = pair(\.flameFill)
    public static let flameCore = pair(\.flameCore)
    // The streak while a freeze holds it: `ice` for text, the rest for the flame in ice.
    public static let ice = pair(\.ice)
    public static let iceTip = pair(\.iceTip)
    public static let iceFill = pair(\.iceFill)
    public static let iceDeep = pair(\.iceDeep)
    // XP and the rank: `xp` for text, `xpFill` for the bolt, rings and bars.
    public static let xp = pair(\.xp)
    public static let xpFill = pair(\.xpFill)
    /// Words on the glass of a button. The glass itself carries no colour.
    public static let onGlass = pair(\.textPrimary)
    /// Behind the white symbol of a swipe action that deletes nothing.
    public static let swipeAction = Color(light: Palette.light.textTertiary, dark: Palette.dark.surfaceOverlay)
    /// Behind the white bin of a swipe action that deletes. The deep red on either ground: on the pale one of the dark ground
    /// the white bin would not be seen.
    public static let swipeDelete = Color(light: Palette.light.error, dark: Palette.light.error)
    /// A switch that is on. Its knob is white, so on the dark ground the track is a light grey instead of the white of the action.
    static let switchOn = Color(light: Palette.light.accentFill, dark: Palette.dark.textSecondary)
    /// The night ground in either appearance: share cards and other pictures that are always dark.
    public static let nightGround = Color(light: Palette.dark.background, dark: Palette.dark.background)
    public static let nightSurface = Color(light: Palette.dark.surfaceRaised, dark: Palette.dark.surfaceRaised)
    /// Multiplied over the technique pictures: a cool light, like the app's own photographs.
    public static let photoGrade = Color(light: RGB(hex: 0xDDE2EC), dark: RGB(hex: 0xDDE2EC))
    // Status
    public static let success = pair(\.success)
    public static let warning = pair(\.warning)
    public static let error = pair(\.error)
    /// Fills of a gauge nearing its limit and at it, never text.
    public static let nearLimit = pair(\.nearLimit)
    public static let atLimit = pair(\.atLimit)
    /// The track of the RIR scale: a very dark blue where nothing was left, grey where the set was easy. Never text.
    public static let effortHard = Color(light: RGB(hex: 0x061850), dark: RGB(hex: 0x061850))
    public static let effortEasy = Color(light: RGB(hex: 0x9A9A9F), dark: RGB(hex: 0x5A5A5F))

    /// Color for a score level (Beginner → Elite).
    public static func level(_ level: ScoreLevel) -> Color {
        Color(light: Palette.light.level(level), dark: Palette.dark.level(level))
    }

    /// The same level as a dot, a bar or a ring.
    public static func levelFill(_ level: ScoreLevel) -> Color {
        Color(light: Palette.light.levelFill(level), dark: Palette.dark.levelFill(level))
    }
}

/// App-level appearance preference. Dark is the product default (docs/00-KARARLAR.md #16).
public enum AppearancePreference: String, CaseIterable, Sendable {
    case dark, light, system

    public var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

extension View {
    /// Apply once at the app root: sets the appearance (dark by default) and background.
    public func dsRootTheme(_ preference: AppearancePreference = .dark) -> some View {
        self
            .preferredColorScheme(preference.colorScheme)
            .tint(DSColor.accent)
            .toggleStyle(FilledSwitch())
            .background(DSColor.background.ignoresSafeArea())
    }
}

/// The system switch without a hue; see `DSColor.switchOn`.
private struct FilledSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration).toggleStyle(.switch).tint(DSColor.switchOn)
    }
}
