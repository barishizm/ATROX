import Foundation
import Testing

@testable import ATROX

struct ReviewPromptTests {
    private let defaults = UserDefaults(suiteName: "review-\(UUID().uuidString)")!

    @Test func asksAfterAGoodWorkoutOfSomeoneWhoStayed() {
        let prompt = ReviewPrompt(defaults: defaults)
        #expect(prompt.shouldAsk(finishedWorkouts: 8, brokeRecord: true, rating: nil))
        #expect(prompt.shouldAsk(finishedWorkouts: 20, brokeRecord: false, rating: 5))
        #expect(!prompt.shouldAsk(finishedWorkouts: 7, brokeRecord: true, rating: 5), "too early")
        #expect(!prompt.shouldAsk(finishedWorkouts: 20, brokeRecord: false, rating: nil), "nothing special")
        #expect(!prompt.shouldAsk(finishedWorkouts: 20, brokeRecord: true, rating: 1), "a record on a bad day")
    }

    @Test func waitsFourMonthsBetweenQuestions() {
        ReviewPrompt(defaults: defaults).noteAsked()
        let soon = ReviewPrompt(defaults: defaults, now: Date(timeIntervalSinceNow: 60 * 86_400))
        let later = ReviewPrompt(defaults: defaults, now: Date(timeIntervalSinceNow: 121 * 86_400))
        #expect(!soon.shouldAsk(finishedWorkouts: 50, brokeRecord: true, rating: 5))
        #expect(later.shouldAsk(finishedWorkouts: 50, brokeRecord: true, rating: 5))
    }
}
