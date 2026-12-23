import XCTest

/// The Analysis tab with twelve weeks of demo training, and the pages that ask for something instead of showing zeros.
@MainActor
final class AnalysisUITests: XCTestCase {
    private func launch(open page: String, history: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-fake-auth", "-uitest-onboarded", "-uitest-fake-social", "-debug-open", page]
        if history { app.launchArguments.append("-uitest-demo-history") }
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 60), app.debugDescription)
        for _ in 0..<8 where !element.isHittable { app.swipeUp(velocity: .slow) }
        element.tap()
    }

    /// The exercise page lives in two tabs; its history opens in both.
    func testTheHistoryOfAnExerciseOpensFromAnalysis() {
        let app = launch(open: "analysis/exercise")
        reach(app.buttons["open-exercise-history"], in: app)
        XCTAssertTrue(app.descendants(matching: .any)["exercise-sessions"].waitForExistence(timeout: 10), app.debugDescription)
    }

    func testAnUntrainedMuscleNamesExercises() {
        let app = launch(open: "analysis/neck")
        reach(app.buttons["muscle-suggestion"].firstMatch, in: app)
        XCTAssertTrue(app.descendants(matching: .any)["exercise-your-data"].waitForExistence(timeout: 10)
            || app.buttons["exercise-ask-coach"].exists, app.debugDescription)
    }

    /// No score yet: the set is logged on the spot and the page shows the score without being opened again.
    func testAScoreStartsWithASetLoggedOnItsPage() {
        let app = launch(open: "analysis/score", history: false)
        reach(app.buttons["exercise-add-set"], in: app)
        let weight = app.textFields["add-set-weight"]
        XCTAssertTrue(weight.waitForExistence(timeout: 10), app.debugDescription)
        weight.tap()
        weight.typeText("50")
        let reps = app.textFields["add-set-reps"]
        reps.tap()
        reps.typeText("5")
        app.buttons["add-set-save"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["score-sentence"].waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Finding people starts with the profile form, not with a second invitation to it.
    func testFindingPeopleWithoutAProfileStartsWithTheForm() {
        let app = launch(open: "profile/people", history: false)
        let name = app.textFields["social-username"]
        for _ in 0..<6 where !(name.exists && name.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(name.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(app.buttons["social-join"].exists)
    }

    func testTheTabsStepAsideWhereProIsBought() {
        let app = launch(open: "profile/paywall", history: false)
        XCTAssertTrue(app.descendants(matching: .any)["paywall-benefits"].waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertFalse(app.buttons["tab-workout"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["tab-workout"].waitForExistence(timeout: 10), app.debugDescription)
    }
}
