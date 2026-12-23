import XCTest

/// Coach tab against the scripted coach (`-uitest-fake-coach`, no network), in English:
/// send a message → streamed answer → proposal card → Apply → the program exists in the Workout tab.
final class CoachUITests: XCTestCase {
    @MainActor
    private func launch(_ extra: String..., acceptConsent: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += [
            "-uitest-fake-auth", "-uitest-onboarded", "-uitest-fake-coach", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ] + extra
        app.launch()
        let tab = app.buttons["tab-coach"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15), app.debugDescription)
        tab.tap()
        if acceptConsent {
            let accept = app.buttons["coach-consent-accept"]
            XCTAssertTrue(accept.waitForExistence(timeout: 45), app.debugDescription)
            accept.tap()
        }
        return app
    }

    @MainActor
    func testNothingIsShownBeforeConsentAndDecliningExplains() throws {
        let app = launch(acceptConsent: false)
        XCTAssertTrue(app.buttons["coach-consent-decline"].waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertFalse(app.textFields["coach-input"].exists)
        app.buttons["coach-consent-decline"].tap()
        XCTAssertTrue(app.staticTexts["The coach is off"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.textFields["coach-input"].exists)
    }

    @MainActor
    func testEmptyConversationOffersStartersAndAttachments() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["coach-empty"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(app.buttons.matching(identifier: "coach-suggestion").count, 3, "three starter prompts")
        XCTAssertFalse(app.staticTexts["coach-quota"].exists, "usage lives in Settings now")
        XCTAssertTrue(app.buttons["coach-dictation"].exists, "the empty field offers dictation")
        app.buttons["coach-attach"].tap()
        XCTAssertTrue(app.buttons["coach-attach-photos"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["coach-attach-file"].exists)
        XCTAssertTrue(app.buttons["coach-attach-think"].exists)
        XCTAssertTrue(app.textFields["coach-input"].exists, "the field stays while the panel is open")
    }

    /// The camera of the coach also leads to the library, and a photo is looked at before it is used.
    @MainActor
    func testTheCameraOffersTheLibraryAndShowsThePhotoFirst() throws {
        let app = launch("-uitest-fake-camera")
        app.buttons["coach-attach"].tap()
        let camera = app.buttons["coach-attach-camera"]
        XCTAssertTrue(camera.waitForExistence(timeout: 5), app.debugDescription)
        camera.tap()
        XCTAssertTrue(app.buttons["camera-library"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons["camera-library"].isEnabled)
        app.buttons["camera-shutter"].tap()
        let use = app.buttons["camera-use"]
        XCTAssertTrue(use.waitForExistence(timeout: 10), app.debugDescription)
        use.tap()
        XCTAssertTrue(app.buttons["coach-attach"].waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    func testTappingAStarterSendsItsFullPromptAtOnce() throws {
        let app = launch()
        // Three of 25 starters are drawn at random, so the test taps whichever comes first.
        let starter = app.buttons.matching(identifier: "coach-suggestion").firstMatch
        XCTAssertTrue(starter.waitForExistence(timeout: 10), app.debugDescription)
        starter.tap()
        XCTAssertTrue(app.descendants(matching: .any)["coach-user-message"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.buttons["coach-suggestion"].exists, "starters leave once the conversation begins")
    }

    @MainActor
    func testAskingForAProgramShowsACardAndApplyingCreatesTheProgram() throws {
        let app = launch()
        let input = app.textFields["coach-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 10), app.debugDescription)
        input.tap()
        input.typeText("Make me a 3-day program")
        app.buttons["coach-send"].tap()

        XCTAssertTrue(app.staticTexts["Coach 3-Day Plan"].waitForExistence(timeout: 15), app.debugDescription)
        let apply = app.buttons["proposal-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 15), app.debugDescription)
        apply.tap()

        let open = app.buttons["coach-open-program"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Applied"].firstMatch.exists)
        open.tap()

        // The Workout tab shows the new program with its three days.
        XCTAssertTrue(app.staticTexts["Day A"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Day C"].exists)
    }

    @MainActor
    func testRejectingACardKeepsTheProgramOut() throws {
        let app = launch()
        let input = app.textFields["coach-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 10), app.debugDescription)
        input.tap()
        input.typeText("Make me a program")
        app.buttons["coach-send"].tap()
        let reject = app.buttons["proposal-reject"]
        XCTAssertTrue(reject.waitForExistence(timeout: 15), app.debugDescription)
        reject.tap()
        XCTAssertTrue(app.staticTexts["Rejected"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.buttons["proposal-apply"].exists)
    }
}
