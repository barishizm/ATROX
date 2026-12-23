import XCTest

/// A goal is set in two taps and stands on the Today page.
@MainActor
final class GoalUITests: XCTestCase {
    func testAGoalIsSetFromTodayAndRemoved() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-uitest-fake-auth", "-uitest-onboarded", "-uitest-demo-history", "-uitest-fake-coach", "-uitest-fake-social", "-uitest-fake-health",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        let tab = app.buttons["tab-workout"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        let invite = app.buttons["goal-invite"]
        for _ in 0..<8 where !(invite.exists && invite.isHittable) { app.swipeUp() }
        XCTAssertTrue(invite.waitForExistence(timeout: 15))
        invite.tap()
        let save = app.buttons["goal-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'goal-' AND label CONTAINS 'Goal:'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        let remove = app.buttons["goal-remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        XCTAssertTrue(invite.waitForExistence(timeout: 10))
    }
}
