import CoreText
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Typography tokens (docs/DESIGN.md, "Type"): SF Pro at its normal width, never heavier than bold, every size from a system
/// text style so it follows Dynamic Type. Nothing else in the app names a font; SwiftLint (`free_font`) sees to it.
///
/// Text has five sizes (20, 17, 15, 13, 11), numbers three (28, 20, 15). What is larger is a `DSHero`, one per screen.
public enum DSFont {
    // Text
    /// The name of a section, a card, a sheet.
    public static let title = Font.system(.title3, weight: .semibold)
    /// A row, an exercise, a button.
    public static let headline = Font.system(.headline, weight: .semibold)
    public static let body = Font.system(.body)
    /// What stands beside or under a headline.
    public static let subheadline = Font.system(.subheadline)
    /// Labels, units, dates, notes.
    public static let footnote = Font.system(.footnote)
    /// Ticks of a chart, days of a calendar, badges; never a sentence.
    public static let axis = Font.system(.caption2, weight: .medium)

    // Numbers: digits as wide as each other, so a value does not jitter while it changes.
    public static let numericLarge = Font.system(.title, weight: .bold).monospacedDigit()
    public static let numericMedium = Font.system(.title3, weight: .semibold).monospacedDigit()
    public static let numericSmall = Font.system(.subheadline, weight: .semibold).monospacedDigit()

    /// Text that is code or a digit string to compare (barcodes, JSON).
    public static let code = Font.system(.footnote, design: .monospaced)

    /// The coach's greeting, the only words in another hand (a decision of the owner; DECISIONS A7).
    public static let handwriting = Font.custom("Noteworthy-Bold", size: 26, relativeTo: .title)

    /// "REST DAY" on the Workout page, the only wide and heavy words (a decision of the owner; KARARLAR 16o).
    public static let restDay = Font.system(.title, weight: .heavy).width(.expanded)

    /// SF Symbols that stand alone; a symbol in a `Label` takes the font of its text.
    public enum IconSize { case dot, tiny, small, regular, large, huge }

    public static func icon(_ size: IconSize, weight: Font.Weight = .semibold) -> Font {
        switch size {
        case .dot: .system(size: 6)
        case .tiny: .system(.caption2, weight: weight)
        case .small: .system(.footnote, weight: weight)
        case .regular: .system(.body, weight: weight)
        case .large: .system(.title3, weight: weight)
        case .huge: .system(.largeTitle, weight: weight)
        }
    }

    #if canImport(UIKit)
    /// The empty strip between the edge of a semibold line and the ink of its first letter ("M" has more of it than "T").
    /// Taken off the leading padding, the letter itself starts on the line of what stands under it.
    @MainActor public static func inkInset(_ text: String, style: UIFont.TextStyle, typeSize: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
        let size = UIFont.preferredFont(forTextStyle: style, compatibleWith: traits).pointSize
        let line = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: size, weight: .semibold)])
        let ink = CTLineGetBoundsWithOptions(CTLineCreateWithAttributedString(line), .useGlyphPathBounds)
        return ink.isNull || ink.isInfinite ? 0 : ink.minX
    }

    /// The ticks of a DGCharts plot, which takes a UIKit font. Larger ones run into each other; the figures above the chart
    /// grow with the text size.
    @MainActor public static var chartTick: UIFont {
        let size = min(UITraitCollection.current.preferredContentSizeCategory, .extraExtraLarge)
        return .preferredFont(forTextStyle: .caption1, compatibleWith: UITraitCollection(preferredContentSizeCategory: size))
    }
    #endif

    /// Type drawn into a shape of a known size (a badge, a ring, the 1080-point share card): it grows with the shape, not with
    /// the reader's text size. The size is worked out from the shape; SwiftLint (`fitted_font_literal`) refuses a plain number.
    public static func fitted(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).monospacedDigit()
    }
}

/// The one element of a screen that is larger than any text style.
public enum DSHero {
    /// What the page is about in words: the day, the program, the question.
    case title
    /// A value among others: a goal, a target.
    case number
    /// The value the page is there for: the score, the total, the calories.
    case stage
    /// Read from an arm's length or more: the rest clock, the countdown, a page of the recap.
    case clock

    var size: CGFloat {
        switch self {
        case .title: 28
        case .number: 40
        case .stage: 56
        case .clock: 88
        }
    }

    /// How far it follows the text size. Past this a word no longer fits on a line and is broken apart.
    var largest: CGFloat { size * (self == .title ? 1.6 : 1.25) }
}

private struct HeroType: ViewModifier {
    let hero: DSHero
    @ScaledMetric private var size: CGFloat

    init(hero: DSHero) {
        self.hero = hero
        _size = ScaledMetric(wrappedValue: hero.size, relativeTo: hero == .title ? .title : .largeTitle)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: min(size, hero.largest), weight: .bold).monospacedDigit())
    }
}

extension View {
    /// The one oversized element of a screen; see `DSHero`.
    public func dsHero(_ hero: DSHero) -> some View {
        modifier(HeroType(hero: hero))
    }

    /// The same number large on its own and small in a header.
    @ViewBuilder
    public func dsHero(_ hero: DSHero?) -> some View {
        if let hero { modifier(HeroType(hero: hero)) } else { font(DSFont.numericMedium) }
    }
}
