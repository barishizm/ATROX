import Foundation
import Testing

@testable import ATROX

struct CoachSuggestionTests {
    @Test func poolHasTwentyFiveStarters() {
        #expect(CoachSuggestion.allCases.count == 25)
    }

    @Test func drawShowsThreeDifferentStarters() {
        for _ in 0..<50 {
            let drawn = CoachSuggestion.randomThree()
            #expect(drawn.count == 3)
            #expect(Set(drawn).count == 3)
        }
    }

    @Test(arguments: ["en", "tr"])
    func everyStarterIsTranslated(language: String) {
        let locale = Locale(identifier: language)
        for suggestion in CoachSuggestion.allCases {
            for part in ["title", "subtitle"] {
                let key = "coach.suggestion.\(suggestion.rawValue).\(part)"
                #expect(LocalizedText.string(key, locale: locale, arguments: []) != key, "\(language) \(key)")
            }
            let prompt = LocalizedText.string(suggestion.promptKey, locale: locale, arguments: [])
            #expect(prompt != suggestion.promptKey, "\(language) \(suggestion.promptKey)")
            // Shown as the user's own message, so a few sentences: enough to say what to look at, short enough to read.
            #expect((100...400).contains(prompt.count), "\(language) \(suggestion.promptKey): \(prompt.count) characters")
        }
    }
}
