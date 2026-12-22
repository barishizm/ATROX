import XCTest

/// Logging food, start to finish, on the tab the app opens on.
final class NutritionUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uitest-fake-auth", "-uitest-onboarded", "-uitest-fake-coach", "-uitest-fake-social", "-uitest-fake-health",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        return app
    }

    @MainActor
    private func openBreakfast(_ app: XCUIApplication) {
        let add = app.buttons["nutrition-add-breakfast"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        for _ in 0..<4 where !add.isHittable { app.swipeUp(velocity: .slow) }
        add.tap()
        XCTAssertTrue(app.buttons["add-food-search"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAFoodLoggedOnceIsOfferedFirstTheNextTime() {
        let app = launch()
        openBreakfast(app)
        XCTAssertFalse(app.buttons["add-food-logged-Banana"].exists)
        app.buttons["add-food-banana"].tap()
        app.buttons["add-food-done"].tap()

        openBreakfast(app)
        let again = app.buttons["add-food-logged-Banana"]
        XCTAssertTrue(again.waitForExistence(timeout: 5), "one tap logs what was eaten before")
        XCTAssertFalse(app.buttons["add-food-banana"].exists, "not twice in the list")
        again.tap()
        let ring = app.descendants(matching: .any)["add-food-ring"]
        let doubled = NSPredicate(format: "label CONTAINS '210'")
        expectation(for: doubled, evaluatedWith: ring)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testTheSearchTileOpensTheKeyboardAndAnEmptyResultOffersManualEntry() {
        let app = launch()
        openBreakfast(app)
        app.buttons["add-food-search"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.textFields["add-food-query"].typeText("qzxqzx")
        XCTAssertTrue(app.staticTexts["add-food-none"].waitForExistence(timeout: 30))
        app.buttons["add-food-search-cancel"].tap()
        XCTAssertTrue(app.buttons["add-food-done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["add-food-banana"].exists)
    }

    @MainActor
    func testThePhotoOfferAndThePaywallCloseBackToTheMeal() {
        let app = launch()
        openBreakfast(app)
        app.buttons["add-food-camera"].tap()
        let offer = app.buttons["food-promo-unlock"]
        XCTAssertTrue(offer.waitForExistence(timeout: 5))
        offer.tap()
        let close = app.buttons["paywall-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(offer.waitForExistence(timeout: 5))
        app.buttons["food-promo-close"].tap()
        XCTAssertTrue(app.buttons["add-food-banana"].waitForExistence(timeout: 5))
    }

    /// A food typed in while yesterday is open belongs to yesterday, and yesterday stays open.
    @MainActor
    func testAFoodEnteredForAnotherDayStaysOnThatDay() throws {
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: Date()))
        try XCTSkipIf(Calendar.current.component(.day, from: Date()) == 1, "yesterday is on another page of the calendar")
        let app = launch()
        let calendar = app.buttons["nutrition-calendar"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 30))
        calendar.tap()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "EEEE, MMMM d"
        let title = formatter.string(from: yesterday)
        let day = app.datePickers.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5), app.datePickers.debugDescription)
        day.tap()
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))

        openBreakfast(app)
        app.buttons["add-food-more"].tap()
        app.buttons["Enter manually"].tap()
        let name = app.textFields["manual-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Porridge")
        // The search field of the page below is the first one.
        let calories = app.textFields.element(boundBy: 2)
        calories.tap()
        calories.typeText("321")
        app.buttons["manual-save"].tap()
        app.buttons["add-food-done"].tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), "the diary did not jump to today")
        expectation(for: NSPredicate(format: "label CONTAINS '321'"), evaluatedWith: app.buttons["nutrition-meal-breakfast"])
        waitForExpectations(timeout: 5)
    }
}
