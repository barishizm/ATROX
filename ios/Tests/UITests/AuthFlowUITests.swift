import XCTest

/// Runs the signed-out flow against the in-memory auth service (`-uitest-fake-auth`), in English.
/// The app is launched from each (main-actor) test: `XCUIApplication` is main-actor isolated, while
/// `setUp` overrides are nonisolated on older SDKs.
final class AuthFlowUITests: XCTestCase {
    @MainActor
    private func launchApp() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-fake-auth", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    @MainActor
    func testWelcomeShowsAppleFirstThenGoogleThenEmail() throws {
        let app = launchApp()
        let apple = app.buttons["welcome-apple"]
        XCTAssertTrue(apple.waitForExistence(timeout: 10))
        let google = app.buttons["welcome-google"]
        let email = app.buttons["welcome-email"]
        XCTAssertTrue(google.exists && email.exists)
        XCTAssertLessThan(apple.frame.minY, google.frame.minY)
        XCTAssertLessThan(google.frame.minY, email.frame.minY)
    }

    @MainActor
    private func launchWelcome() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-fake-auth", "-uitest-auth-intro", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    /// The first screen answers the question it asks: another weight on the ruler is another place in the crowd.
    @MainActor
    func testTheRulerOfTheWelcomeScreenMovesTheScore() throws {
        let app = launchWelcome()
        let text = app.staticTexts["welcome-example"]
        XCTAssertTrue(text.waitForExistence(timeout: 45), app.debugDescription)
        let before = text.label
        let ruler = app.descendants(matching: .any)["welcome-ruler"].firstMatch
        XCTAssertTrue(ruler.exists, app.debugDescription)
        ruler.swipeLeft()
        let changed = expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: text)
        wait(for: [changed], timeout: 5)
    }

    /// The way a new person really goes: one touch and the first question is there, no account asked.
    @MainActor
    func testANewPersonStartsWithoutAnAccount() throws {
        let app = launchWelcome()
        let start = app.buttons["welcome-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertTrue(start.isHittable, "On the first screen, without scrolling")
        start.tap()
        XCTAssertTrue(app.textFields["onboarding-first-name"].waitForExistence(timeout: 10), app.debugDescription)
    }

    /// Someone who has an account is one touch away from it, and can still make a new one from there.
    @MainActor
    func testHavingAnAccountLeadsToSignInAndOnToRegister() throws {
        let app = launchWelcome()
        let signIn = app.buttons["welcome-signin"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertTrue(signIn.isHittable)
        signIn.tap()
        XCTAssertTrue(app.descendants(matching: .any)["auth-methods-signin"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["welcome-apple"].exists && app.buttons["welcome-google"].exists)
        app.buttons["welcome-signup"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["auth-methods-signup"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
    }

    /// A guest at the end of the setup: the account is offered, not demanded, and declining opens the app.
    @MainActor
    func testTheAccountOfferCanBeDeclined() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-fake-auth", "-uitest-auth-intro", "-debug-open", "onboarding/account"]
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let skip = app.buttons["onboarding-account-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertTrue(app.buttons["welcome-apple"].exists && app.buttons["welcome-google"].exists)
        app.buttons["welcome-email"].tap()
        XCTAssertTrue(app.textFields["auth-email-field"].waitForExistence(timeout: 10), app.debugDescription)
        app.navigationBars.buttons.firstMatch.tap()
        let cancel = app.buttons["account-sheet-cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), app.debugDescription)
        cancel.tap()
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        XCTAssertTrue(app.descendants(matching: .any)["nutrition-root"].firstMatch.waitForExistence(timeout: 30), app.debugDescription)
    }

    @MainActor
    func testEmailSignUpLeadsToVerificationScreen() throws {
        let app = launchApp()
        let email = app.buttons["welcome-email"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        email.tap()

        let submit = app.buttons["auth-submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertFalse(submit.isEnabled, "Submit stays disabled until the form is valid")

        type("tester@example.com", into: app.textFields["auth-email-field"], in: app)
        type("Abcdef12", into: app.secureTextFields["auth-password-field"], in: app)
        XCTAssertTrue(waitUntilEnabled(submit), "Submit should enable once the form is valid:\n\(app.debugDescription)")
        submit.tap()

        let message = app.staticTexts["verify-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 10), "Verification screen did not appear:\n\(app.debugDescription)")
        XCTAssertTrue(message.label.contains("tester@example.com"), "Unexpected message: \(message.label)")
        XCTAssertTrue(app.buttons["verify-resend"].exists)
    }

    @MainActor
    func testWrongPasswordShowsErrorMessage() throws {
        let app = launchApp()
        let signIn = app.buttons["welcome-signin"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        signIn.tap()

        type("nobody@example.com", into: app.textFields["auth-email-field"], in: app)
        type("WrongPass1", into: app.secureTextFields["auth-password-field"], in: app)
        app.buttons["auth-submit"].tap()

        let error = app.staticTexts.matching(identifier: "auth-error").firstMatch
        let banner = error.exists ? error : app.otherElements["auth-error"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        XCTAssertTrue(banner.label.localizedCaseInsensitiveContains("incorrect")
            || banner.label.localizedCaseInsensitiveContains("wrong")
            || banner.label.localizedCaseInsensitiveContains("invalid"), "Unexpected error text: \(banner.label)")
        XCTAssertFalse(banner.label.contains("auth.error"), "Message must be localized, not a key")
    }

    @MainActor
    func testForgotPasswordShowsConfirmation() throws {
        let app = launchApp()
        let signIn = app.buttons["welcome-signin"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        signIn.tap()
        type("tester@example.com", into: app.textFields["auth-email-field"], in: app)
        app.buttons["auth-forgot"].tap()

        let submit = app.buttons["auth-submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["auth-email-field"].value as? String, "tester@example.com")
        submit.tap()
        XCTAssertTrue(app.staticTexts["reset-sent-message"].waitForExistence(timeout: 10))
    }

    // MARK: Helpers

    @MainActor
    private func waitUntilEnabled(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "isEnabled == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// iOS offers a generated password on new-password fields (a popover with a close button). Close it so
    /// it doesn't swallow keystrokes; harmless when no suggestion is shown.
    @MainActor
    private func dismissStrongPasswordSuggestion(in app: XCUIApplication) {
        let close = app.buttons.matching(NSPredicate(format: "identifier == 'xmark'")).firstMatch
        if close.waitForExistence(timeout: 2) { close.tap() }
        let decline = app.buttons["Choose My Own Password"]
        if decline.exists { decline.tap() }
    }

    /// Types into a field and verifies every character landed; a short count clears and retypes.
    @MainActor
    private func type(_ text: String, into field: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        for _ in 0..<3 {
            // Only password fields get the suggestion; waiting for it on other fields costs ~4 s each. On a slow machine it
            // comes late, over the first attempt, so every attempt looks for it. Closing it can take the focus away.
            if field.elementType == .secureTextField { dismissStrongPasswordSuggestion(in: app) }
            if !hasFocus(field) { field.tap() }
            let before = (field.value as? String) ?? ""
            if !before.isEmpty { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: before.count + 2)) }
            field.typeText(text)
            if ((field.value as? String) ?? "").count == text.count { return }
        }
        XCTFail("Could not type into \(field.identifier)")
    }

    @MainActor
    private func hasFocus(_ field: XCUIElement) -> Bool {
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: focused, object: field)], timeout: 2) == .completed
    }
}
