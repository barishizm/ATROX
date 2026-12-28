import XCTest

/// Profile tab against the seeded in-memory stack (`-uitest-fake-auth -uitest-onboarded`), in English.
/// Buttons are found by label: the app's root view sets a blanket `root` identifier that overrides them.
final class ProfileUITests: XCTestCase {
    @MainActor
    private func launch(extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += extra
        app.launchArguments += ["-uitest-fake-auth", "-uitest-onboarded", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let profileTab = app.buttons["tab-profile"]
        XCTAssertTrue(profileTab.waitForExistence(timeout: 15), app.debugDescription)
        profileTab.tap()
        return app
    }

    @MainActor
    private func open(_ app: XCUIApplication, _ label: String) {
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        row.tap()
    }

    /// Edit profile, Body measurements and About live in Settings.
    @MainActor
    private func openFromSettings(_ app: XCUIApplication, _ label: String) {
        open(app, "Settings")
        open(app, label)
    }

    @MainActor
    func testProfileSummaryShowsSeededData() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Ada Lovelace"].waitForExistence(timeout: 10), app.debugDescription)
        // The latest weight is the trailing value of the Body measurements row.
        let weightRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Body measurements", "61")).firstMatch
        for _ in 0..<4 where !weightRow.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(weightRow.exists, "Latest weight \(app.debugDescription)")
        // The account email lives at the top of Settings.
        open(app, "Settings")
        let email = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "ada@example.com")).firstMatch
        XCTAssertTrue(email.waitForExistence(timeout: 10), app.debugDescription)
    }

    @MainActor
    func testEditingTheProfileSavesAndShowsOnTheSummary() throws {
        let app = launch()
        openFromSettings(app, "Edit profile")
        let first = app.textFields["profile-edit-first-name"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), app.debugDescription)
        let save = app.buttons["Save"]
        XCTAssertFalse(save.isEnabled, "No changes yet")
        first.tap()
        first.press(forDuration: 1.0)
        app.menuItems["Select All"].firstMatch.tap()
        first.typeText("Augusta")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        // Saving returns to Settings; go back to the summary.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Augusta Lovelace"].waitForExistence(timeout: 10), app.debugDescription)
    }

    /// The days and the muscles asked for at the start can be changed later, on the same week and the same body.
    @MainActor
    func testTrainingDaysAndFocusMusclesAreSaved() throws {
        let app = launch()
        openFromSettings(app, "Edit profile")
        let day = app.buttons["profile-edit-day-7"].firstMatch
        for _ in 0..<4 where !day.waitForExistence(timeout: 2) || !day.isHittable { app.swipeUp() }
        let wasOn = day.isSelected
        day.tap()
        XCTAssertNotEqual(day.isSelected, wasOn, app.debugDescription)
        app.buttons["profile-edit-focus"].firstMatch.tap()
        let chest = app.buttons["Chest"].firstMatch
        XCTAssertTrue(chest.waitForExistence(timeout: 10), app.debugDescription)
        chest.tap()
        XCTAssertTrue(app.buttons["focus-chip-chest"].waitForExistence(timeout: 5), app.debugDescription)
        app.navigationBars.buttons.firstMatch.tap()
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5) && save.isEnabled)
        save.tap()

        open(app, "Edit profile")
        XCTAssertTrue(app.textFields["profile-edit-first-name"].waitForExistence(timeout: 10), app.debugDescription)
        for _ in 0..<4 where !day.waitForExistence(timeout: 2) || !day.isHittable { app.swipeUp() }
        XCTAssertNotEqual(day.isSelected, wasOn, "the day was kept")
        XCTAssertTrue(app.buttons["profile-edit-focus"].firstMatch.label.contains("Chest"), app.debugDescription)
    }

    /// Off until it is touched; the system is asked then, and the hour can be picked.
    @MainActor
    func testTheTrainingReminderIsOffUntilItIsWanted() throws {
        let app = launch()
        open(app, "Settings")
        let workout = app.buttons["settings-workout"].firstMatch
        for _ in 0..<4 where !workout.waitForExistence(timeout: 2) || !workout.isHittable { app.swipeUp() }
        workout.tap()
        let reminder = app.switches["training-reminder"].firstMatch
        for _ in 0..<4 where !reminder.waitForExistence(timeout: 2) || !reminder.isHittable { app.swipeUp() }
        XCTAssertEqual(reminder.value as? String, "0")
        let knob = reminder.switches.firstMatch
        (knob.exists ? knob : reminder).tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        // Asked once per simulator: a second run of this test finds the answer of the first.
        if allow.waitForExistence(timeout: 15) { allow.tap() }
        XCTAssertTrue(app.descendants(matching: .any)["training-reminder-time"].firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        // The switch moves before the system has answered; a refusal would take it back a moment later.
        XCTAssertFalse(app.buttons["training-reminder-denied"].waitForExistence(timeout: 3))
        XCTAssertEqual(reminder.value as? String, "1", "it stays on once the system agreed")
    }

    @MainActor
    func testWeightChartAndAddingAMeasurement() throws {
        let app = launch()
        openFromSettings(app, "Body measurements")
        XCTAssertTrue(app.otherElements["weight-chart"].waitForExistence(timeout: 10), app.debugDescription)
        app.buttons["Add measurement"].tap()
        let field = app.textFields["measurement-weight"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.press(forDuration: 1.0)
        app.menuItems["Select All"].firstMatch.tap()
        field.typeText("60")
        // Save waits below until the keyboard is gone.
        app.buttons["keyboard-hide"].tap()
        let save = app.buttons["measurement-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), app.debugDescription)
        save.tap()
        XCTAssertTrue(app.staticTexts["60 kg"].waitForExistence(timeout: 10), app.debugDescription)
    }

    /// The record book from the Profile: the latest record on top, a row leads to the exercise's history.
    @MainActor
    func testTheRecordBookOpensAnExercise() {
        let app = launch(extra: ["-uitest-demo-history"])
        let entry = app.buttons["profile-records"]
        for _ in 0..<8 where !(entry.waitForExistence(timeout: 2) && entry.isHittable) { app.swipeUp() }
        entry.tap()
        XCTAssertTrue(app.descendants(matching: .any)["records-latest"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        app.buttons["records-kind-e1rm"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'record-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        if !row.isHittable { app.swipeUp(velocity: .slow) }
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["exercise-history-root"].firstMatch.waitForExistence(timeout: 10), app.debugDescription)
    }

    /// Two photos of a pose stand on top of each other; another pose keeps the same two days.
    @MainActor
    func testProgressPhotosAreCompared() {
        let app = XCUIApplication()
        app.launchArguments += [
            "-uitest-fake-auth", "-uitest-onboarded", "-uitest-demo-history", "-debug-open", "sheet/compare", "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        app.launch()
        let change = app.staticTexts["compare-change"]
        XCTAssertTrue(change.waitForExistence(timeout: 60), app.debugDescription)
        XCTAssertEqual(change.label, "-4 kg")
        app.buttons["compare-pose-side"].tap()
        XCTAssertTrue(app.buttons["compare-pose-side"].isSelected)
        XCTAssertEqual(change.label, "-4 kg")
        app.buttons["compare-close"].tap()
        XCTAssertTrue(change.waitForNonExistence(timeout: 10))
    }

    @MainActor
    func testDeletingTheAccountNeedsTheWordAndSignsOut() throws {
        let app = launch()
        open(app, "Settings")
        let delete = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Delete my account")).firstMatch
        // The Settings form grew (weekly summary section), so one swipe may not reach the bottom.
        for _ in 0..<4 where !delete.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(delete.waitForExistence(timeout: 5), app.debugDescription)
        delete.tap()

        let next = app.buttons["Continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), app.debugDescription)
        next.tap()
        let field = app.textFields["delete-confirm-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let final = app.buttons["Delete forever"]
        XCTAssertFalse(final.isEnabled, "Needs the confirmation word")
        field.tap()
        field.typeText("delete")
        XCTAssertTrue(final.isEnabled)
        final.tap()
        XCTAssertTrue(app.buttons["welcome-apple"].waitForExistence(timeout: 10), "Back at the welcome screen")
    }

    @MainActor
    func testAboutShowsVersionAndLicenses() throws {
        let app = launch()
        openFromSettings(app, "About")
        XCTAssertTrue(app.staticTexts["Version"].waitForExistence(timeout: 10), app.debugDescription)
        open(app, "Open-source licenses")
        XCTAssertTrue(app.staticTexts["supabase-swift"].waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    func testConnectingHealthImportsItsWeighInsAutomatically() throws {
        let app = launch(extra: ["-uitest-fake-health"])
        openFromSettings(app, "Body measurements")
        let connect = app.buttons["Connect Apple Health"]
        XCTAssertTrue(connect.waitForExistence(timeout: 10), app.debugDescription)
        connect.tap()
        // The fake Health holds a reading of 84.5 kg from today; it replaces the seeded weigh-in of the day.
        let imported = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "84.5")).firstMatch
        XCTAssertTrue(imported.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Connected to Apple Health"].exists)
        XCTAssertFalse(connect.exists)
    }

    @MainActor
    func testHealthButtonIsHiddenWithoutHealth() throws {
        let app = launch()
        openFromSettings(app, "Body measurements")
        XCTAssertTrue(app.otherElements["weight-chart"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.buttons["Connect Apple Health"].exists)
    }
}
