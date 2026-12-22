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
        app.buttons["measurement-done"].tap()
        let save = app.buttons["measurement-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), app.debugDescription)
        save.tap()
        XCTAssertTrue(app.staticTexts["60 kg"].waitForExistence(timeout: 10), app.debugDescription)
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
