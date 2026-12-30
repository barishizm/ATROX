import XCTest

/// Logging food, start to finish, on the tab the app opens on.
final class NutritionUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func launch(_ extra: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-shell.tab", "nutrition",
            "-uitest-fake-auth", "-uitest-onboarded", "-uitest-fake-coach", "-uitest-fake-social", "-uitest-fake-health",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ] + extra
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

    /// Two questions at most stand between the diary and a target, and the dial changes it before it is used.
    @MainActor
    func testATargetIsWorkedOutFromTheProfileAndMovedWithTheDial() {
        let app = launch()
        let start = app.buttons["nutrition-target-set"]
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        walkThroughTheSetup(app)
        let movement = app.buttons["plan-movement-light"]
        if !movement.waitForExistence(timeout: 5) { app.buttons["plan-next"].tap() }
        XCTAssertTrue(movement.waitForExistence(timeout: 5))
        movement.tap()
        let calories = app.descendants(matching: .any)["plan-calories"]
        XCTAssertTrue(calories.waitForExistence(timeout: 5))
        let before = calories.label
        app.descendants(matching: .any)["plan-dial"].coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.3)).tap()
        expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: calories)
        waitForExpectations(timeout: 5)
        app.buttons["plan-use"].tap()
        XCTAssertTrue(app.buttons["nutrition-target-edit"].waitForExistence(timeout: 5))
        app.buttons["nutrition-target-edit"].tap()
        XCTAssertTrue(app.buttons["plan-close"].waitForExistence(timeout: 5), "the gauge opens the target")
        app.buttons["plan-close"].tap()
        XCTAssertFalse(start.exists)
    }

    /// Page by page to the target; the consent has two answers of its own.
    @MainActor
    private func walkThroughTheSetup(_ app: XCUIApplication) {
        let next = app.buttons["setup-next"], notNow = app.buttons["food-consent-decline"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        for _ in 0..<12 {
            if notNow.exists {
                for _ in 0..<4 where !notNow.isHittable { app.swipeUp() }
                notNow.tap()
            } else if next.exists {
                next.tap()
            } else {
                return
            }
            // The next page slides in.
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        }
        XCTFail("the setup does not end")
    }

    /// Without a target the setup opens by itself. It can be left, and the bullseye goes on where it stopped.
    @MainActor
    func testTheSetupOpensByItselfAndGoesOnWhereItWasLeft() {
        let app = launch("-uitest-nutrition-setup")
        let next = app.buttons["setup-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 40))
        XCTAssertFalse(app.buttons["setup-back"].exists, "the first page")
        next.tap()
        XCTAssertTrue(app.buttons["setup-back"].waitForExistence(timeout: 5))
        app.buttons["setup-close"].tap()
        let bullseye = app.buttons["nutrition-target-set"]
        XCTAssertTrue(bullseye.waitForExistence(timeout: 5))
        XCTAssertFalse(next.waitForExistence(timeout: 4), "closed once, it stays closed")
        bullseye.tap()
        XCTAssertTrue(app.buttons["setup-back"].waitForExistence(timeout: 5), "not from the start again")
        walkThroughTheSetup(app)
        XCTAssertTrue(app.buttons["plan-close"].waitForExistence(timeout: 5))
        app.buttons["plan-close"].tap()
        XCTAssertTrue(bullseye.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["nutrition-burned"].exists, "Health was connected on the way")
    }

    /// Four weeks of food and weigh-ins: the page says what they mean, a day can be left out, and the target moves only when
    /// the person agrees.
    @MainActor
    func testTheWeeklyLookBackMovesTheTargetOnlyWhenAskedTo() {
        let app = launch("-uitest-demo-history", "-debug-showcase", "-debug-checkin")
        let news = app.buttons["Weekly look back is ready"]
        XCTAssertTrue(news.waitForExistence(timeout: 40))
        news.tap()
        let used = app.descendants(matching: .any)["check-in-used"]
        XCTAssertTrue(used.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["check-in-verdict"].exists)
        let counted = app.staticTexts["check-in-counted"]
        let day = app.buttons.matching(identifier: "check-in-day").element(boundBy: 0), use = app.buttons["check-in-use"]
        XCTAssertTrue(use.exists)
        // Behind the two answers a touch would land on one of them.
        for _ in 0..<6 where !day.exists || day.frame.maxY > use.frame.minY - 8 { app.swipeUp(velocity: .slow) }
        XCTAssertLessThan(day.frame.maxY, use.frame.minY)
        let before = counted.label
        day.tap()
        expectation(for: NSPredicate(format: "exists == true AND label != %@", before), evaluatedWith: counted)
        waitForExpectations(timeout: 5)
        use.tap()
        XCTAssertTrue(app.buttons["nutrition-target-edit"].waitForExistence(timeout: 5))
        XCTAssertFalse(news.exists, "it was answered")
    }

    @MainActor
    func testAnotherPortionIsLoggedAndTakenBack() {
        let app = launch()
        openBreakfast(app)
        app.buttons["add-food-portion-banana"].tap()
        let double = app.buttons["portion-2.0"]
        XCTAssertTrue(double.waitForExistence(timeout: 5))
        double.tap()
        app.buttons["portion-add"].tap()
        let ring = app.descendants(matching: .any)["add-food-ring"]
        expectation(for: NSPredicate(format: "label CONTAINS '210'"), evaluatedWith: ring)
        waitForExpectations(timeout: 5)
        app.buttons["food-undo"].tap()
        expectation(for: NSPredicate(format: "NOT label CONTAINS '210'"), evaluatedWith: ring)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testATypedNumberIsLoggedAsCalories() {
        let app = launch()
        openBreakfast(app)
        app.buttons["add-food-search"].tap()
        app.textFields["add-food-query"].typeText("350")
        let row = app.buttons["add-food-typed"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        expectation(for: NSPredicate(format: "label CONTAINS '350'"), evaluatedWith: app.descendants(matching: .any)["add-food-ring"])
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

    /// The two buttons of the diary ask for no meal; what was logged can be taken back there.
    @MainActor
    func testAMealIsDescribedFromTheDiaryAndTakenBack() {
        let app = launch()
        let write = app.buttons["nutrition-log-text"]
        XCTAssertTrue(write.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["nutrition-log-camera"].exists)
        write.tap()
        let accept = app.buttons["food-consent-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 5), "nothing is sent before consent")
        for _ in 0..<4 where !accept.isHittable { app.swipeUp() }
        accept.tap()
        let field = app.textViews["text-meal-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Rice for lunch")
        app.buttons["text-meal-analyze"].tap()
        let save = app.buttons["food-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 20))
        save.tap()
        let undo = app.buttons["food-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 10))
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
    }

    /// Shutter, look, save: the photo becomes a meal, and a photo taken back does not.
    @MainActor
    func testAPhotoBecomesAMealThatWasCheckedFirst() {
        let app = launch("-uitest-fake-camera", "-uitest-pro", "-uitest-slow-food")
        openBreakfast(app)
        app.buttons["add-food-camera"].tap()
        let accept = app.buttons["food-consent-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 5), "nothing is sent before consent")
        for _ in 0..<4 where !accept.isHittable { app.swipeUp() }
        accept.tap()
        let shutter = app.buttons["capture-shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 5))
        shutter.tap()
        let again = app.buttons["estimate-again"]
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        again.tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 5))
        shutter.tap()

        let totals = app.descendants(matching: .any)["food-totals"]
        XCTAssertTrue(totals.waitForExistence(timeout: 20))
        XCTAssertTrue(totals.label.contains("553"), totals.label)
        app.buttons.matching(identifier: "estimate-item").element(boundBy: 0).tap()
        let half = app.buttons["portion-0.5"]
        XCTAssertTrue(half.waitForExistence(timeout: 5))
        half.tap()
        expectation(for: NSPredicate(format: "label CONTAINS '429'"), evaluatedWith: totals)
        waitForExpectations(timeout: 5)
        app.buttons["food-save"].tap()
        XCTAssertTrue(app.buttons["nutrition-add-breakfast"].waitForExistence(timeout: 5), "back in the diary")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '429'")).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAScannedProductIsAddedInTwoTouches() {
        let app = launch("-uitest-fake-camera")
        openBreakfast(app)
        app.buttons["add-food-barcode"].tap()
        let add = app.buttons["capture-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["capture-product-kcal"].label.contains("203"))
        add.tap()
        XCTAssertTrue(app.buttons["nutrition-add-breakfast"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '203'")).firstMatch.waitForExistence(timeout: 5))
    }

    /// The package on the table is a known one; the typed number is not. Its answer stays, also when the field is opened again and
    /// left, until the person asks for another product.
    @MainActor
    func testATypedNumberKeepsItsAnswerWhileThePackageLiesThere() {
        let app = launch("-uitest-fake-camera", "-uitest-slow-code")
        openBreakfast(app)
        app.buttons["add-food-barcode"].tap()
        let type = app.buttons["capture-type-code"]
        XCTAssertTrue(type.waitForExistence(timeout: 5))
        type.tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("5901234123457")
        app.alerts.buttons["Find"].tap()
        XCTAssertTrue(app.buttons["capture-manual"].waitForExistence(timeout: 5), app.debugDescription)
        // Longer than the camera needs to read the package.
        XCTAssertFalse(app.buttons["capture-add"].waitForExistence(timeout: 10))
        type.tap()
        app.alerts.buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["capture-add"].waitForExistence(timeout: 10), "leaving the field keeps the answer")
        app.buttons["capture-other"].tap()
        XCTAssertTrue(app.buttons["capture-add"].waitForExistence(timeout: 20), "now the package is read again")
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
        XCTAssertTrue(app.buttons[title].waitForExistence(timeout: 5))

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
        XCTAssertTrue(app.buttons[title].waitForExistence(timeout: 5), "the diary did not jump to today")
        expectation(for: NSPredicate(format: "label CONTAINS '321'"), evaluatedWith: app.buttons["nutrition-meal-breakfast"])
        waitForExpectations(timeout: 5)
    }

    /// Tapping a logged food opens it, and it can be deleted there, not only from a long press.
    @MainActor
    func testALoggedFoodIsDeletedFromItsForm() {
        let app = launch()
        openBreakfast(app)
        app.buttons["add-food-banana"].tap()
        app.buttons["add-food-done"].tap()
        let breakfast = app.buttons["nutrition-meal-breakfast"]
        XCTAssertTrue(breakfast.waitForExistence(timeout: 5))
        breakfast.tap()
        let entry = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Banana'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        let delete = app.buttons["manual-delete"]
        XCTAssertTrue(app.buttons["manual-save"].waitForExistence(timeout: 5))
        // Below the portion ruler; a form builds its rows as they come into view.
        for _ in 0..<4 where !(delete.exists && delete.isHittable) { app.swipeUp(velocity: .slow) }
        delete.tap()
        XCTAssertTrue(delete.waitForNonExistence(timeout: 5))
        XCTAssertTrue(entry.waitForNonExistence(timeout: 5))
        let undo = app.buttons["food-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
    }

    /// A stray tap does not end a running fast.
    @MainActor
    func testEndingAFastBeforeItsGoalAsksFirst() {
        let app = launch()
        let start = app.buttons["nutrition-fasting-start"]
        XCTAssertTrue(app.buttons["nutrition-add-breakfast"].waitForExistence(timeout: 30))
        swipeUp(to: start, in: app)
        app.buttons["fast-plan-16:8"].tap()
        start.tap()
        let end = app.buttons["nutrition-fasting-end"]
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        swipeUp(to: end, in: app)
        end.tap()
        XCTAssertTrue(app.staticTexts["End the fast before its goal?"].waitForExistence(timeout: 5))
        XCTAssertTrue(end.exists, "still fasting")
        app.buttons.matching(NSPredicate(format: "label == 'End fast' AND identifier != 'nutrition-fasting-end'")).firstMatch.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
    }

    /// Pages up until the whole element is on screen. `isHittable` fails the test when it is asked while a page is still
    /// moving and the element is half outside; its frame can always be read.
    @MainActor
    private func swipeUp(to element: XCUIElement, in app: XCUIApplication) {
        let screen = app.windows.firstMatch.frame
        for _ in 0..<8 {
            let settled = Date().addingTimeInterval(2)
            while Date() < settled {
                // A lazy stack may take the element away between two questions; a snapshot throws instead of failing the test.
                if let frame = try? element.snapshot().frame, screen.contains(frame) { return }
                RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            }
            app.swipeUp(velocity: .slow)
        }
    }
}
