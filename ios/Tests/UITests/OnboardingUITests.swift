import XCTest

/// Buttons are found by their English label: the app's root view sets a blanket `root` identifier that
/// overrides button identifiers (text fields keep theirs).
/// The first setup against the in-memory auth/data stack (`-uitest-fake-auth`), in English.
final class OnboardingUITests: XCTestCase {
    /// A selection card: its label is "<title>, <description>", so match on the title prefix.
    @MainActor
    private func card(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    @MainActor
    private func launchIntoOnboarding(extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += extra
        app.launchArguments += ["-uitest-fake-auth", "-uitest-still", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    /// Signs in, types the name and answers every question before `stop` with the first answer that will do.
    @MainActor
    private func answer(_ app: XCUIApplication, until stop: String? = nil) {
        let apple = app.buttons["welcome-apple"]
        XCTAssertTrue(apple.waitForExistence(timeout: 20), app.debugDescription)
        apple.tap()
        typeName(app)
        let next = app.buttons["onboarding-continue"]
        // A question with one answer turns the page by itself; the others have the button.
        let pages: [(name: String, marker: String, choice: String?)] = [
            ("birth", "onboarding-birth-date", nil), ("sex", "onboarding-sex-male", "onboarding-sex-male"),
            ("body", "onboarding-height", nil), ("goal", "onboarding-goal-strength", "onboarding-goal-strength"),
            ("experience", "", "6 months"), ("days", "onboarding-day-2", nil), ("equipment", "", "Full gym"),
            ("focus", "", nil), ("limits", "onboarding-limits-none", nil),
        ]
        for page in pages {
            let marker = page.marker.isEmpty
                ? card(app, page.choice ?? "Chest") : app.descendants(matching: .any)[page.marker].firstMatch
            XCTAssertTrue(marker.waitForExistence(timeout: 10), "\(page.name)\n\(app.debugDescription)")
            if page.name == stop { return }
            if page.choice != nil {
                marker.tap()
            } else {
                XCTAssertTrue(next.waitForExistence(timeout: 5), page.name)
                next.tap()
            }
        }
    }

    @MainActor
    private func typeName(_ app: XCUIApplication) {
        let first = app.textFields["onboarding-first-name"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), app.debugDescription)
        let next = app.buttons["onboarding-continue"]
        XCTAssertFalse(next.isEnabled, "A first name is required")
        first.tap()
        first.typeText("Ada")
        XCTAssertTrue(next.isEnabled)
        next.tap()
    }

    @MainActor
    func testQuestionsAdvanceOneAtATimeAndBackReturns() throws {
        let app = launchIntoOnboarding()
        let apple = app.buttons["welcome-apple"]
        XCTAssertTrue(apple.waitForExistence(timeout: 10))
        apple.tap()
        XCTAssertTrue(app.textFields["onboarding-first-name"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.buttons["Back"].isEnabled, "No back on the first question")
        typeName(app)
        XCTAssertTrue(app.datePickers["onboarding-birth-date"].waitForExistence(timeout: 5)
            || app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Back"].isEnabled)
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2), "Keyboard must close after the name step")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.textFields["onboarding-first-name"].waitForExistence(timeout: 5))
    }

    /// Every question, both consents, no set: a week made from the answers waits at the end and opens the app.
    @MainActor
    func testTheAnswersBecomeAProgram() throws {
        let app = launchIntoOnboarding()
        answer(app, until: "days")
        let saturday = app.buttons["onboarding-day-7"]
        XCTAssertFalse(saturday.isSelected)
        saturday.tap()
        XCTAssertTrue(saturday.wait(for: \.isSelected, toEqual: true, timeout: 5), app.debugDescription)
        let next = app.buttons["onboarding-continue"]
        next.tap()
        let equipment = card(app, "Full gym")
        XCTAssertTrue(equipment.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(next.exists, "One touch answers and turns the page")
        equipment.tap()

        // Focus: a touch on the figure selects a muscle, its chip takes it out again.
        let chest = app.buttons["Chest"].firstMatch
        XCTAssertTrue(chest.waitForExistence(timeout: 10), app.debugDescription)
        chest.tap()
        let chip = app.buttons["focus-chip-chest"]
        // On a slow machine the page can still be settling under the first touch, which then lands beside the chest.
        if !chip.waitForExistence(timeout: 5) { chest.tap() }
        XCTAssertTrue(chip.waitForExistence(timeout: 5), app.debugDescription)
        next.tap()

        let none = app.buttons["onboarding-limits-none"]
        XCTAssertTrue(none.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(none.isSelected && next.isEnabled, "'None' is the starting answer")
        next.tap()

        // Consents (P020): terms first, then the opt-in contribution screen — no pre-ticked box.
        let accept = app.buttons["I agree and continue"]
        XCTAssertTrue(accept.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.switches.firstMatch.exists, "No consent checkbox")
        accept.tap()
        let contribute = app.buttons["Contribute anonymously"]
        XCTAssertTrue(contribute.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons["Not now"].exists)
        let details = app.buttons["What is shared?"]
        XCTAssertTrue(details.exists)
        details.tap()
        XCTAssertTrue(app.staticTexts["Never shared"].waitForExistence(timeout: 5), app.debugDescription)
        contribute.tap()

        // One set, never required. "See my score" waits until the ruler has been turned.
        let skip = app.buttons["I don't know yet"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.buttons["See my score"].isEnabled)
        skip.tap()

        // Without a set there is no score to reveal and nothing to sell. The week is there and starts with one touch.
        let use = app.buttons["onboarding-program-start"]
        XCTAssertTrue(use.waitForExistence(timeout: 20), app.debugDescription)
        use.tap()
        XCTAssertTrue(app.descendants(matching: .any)["nutrition-root"].firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        app.buttons["tab-workout"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-root"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(app.buttons["workout-suggested"].exists, "The program is there, nothing is suggested any more")
    }

    /// A set was turned on the ruler: the score is revealed, the program can be left out, Pro is offered once and closes
    /// into the app.
    @MainActor
    func testFirstScoreIsRevealedAndTheOfferCloses() throws {
        let app = launchIntoOnboarding(extra: ["-debug-open", "onboarding/lifts-set"])
        let see = app.buttons["See my score"]
        XCTAssertTrue(see.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(see.isEnabled)
        see.tap()
        let next = app.buttons["onboarding-result-continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 15), app.debugDescription)
        let enabled = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: next)
        wait(for: [enabled], timeout: 10)
        next.tap()
        let skip = app.buttons["onboarding-program-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 20), app.debugDescription)
        skip.tap()
        let close = app.buttons["paywall-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), app.debugDescription)
        close.tap()
        XCTAssertTrue(app.descendants(matching: .any)["nutrition-root"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
    }

    /// P023: the Health shortcut proposes sample values; nothing changes until the user says yes.
    @MainActor
    func testAppleHealthShortcutProposesValuesAndAppliesThemOnYes() throws {
        let app = launchIntoOnboarding(extra: ["-uitest-fake-health"])
        answer(app, until: "body")
        let height = app.staticTexts["onboarding-height-value"]
        XCTAssertTrue(height.waitForExistence(timeout: 5), app.debugDescription)
        let before = height.label
        let health = app.buttons["Fill in from Apple Health"]
        XCTAssertTrue(health.waitForExistence(timeout: 10), app.debugDescription)
        health.tap()
        let alert = app.alerts["Use these from Apple Health?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), app.debugDescription)
        alert.buttons["Not now"].tap()
        XCTAssertEqual(height.label, before)
        health.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Use"].tap()
        let changed = expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: height)
        wait(for: [changed], timeout: 5)
        // One touch switches the unit; the height stays the same person's.
        app.buttons["onboarding-units-metric"].tap()
        let metric = expectation(for: NSPredicate(format: "label == '182 cm'"), evaluatedWith: height)
        wait(for: [metric], timeout: 5)
    }

    @MainActor
    func testAppleHealthShortcutIsHiddenWhenHealthIsMissing() throws {
        let app = launchIntoOnboarding()
        answer(app, until: "body")
        XCTAssertFalse(app.buttons["Fill in from Apple Health"].exists)
    }
}
