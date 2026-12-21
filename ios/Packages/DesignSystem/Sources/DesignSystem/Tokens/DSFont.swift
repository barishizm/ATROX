import SwiftUI

/// Typography tokens: SF Pro via system text styles, so every token scales with Dynamic Type.
/// Titles and numbers use the condensed width: a value reads larger in the same space and long Turkish titles fit.
/// Digits are monospaced so values don't jitter while animating. Text stays at the normal width.
public enum DSFont {
    // Numerals
    public static let display = Font.system(.largeTitle, weight: .heavy).width(.condensed).monospacedDigit()
    public static let numericLarge = Font.system(.title, weight: .bold).width(.condensed).monospacedDigit()
    public static let numericMedium = Font.system(.title3, weight: .bold).width(.condensed).monospacedDigit()
    public static let numericSmall = Font.system(.subheadline, weight: .semibold).width(.condensed).monospacedDigit()
    // Text
    public static let title = Font.system(.title2, weight: .heavy).width(.condensed)
    public static let headline = Font.system(.headline, weight: .semibold)
    public static let body = Font.system(.body)
    public static let callout = Font.system(.callout)
    public static let footnote = Font.system(.footnote)
    public static let caption = Font.system(.caption)
    /// Small uppercase label; apply `.textCase(.uppercase)` (done by `dsOverline()`).
    public static let overline = Font.system(.caption2, weight: .semibold)
}

/// A number or name set larger than any text style, still scaled by Dynamic Type.
private struct HeroType: ViewModifier {
    let weight: Font.Weight
    @ScaledMetric private var size: CGFloat

    init(size: CGFloat, weight: Font.Weight) {
        self.weight = weight
        _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight).width(.condensed).monospacedDigit())
    }
}

extension View {
    /// The one oversized element of a screen (today's workout, the score, the rest clock): condensed, scaled with the
    /// text size.
    public func dsHero(size: CGFloat = 52, weight: Font.Weight = .heavy) -> some View {
        modifier(HeroType(size: size, weight: weight))
    }

    /// Small tracked uppercase label in secondary text color.
    public func dsOverline() -> some View {
        font(DSFont.overline)
            .textCase(.uppercase)
            .tracking(0.8)
            .foregroundStyle(DSColor.textSecondary)
    }

    /// Liquid Glass surface. Use ONLY for navigation / floating overlay chrome
    /// (bars, floating buttons, sheets' chrome) — never for content cards.
    public func dsGlass(cornerRadius: CGFloat? = nil) -> some View {
        Group {
            if let cornerRadius {
                self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                self.glassEffect(.regular, in: Capsule())
            }
        }
    }
}
