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
