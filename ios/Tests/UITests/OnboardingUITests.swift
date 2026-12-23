import XCTest

/// Buttons are found by their English label: the app's root view sets a blanket `root` identifier that
/// overrides button identifiers (text fields keep theirs).
/// Onboarding parts 1–2 against the in-memory auth/data stack (`-uitest-fake-auth`), in English.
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
        app.launchArguments += ["-uitest-fake-auth", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    @MainActor
    func testQuestionsAdvanceOneAtATimeAndBackReturns() throws {
        let app = launchIntoOnboarding()
        let apple = app.buttons["welcome-apple"]
        XCTAssertTrue(apple.waitForExistence(timeout: 10))
        apple.tap()

        let first = app.textFields["onboarding-first-name"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), app.debugDescription)
        let next = app.buttons["onboarding-continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(next.isEnabled, "A first name is required")
        XCTAssertFalse(app.buttons["Back"].isEnabled, "No back on the first question")

        first.tap()
        first.typeText("Ada")
        XCTAssertTrue(next.isEnabled)
        next.tap()

        XCTAssertTrue(app.datePickers["onboarding-birth-date"].waitForExistence(timeout: 5)
            || app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Back"].isEnabled)
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2), "Keyboard must close after the name step")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.textFields["onboarding-first-name"].waitForExistence(timeout: 5))
    }

    /// Part 2 end to end: ten questions, selection cards, and the interim "saved" screen.
    @MainActor
    func testTrainingProfileQuestionsCompleteTheFlow() throws {
        let app = launchIntoOnboarding()
        app.buttons["welcome-apple"].tap()
        let first = app.textFields["onboarding-first-name"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), app.debugDescription)
        first.tap()
        first.typeText("Ada")
        let next = app.buttons["onboarding-continue"]
        // name, birth date
        for _ in 0..<2 {
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        // sex: Continue stays off until a card is chosen
        let male = app.buttons["onboarding-sex-male"]
        XCTAssertTrue(male.waitForExistence(timeout: 5))
        XCTAssertFalse(next.isEnabled)
        male.tap()
        // sex, units, body
        for _ in 0..<3 {
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }

        // Experience: nothing is pre-selected, Continue stays off until a card is chosen.
        let experience = card(app, "6 months")
        XCTAssertTrue(experience.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(next.isEnabled)
        experience.tap()
        XCTAssertTrue(next.isEnabled)
        next.tap()

        let goal = card(app, "Strength")
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        goal.tap()
        next.tap()

        XCTAssertTrue(card(app, "5 days").waitForExistence(timeout: 5))
        card(app, "5 days").tap()
        next.tap()

        let equipment = card(app, "Full gym")
        XCTAssertTrue(equipment.waitForExistence(timeout: 5))
        equipment.tap()
        next.tap()

        let none = card(app, "No limitations")
        XCTAssertTrue(none.waitForExistence(timeout: 5))
        XCTAssertTrue(next.isEnabled, "'No limitations' is the starting answer")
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

        // Without a set there is no score to reveal and nothing to sell: the app opens on the workout.
        XCTAssertTrue(app.descendants(matching: .any)["workout-root"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
    }

    /// A set was turned on the ruler: the score is revealed, Pro is offered once and closes into the app.
    @MainActor
    func testFirstScoreIsRevealedAndTheOfferCloses() throws {
        let app = launchIntoOnboarding(extra: ["-debug-open", "onboarding/lifts-set"])
        let see = app.buttons["See my score"]
        XCTAssertTrue(see.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(see.isEnabled)
        see.tap()
        let next = app.buttons["Continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 15), app.debugDescription)
        let enabled = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: next)
        wait(for: [enabled], timeout: 10)
        next.tap()
        let close = app.buttons["paywall-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), app.debugDescription)
        close.tap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-root"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
    }

    /// P023: the Health shortcut proposes sample values; nothing changes until the user says yes.
    @MainActor
    func testAppleHealthShortcutProposesValuesAndAppliesThemOnYes() throws {
        let app = launchIntoOnboarding(extra: ["-uitest-fake-health"])
        app.buttons["welcome-apple"].tap()
        let first = app.textFields["onboarding-first-name"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), app.debugDescription)
        first.tap()
        first.typeText("Ada")
        let next = app.buttons["onboarding-continue"]
        for step in 0..<4 {
            // name, birth date, [sex: a card has to be chosen first], units
            if step == 2 {
                let male = app.buttons["onboarding-sex-male"]
                XCTAssertTrue(male.waitForExistence(timeout: 5))
                male.tap()
            }
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        let health = app.buttons["Fill in from Apple Health"]
        XCTAssertTrue(health.waitForExistence(timeout: 10), app.debugDescription)
        health.tap()
        let alert = app.alerts["Use these from Apple Health?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), app.debugDescription)
        alert.buttons["Not now"].tap()
        health.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Use"].tap()
        // The simulator locale decides the unit: 182 cm, or 6′ 0″ when the locale is imperial.
        let metric = app.pickerWheels["182 cm"]
        let imperial = app.pickerWheels["6′ 0″"]
        XCTAssertTrue(metric.waitForExistence(timeout: 5) || imperial.waitForExistence(timeout: 2), app.debugDescription)
    }

    @MainActor
    func testAppleHealthShortcutIsHiddenWhenHealthIsMissing() throws {
        let app = launchIntoOnboarding()
        app.buttons["welcome-apple"].tap()
        let first = app.textFields["onboarding-first-name"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), app.debugDescription)
        first.tap()
        first.typeText("Ada")
        let next = app.buttons["onboarding-continue"]
        for step in 0..<4 {
            // name, birth date, [sex: a card has to be chosen first], units
            if step == 2 {
                let male = app.buttons["onboarding-sex-male"]
                XCTAssertTrue(male.waitForExistence(timeout: 5))
                male.tap()
            }
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.buttons["Fill in from Apple Health"].exists)
    }
}
