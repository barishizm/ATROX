import SwiftUI

/// A value read by its digits: the letters of its units stand smaller and quieter beside them ("1 h 04 min", "9,635 kg").
/// Words without a digit stay as they are.
public struct FigureText: View {
    private let text: String
    private let font: Font
    private let unitFont: Font
    private let unitColor: Color

    public init(
        _ text: String, font: Font = DSFont.numericMedium, unitFont: Font = DSFont.subheadline, unitColor: Color = DSColor.textSecondary
    ) {
        self.text = text
        self.font = font
        self.unitFont = unitFont
        self.unitColor = unitColor
    }

    public var body: some View {
        Text(words).font(font)
    }

    private var words: AttributedString {
        Self.runs(of: text).reduce(into: AttributedString()) { words, run in
            var part = AttributedString(run.text)
            if run.isUnit {
                part.font = unitFont
                part.foregroundColor = unitColor
            }
            words += part
        }
    }

    /// The text cut where letters begin and end; one run where it holds no digit.
    static func runs(of text: String) -> [(text: String, isUnit: Bool)] {
        guard text.contains(where: \.isNumber) else { return [(text, false)] }
        return text.reduce(into: []) { runs, character in
            let isUnit = character.isLetter
            if runs.last?.isUnit == isUnit { runs[runs.count - 1].text.append(character) } else { runs.append((String(character), isUnit)) }
        }
    }
}

#Preview {
    HStack(spacing: Spacing.lg) {
        FigureText("1 h 04 min")
        FigureText("9,635 kg")
        FigureText("Legs")
    }
    .padding()
}
