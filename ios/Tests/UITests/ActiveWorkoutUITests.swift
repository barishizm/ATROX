import XCTest

/// Start an empty workout, add an exercise, log three sets, finish. The exercise is new, so its first set has no numbers:
/// the check mark opens the keypad.
/// The first completed set starts the rest timer, which shows the notification explanation once (P037).
final class ActiveWorkoutUITests: XCTestCase {
    @MainActor
    func testStartCompleteThreeSetsAndFinish() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-fake-auth", "-uitest-onboarded", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let workoutTab = app.buttons["tab-workout"]
        XCTAssertTrue(workoutTab.waitForExistence(timeout: 15), app.debugDescription)
        workoutTab.tap()
        // No program yet: "Create" opens the choices; the quick workout needs no program.
        // The Workout tab loads slowly on CI (Debug build), so wait for the button before tapping.
        let create = app.buttons["workout-create"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 45), app.debugDescription)
        create.tap()
        app.buttons["create-quick-workout"].firstMatch.tap()
        XCTAssertTrue(app.otherElements["active-workout-root"].waitForExistence(timeout: 10)
            || app.buttons["workout-add-exercise"].waitForExistence(timeout: 10), app.debugDescription)

        app.buttons["Add exercise"].firstMatch.tap()
        // Library rows only: `app.cells` would also match the workout list behind the sheet.
        let firstRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'library-row-'")).firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 15), app.debugDescription)
        firstRow.tap()
        let addButton = app.buttons["library-add-button"]
        if addButton.waitForExistence(timeout: 3) { addButton.tap() }

        for index in 0..<3 {
            let complete = app.buttons["set-complete-\(index)"]
            XCTAssertTrue(complete.waitForExistence(timeout: 10), app.debugDescription)
            complete.tap()
            app.enterSetNumbersIfAsked()
            if index == 0 {
                // The first rest timer ever explains notifications first (a reused simulator may have seen it).
                let later = app.buttons["rest-primer-later"]
                if later.waitForExistence(timeout: 5) { later.tap() }
                XCTAssertTrue(app.buttons["rest-skip"].waitForExistence(timeout: 5), app.debugDescription)
            }
        }
        XCTAssertTrue(app.buttons["Undo complete"].firstMatch.exists)

        app.buttons["workout-finish"].tap()
        // A workout shorter than two minutes asks "Save?" first (P041); a longer one only asks "Finish?".
        let confirm = app.buttons["finish-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(["Save", "Finish"].contains(confirm.label), confirm.label)
        confirm.tap()
        // The summary screen follows; "Done" returns to the workout tab.
        let done = app.buttons["summary-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10), app.debugDescription)
        done.tap()
        XCTAssertTrue(app.buttons["workout-create"].waitForExistence(timeout: 10), app.debugDescription)
    }

    /// Nothing logged: the sheet offers no "save". Going back keeps the workout, discarding leaves its screen.
    @MainActor
    func testGoBackAndDiscardFromTheFinishSheet() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-fake-auth", "-uitest-onboarded", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["tab-workout"].waitForExistence(timeout: 15), app.debugDescription)
        app.buttons["tab-workout"].tap()
        let create = app.buttons["workout-create"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 45), app.debugDescription)
        create.tap()
        app.buttons["create-quick-workout"].firstMatch.tap()
        let finish = app.buttons["workout-finish"]
        XCTAssertTrue(finish.waitForExistence(timeout: 10), app.debugDescription)

        finish.tap()
        let back = app.buttons["finish-back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.buttons["finish-confirm"].exists)
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(finish.isHittable, "the workout is still there")

        finish.tap()
        XCTAssertTrue(app.buttons["finish-discard"].waitForExistence(timeout: 5), app.debugDescription)
        app.buttons["finish-discard"].tap()
        XCTAssertTrue(finish.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(create.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.buttons["summary-done"].exists)
    }

    /// The summary points ahead: the next day of the program, and the diary for the protein that is still open.
    @MainActor
    func testTheSummaryLeadsToTheNextWorkoutAndTheDiary() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += [
            "-uitest-fake-auth", "-uitest-onboarded", "-uitest-demo-history", "-debug-showcase", "-debug-open", "workout/summary",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        let food = app.buttons["summary-add-food"]
        XCTAssertTrue(app.buttons["summary-done"].waitForExistence(timeout: 60), app.debugDescription)
        for _ in 0..<8 where !(food.exists && food.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(app.descendants(matching: .any)["summary-next-workout"].exists, app.debugDescription)
        food.tap()
        XCTAssertTrue(app.buttons["nutrition-add-breakfast"].waitForExistence(timeout: 10), app.debugDescription)
    }

    /// A template asks for nothing the profile already knows: the training days are chosen, one touch makes the programs.
    @MainActor
    func testATemplateBecomesTheWeek() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-shell.tab", "workout", "-uitest-fake-auth", "-uitest-onboarded", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let create = app.buttons["workout-create"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 45), app.debugDescription)
        create.tap()
        let templates = app.buttons["create-template"].firstMatch
        // First test of its job: on a cold runner the launch curtain was still up and took the first touch.
        if !templates.waitForExistence(timeout: 10), create.exists { create.tap() }
        XCTAssertTrue(templates.waitForExistence(timeout: 15), app.debugDescription)
        templates.tap()
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'template-row-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        row.tap()
        let use = app.buttons["template-use"]
        XCTAssertTrue(use.waitForExistence(timeout: 10), app.debugDescription)
        use.tap()
        let make = app.buttons["setup-create"]
        XCTAssertTrue(make.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(make.isEnabled, "the days are already chosen")
        make.tap()
        XCTAssertTrue(app.buttons["setup-done"].waitForExistence(timeout: 10), app.debugDescription)
        app.buttons["setup-done"].tap()
        // A training day or a rest day, whatever the date of the run: the program is there either way.
        let today = app.buttons.matching(NSPredicate(format: "identifier IN {'today-start', 'today-pick-workout'}")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10), app.debugDescription)
    }
}

extension XCUIApplication {
    /// The check mark of a set without numbers opens the keypad: types a weight (when it asks for one) and repetitions.
    /// The keypad's last ✓ completes the set.
    @MainActor
    func enterSetNumbersIfAsked() {
        let next = buttons["keypad-next"]
        guard next.waitForExistence(timeout: 2) else { return }
        for _ in 0..<2 where next.exists {
            buttons["keypad-8"].tap()
            next.tap()
            _ = next.waitForNonExistence(timeout: 1)
        }
    }
}
