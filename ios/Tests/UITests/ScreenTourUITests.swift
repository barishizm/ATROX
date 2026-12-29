import XCTest

/// Walks the app with a seeded training history and writes a picture of every screen, for looking at a change on all of
/// them (`tools/autopilot/tour.sh`). Skipped unless `TOUR_DIR` says where the pictures go, so CI never runs it.
final class ScreenTourUITests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")
    private var count = 0

    override func setUpWithError() throws {
        guard let path = ProcessInfo.processInfo.environment["TOUR_DIR"], !path.isEmpty else {
            throw XCTSkip("Set TOUR_DIR to write the pictures")
        }
        folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        continueAfterFailure = true
    }

    // MARK: Tools

    @MainActor
    private func launch(_ extra: [String] = [], onboarded: Bool = true) -> XCUIApplication {
        let environment = ProcessInfo.processInfo.environment
        let language = environment["TOUR_LANG"] ?? "en"
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-fake-auth", "-uitest-fake-coach", "-uitest-fake-social", "-uitest-fake-health", "-shell.tab", "nutrition"]
        if onboarded { app.launchArguments += ["-uitest-onboarded", "-uitest-demo-history"] }
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "tr" ? "tr_TR" : "en_US"]
        app.launchArguments += ["-settings.theme", environment["TOUR_THEME"] ?? "dark"]
        if let size = environment["TOUR_TEXT"], !size.isEmpty {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", size]
        }
        app.launchArguments += extra
        app.launch()
        return app
    }

    @MainActor
    private func shot(_ name: String, after seconds: TimeInterval = 0.8) {
        Thread.sleep(forTimeInterval: seconds)
        count += 1
        let prefix = String(self.name.split(separator: " ").last?.dropLast().dropFirst(4) ?? "")
        let file = folder.appendingPathComponent(String(format: "%@-%02d-%@.png", prefix, count, name))
        XCTAssertNoThrow(try XCUIScreen.main.screenshot().pngRepresentation.write(to: file))
    }

    @MainActor
    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        let predicate = id.hasSuffix("*")
            ? NSPredicate(format: "identifier BEGINSWITH %@", String(id.dropLast())) : NSPredicate(format: "identifier == %@", id)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    /// Taps an element, scrolling down to it when needed. False (and a note in the log) when it is not on the screen.
    @MainActor @discardableResult
    private func tap(_ id: String, in app: XCUIApplication, scrolls: Int = 6, wait: TimeInterval = 5) -> Bool {
        let target = element(id, in: app)
        guard target.waitForExistence(timeout: wait) || scrolls > 0 else { print("TOUR missing \(id)\n\(app.debugDescription)"); return false }
        for _ in 0..<scrolls where !(target.exists && target.isHittable) { app.swipeUp(velocity: .slow) }
        guard target.exists, target.isHittable else {
            print("TOUR missing \(id) exists \(target.exists)\nTREE \(app.debugDescription)")
            return false
        }
        target.tap()
        return true
    }

    @MainActor
    private func back(_ app: XCUIApplication) {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        if button.exists, button.isHittable { button.tap() } else { app.swipeRight() }
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// The page from the top to its end, one picture per screenful.
    @MainActor
    private func pages(_ name: String, in app: XCUIApplication, _ more: Int) {
        shot(name, after: 1.2)
        for page in 0..<more {
            app.swipeUp(velocity: .slow)
            shot("\(name)-\(page + 2)", after: 0.6)
        }
        for _ in 0..<(more + 1) { app.swipeDown(velocity: .fast) }
    }

    // MARK: Tours

    @MainActor
    func testWorkout() {
        let app = launch()
        tap("tab-workout", in: app, scrolls: 0, wait: 20)
        _ = element("workout-streak", in: app).waitForExistence(timeout: 30)
        pages("today", in: app, 1)
        if tap("workout-tab-programs", in: app) { shot("programs") }
        if tap("program-card-Upper*", in: app) {
            pages("program-editor", in: app, 1)
            if tap("routine-day-*", in: app) { pages("program-day", in: app, 1); back(app) }
            back(app)
        }
        if tap("workout-create", in: app) { shot("create"); tap("create-template", in: app); shot("templates"); back(app); back(app) }
        if tap("workout-history", in: app) {
            pages("history", in: app, 1)
            if tap("history-row", in: app) { pages("history-detail", in: app, 1); back(app) }
            back(app)
        }
        if tap("workout-streak", in: app) { pages("weekly", in: app, 1); back(app) }
    }

    @MainActor
    func testLiveWorkout() {
        let app = launch()
        tap("tab-workout", in: app, scrolls: 0, wait: 20)
        _ = element("workout-streak", in: app).waitForExistence(timeout: 30)
        tap("workout-tab-programs", in: app)
        tap("program-card-Upper*", in: app)
        tap("routine-day-*", in: app)
        guard tap("routine-day-live", in: app) else { return shot("live-missing") }
        shot("live", after: 2)
        tap("set-weight-0", in: app)
        shot("live-keypad")
        tap("keypad-next", in: app)
        shot("live-keypad-reps")
        tap("keypad-close", in: app)
        tap("set-rir-0", in: app)
        shot("live-keypad-rir")
        tap("keypad-close", in: app)
        tap("set-complete-0", in: app)
        if element("rest-primer-later", in: app).waitForExistence(timeout: 3) {
            shot("live-rest-primer")
            tap("rest-primer-later", in: app)
        }
        shot("live-resting")
        tap("workout-exercise-menu", in: app)
        shot("live-exercise-menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        tap("set-complete-1", in: app)
        tap("set-complete-2", in: app)
        shot("live-done-sets")
        tap("workout-minimize", in: app)
        shot("live-minimized")
        tap("workout-mini-bar", in: app)
        tap("workout-finish", in: app)
        shot("live-finish-prompt")
        tap("finish-confirm", in: app, scrolls: 0)
        shot("summary", after: 2.5)
        app.swipeUp(velocity: .slow)
        shot("summary-2")
    }

    /// Superset order, the keypad that finishes a set, and undo.
    @MainActor
    func testSuperset() {
        let app = launch()
        tap("tab-workout", in: app, scrolls: 0, wait: 20)
        _ = element("workout-streak", in: app).waitForExistence(timeout: 30)
        tap("workout-tab-programs", in: app)
        tap("program-card-Arms", in: app)
        shot("day")
        tap("routine-day-live", in: app)
        tap("set-reps-0", in: app, wait: 10)
        shot("keypad")
        tap("keypad-next", in: app)
        if element("rest-primer-later", in: app).waitForExistence(timeout: 2) { tap("rest-primer-later", in: app) }
        shot("partner-next")
        app.buttons.matching(identifier: "set-complete-0").element(boundBy: 1).tap()
        if element("rest-primer-later", in: app).waitForExistence(timeout: 3) { tap("rest-primer-later", in: app) }
        shot("round-done")
        tap("workout-exercise-menu", in: app)
        app.buttons.matching(NSPredicate(format: "label IN {'Remove exercise', 'Hareketi kaldır', 'Hareketi çıkar'}")).firstMatch.tap()
        shot("removed")
        tap("workout-undo", in: app, scrolls: 0)
        shot("undone")
    }

    @MainActor
    func testAnalysis() {
        let app = launch()
        tap("tab-analysis", in: app, scrolls: 0, wait: 20)
        _ = element("analysis-overall", in: app).waitForExistence(timeout: 30)
        pages("muscles", in: app, 3)
        if tap("muscle-row-*", in: app) { pages("muscle-detail", in: app, 1); back(app) }
        for index in [1, 2] {
            let segment = element("analysis-section-picker", in: app).buttons.element(boundBy: index)
            guard segment.exists else { print("TOUR missing section \(index)"); continue }
            segment.tap()
            pages(index == 1 ? "progress" : "insights", in: app, index == 1 ? 2 : 1)
        }
    }

    @MainActor
    func testLibrary() {
        let app = launch()
        tap("tab-workout", in: app, scrolls: 0, wait: 20)
        _ = element("workout-streak", in: app).waitForExistence(timeout: 30)
        tap("workout-menu", in: app)
        let labels = ["library", "kütüphane", "exercises", "hareket"].map { NSPredicate(format: "label CONTAINS[c] %@", $0) }
        app.buttons.matching(NSCompoundPredicate(orPredicateWithSubpredicates: labels)).firstMatch.tap()
        shot("library", after: 2)
        if tap("library-filter-button", in: app) { shot("library-filter"); tap("library-filter-done", in: app, scrolls: 0) }
        let search = app.textFields["library-search"]
        if search.waitForExistence(timeout: 3) { search.tap(); search.typeText("bench"); shot("library-search") }
        if tap("library-row-barbell-bench-press-medium-grip", in: app) {
            pages("exercise-detail", in: app, 2)
            if tap("open-exercise-score", in: app) { pages("exercise-score", in: app, 2); back(app) }
            if tap("open-exercise-history", in: app) { pages("exercise-history", in: app, 1); back(app) }
        }
    }

    @MainActor
    func testNutrition() {
        let app = launch()
        _ = element("nutrition-root", in: app).waitForExistence(timeout: 30)
        shot("diary", after: 1.5)
        if tap("nutrition-target-set", in: app) {
            for page in ["diary", "photo", "voice"] { shot("nutrition-setup-\(page)", after: 3.5); tap("setup-next", in: app, scrolls: 0) }
            shot("nutrition-setup-sharing", after: 1.5)
            tap("food-consent-decline", in: app)
            for page in ["water", "recipes", "health"] { shot("nutrition-setup-\(page)", after: 3.5); tap("setup-next", in: app, scrolls: 0) }
            shot("nutrition-plan-movement", after: 1.5)
            if tap("plan-movement-light", in: app) { pages("nutrition-plan", in: app, 2); tap("plan-use", in: app) }
        }
        app.swipeUp()
        shot("diary-water")
        app.swipeDown()
        if tap("nutrition-add-*", in: app) { shot("add-food", after: 1.5); app.swipeDown(velocity: .fast); shot("add-food-closed") }
        if tap("nutrition-tab-recipes", in: app, scrolls: 0) { pages("recipes", in: app, 1) }
        if tap("recipe-card-*", in: app) { pages("recipe", in: app, 2) }
    }

    @MainActor
    func testCoach() {
        let app = launch()
        tap("tab-coach", in: app, scrolls: 0, wait: 20)
        shot("coach", after: 1.5)
        if tap("coach-consent-accept", in: app, scrolls: 2) { shot("coach-ready", after: 1.5) }
        if tap("coach-suggestion", in: app, scrolls: 0) {
            shot("coach-thinking", after: 0.4)
            shot("coach-answer", after: 4)
        }
    }

    @MainActor
    func testProfile() {
        let app = launch()
        tap("tab-profile", in: app, scrolls: 0, wait: 20)
        pages("profile", in: app, 1)
        if tap("profile-level", in: app) { shot("rewards", after: 1.2); app.swipeDown(velocity: .fast) }
        guard tap("profile-settings", in: app) else { return }
        pages("settings", in: app, 2)
        for (id, name) in [
            ("settings-workout", "settings-workout"), ("settings-coach", "settings-coach"), ("settings-privacy", "settings-privacy"),
        ] where tap(id, in: app) { shot(name, after: 1); back(app) }
    }

    @MainActor
    func testPaywall() {
        let app = launch()
        tap("tab-profile", in: app, scrolls: 0, wait: 20)
        tap("profile-settings", in: app)
        tap("settings-subscription", in: app, scrolls: 4)
        pages("paywall", in: app, 1)
    }

    /// A Hevy export handed over by the share sheet, two years of it, into an account without workouts.
    @MainActor
    func testImport() throws {
        let head = "title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,"
        var lines = [head + "weight_kg,reps,distance_km,duration_seconds,rpe"]
        let days: [(String, [(String, Double)])] = [
            ("Push", [("Bench Press (Barbell)", 60), ("Lateral Raise (Dumbbell)", 8), ("Triceps Rope Pushdown", 20)]),
            ("Pull", [("Deadlift (Barbell)", 90), ("Lat Pulldown (Cable)", 45), ("Preacher Curl (Dumbbell)", 12)]),
            ("Legs", [("Squat (Barbell)", 70), ("Leg Press (Machine)", 120), ("Belt Squat March", 40), ("MURPH", 0)]),
        ]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMM yyyy, HH:mm"
        for index in 0..<240 {
            let start = Date(timeIntervalSinceNow: Double(index - 241) * 3 * 86_400)
            let (title, exercises) = days[index % 3]
            for (name, base) in exercises {
                for set in 0..<3 {
                    let kg = base == 0 ? 0 : base + Double(index / 24) * 2.5
                    let times = "\"\(formatter.string(from: start))\",\"\(formatter.string(from: start.addingTimeInterval(3900)))\""
                    lines.append("\(title),\(times),,\(name),,,\(set),normal,\(kg),\(8 - set),,,8")
                }
            }
        }
        let file = folder.appendingPathComponent("workouts.csv")
        try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        let app = launch(["-uitest-onboarded", "-uitest-import-file", file.path], onboarded: false)
        _ = element("import-add", in: app).waitForExistence(timeout: 30)
        shot("review")
        tap("import-row-MURPH", in: app)
        shot("menu")
        app.buttons.matching(NSPredicate(format: "label IN {'Leave out', 'Dışarıda bırak'}")).firstMatch.tap()
        tap("import-matched", in: app)
        shot("matched")
        tap("import-add", in: app)
        _ = element("import-analysis", in: app).waitForExistence(timeout: 60)
        shot("done")
        tap("import-analysis", in: app)
        shot("analysis", after: 4)
        element("analysis-section-picker", in: app).buttons.element(boundBy: 1).tap()
        shot("progress", after: 2)
        app.swipeUp(velocity: .slow)
        shot("progress-2")
        tap("tab-workout", in: app)
        shot("today", after: 1.5)
        app.terminate()
        let again = launch(["-uitest-onboarded"], onboarded: false)
        tap("tab-workout", in: again, scrolls: 0, wait: 20)
        tap("workout-import", in: again)
        shot("start")
    }

    /// Screens that need a special start.
    @MainActor
    func testRareStates() {
        _ = launch(["-uitest-store-failed"])
        shot("store-failed", after: 3)
        let empty = launch(["-uitest-onboarded"], onboarded: false)
        tap("tab-workout", in: empty, scrolls: 0, wait: 20)
        shot("today-empty", after: 1.5)
        tap("workout-create", in: empty)
        tap("create-quick-workout", in: empty)
        shot("live-empty")
        tap("workout-add-exercise", in: empty)
        shot("library-popular", after: 1.5)
        empty.swipeDown(velocity: .fast)
    }

    /// Without an account: in, through the questions, around the app, and the way to an account.
    @MainActor
    func testGuest() {
        let app = launch(onboarded: false)
        _ = element("welcome-guest", in: app).waitForExistence(timeout: 20)
        shot("methods")
        tap("welcome-guest", in: app)
        shot("first-question", after: 1.5)
    }

    /// The questions after the name, with the touch that answers each: a card turns the page by itself, nil is the button.
    private static let questions: [(String, String?)] = [
        ("birth", nil), ("sex", "onboarding-sex-male"), ("body", nil), ("goal", "onboarding-goal-*"),
        ("experience", "onboarding-experience-*"), ("days", nil), ("equipment", "onboarding-equipment-*"), ("focus", nil), ("limits", nil),
    ]

    /// Every question of the first start, answered as a guest, up to the first screen of the app.
    @MainActor
    func testOnboarding() {
        let app = launch(onboarded: false)
        tap("welcome-guest", in: app, wait: 20)
        let name = app.textFields["onboarding-first-name"]
        _ = name.waitForExistence(timeout: 10)
        name.tap()
        name.typeText("Ada")
        shot("name")
        tap("onboarding-continue", in: app, scrolls: 0)
        for (name, choice) in Self.questions {
            shot(name, after: 1.2)
            if name == "focus" {
                app.buttons["Chest"].firstMatch.tap()
                shot("focus-picked", after: 1)
            }
            tap(choice ?? "onboarding-continue", in: app, scrolls: 0)
        }
        shot("terms", after: 1.5)
        tap("onboarding-terms-accept", in: app)
        shot("contribution", after: 1.5)
        tap("onboarding-contribution-skip", in: app)
        shot("first-set", after: 1.5)
        tap("onboarding-lifts-skip", in: app)
        _ = element("onboarding-program-start", in: app).waitForExistence(timeout: 20)
        shot("first-program", after: 1.5)
        tap("onboarding-program-start", in: app, scrolls: 0)
        _ = element("onboarding-account-skip", in: app).waitForExistence(timeout: 20)
        shot("account-offer", after: 1)
        tap("onboarding-account-skip", in: app, scrolls: 0)
        _ = element("workout-root", in: app).waitForExistence(timeout: 20)
        shot("first-screen", after: 2)
    }

    /// The real store, no stand-ins: a guest trains, the app is killed, and the set is finished from the Lock Screen.
    /// Only on a simulator nobody is signed in on.
    @MainActor
    func testLockScreenAfterAKill() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        guard element("welcome-start", in: app).waitForExistence(timeout: 30) else { throw XCTSkip("someone is signed in here") }
        shot("welcome", after: 1)
        answerQuestions(app)
        tap("tab-workout", in: app)
        tap("workout-create", in: app)
        tap("create-quick-workout", in: app)
        tap("workout-add-exercise", in: app)
        tap("library-row-barbell-bench-press-medium-grip", in: app)
        tap("library-add-button", in: app)
        tap("set-weight-0", in: app)
        for key in ["6", "0"] { tap("keypad-\(key)", in: app, scrolls: 0) }
        tap("keypad-next", in: app, scrolls: 0)
        tap("keypad-5", in: app, scrolls: 0)
        tap("keypad-next", in: app, scrolls: 0)
        shot("first-set", after: 2)
        if element("rest-primer-allow", in: app).exists { tap("rest-primer-allow", in: app, scrolls: 0) }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if springboard.buttons["Allow"].waitForExistence(timeout: 5) { springboard.buttons["Allow"].tap() }
        tap("rest-skip", in: app, scrolls: 0)
        app.terminate()
        lock()
        lock()
        shot("locked", after: 3)
        let done = springboard.buttons["Set done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10), springboard.debugDescription)
        done.tap()
        // The system has to start the app for this; opening the app too early would kill that very process.
        let refreshed = springboard.buttons["Skip"].firstMatch.waitForExistence(timeout: 30)
        shot("done-on-lock-screen", after: 1)
        XCTAssertTrue(refreshed, "the Lock Screen still shows the set that was finished")
        app.launch()
        app.buttons.matching(NSPredicate(format: "identifier == 'workout-mini-bar'")).firstMatch.tap()
        shot("app-again", after: 3)
    }

    @MainActor
    private func lock() {
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// Name to consents with the first answer that will do.
    @MainActor
    private func answerQuestions(_ app: XCUIApplication) {
        tap("welcome-start", in: app, wait: 20)
        let name = app.textFields["onboarding-first-name"]
        _ = name.waitForExistence(timeout: 10)
        name.tap()
        name.typeText("Ada")
        tap("onboarding-continue", in: app, scrolls: 0)
        for (_, choice) in Self.questions {
            Thread.sleep(forTimeInterval: 1.2)
            tap(choice ?? "onboarding-continue", in: app, scrolls: 0)
        }
        tap("onboarding-terms-accept", in: app, wait: 10)
        tap("onboarding-contribution-skip", in: app, wait: 10)
        tap("onboarding-lifts-skip", in: app, wait: 10)
        tap("onboarding-program-skip", in: app, scrolls: 0, wait: 20)
        tap("onboarding-account-skip", in: app, scrolls: 0, wait: 20)
        _ = element("workout-root", in: app).waitForExistence(timeout: 20)
    }

    /// The same as a guest who finished the questions and has trained.
    @MainActor
    func testGuestInside() {
        let app = launch(["-uitest-guest"])
        tap("tab-profile", in: app, scrolls: 0, wait: 20)
        shot("profile", after: 1.5)
        tap("guest-create-account", in: app)
        shot("account-sheet", after: 1.2)
        tap("account-sheet-cancel", in: app)
        tap("profile-settings", in: app)
        shot("settings")
        app.swipeUp()
        shot("settings-2")
        back(app)
        tap("tab-coach", in: app, scrolls: 0)
        shot("coach")
        tap("tab-profile", in: app, scrolls: 0)
        tap("guest-create-account", in: app)
        app.buttons["welcome-google"].firstMatch.tap()
        shot("after-sign-in", after: 3)
    }

    @MainActor
    func testWelcome() {
        let app = launch(onboarded: false)
        shot("welcome", after: 4)
        app.swipeUp()
        shot("welcome-2")
        app.terminate()
        let intro = launch(["-uitest-auth-intro"], onboarded: false)
        shot("intro", after: 3)
        for page in 2...3 { tap("welcome-next", in: intro, scrolls: 0); shot("intro-\(page)") }
        if tap("welcome-continue", in: intro, scrolls: 0) { shot("account", after: 1.5) }
    }
}

extension ScreenTourUITests {
    /// Pull-ups without a belt: repetitions are all there is to see.
    @MainActor
    func testBodyweight() {
        let app = launch(["-uitest-onboarded"], onboarded: false)
        tap("tab-workout", in: app, scrolls: 0, wait: 20)
        tap("workout-create", in: app)
        tap("create-quick-workout", in: app)
        tap("workout-add-exercise", in: app)
        let search = app.textFields["library-search"]
        if search.waitForExistence(timeout: 5) { search.tap(); search.typeText("pull up"); shot("search") }
        tap("library-row-pullups", in: app, scrolls: 0)
        tap("library-add-button", in: app)
        shot("live", after: 1)
        for (row, reps) in ["9", "8", "7"].enumerated() {
            tap("set-reps-\(row)", in: app)
            tap("keypad-\(reps)", in: app, scrolls: 0)
            tap("keypad-next", in: app, scrolls: 0)
            if element("rest-primer-later", in: app).waitForExistence(timeout: 1) { tap("rest-primer-later", in: app) }
        }
        shot("live-done", after: 1)
        tap("workout-finish", in: app, scrolls: 0)
        shot("finish", after: 1)
        tap("finish-confirm", in: app, scrolls: 0)
        shot("summary", after: 2.5)
        tap("summary-done", in: app)
        tap("workout-menu", in: app, wait: 10)
        let library = NSPredicate(format: "label CONTAINS[c] 'exercise library' OR label CONTAINS[c] 'kütüphane'")
        app.buttons.matching(library).firstMatch.tap()
        if search.waitForExistence(timeout: 5) { search.tap(); search.typeText("pull up") }
        tap("library-row-pullups", in: app)
        pages("detail", in: app, 1)
        if tap("open-exercise-history", in: app) { shot("history", after: 1.5) }
    }

    @MainActor
    func testFoodLogging() {
        let app = launch()
        tap("nutrition-add-breakfast", in: app, wait: 20)
        for food in ["add-food-oats", "add-food-banana", "add-food-egg_boiled"] { tap(food, in: app) }
        tap("add-food-done", in: app, scrolls: 0)
        shot("diary", after: 1)
        tap("nutrition-add-breakfast", in: app)
        shot("logged-before", after: 1)
        tap("add-food-search", in: app, scrolls: 0)
        app.textFields["add-food-query"].typeText("yogurt")
        shot("search", after: 4)
        app.textFields["add-food-query"].typeText("qzxqzx")
        shot("nothing-found", after: 4)
        tap("add-food-search-cancel", in: app, scrolls: 0)
        shot("search-left", after: 0.6)
        tap("add-food-camera", in: app, scrolls: 0)
        shot("photo-offer", after: 1.2)
        tap("food-promo-unlock", in: app)
        shot("paywall", after: 1.5)
    }

    /// The pages that are filled in: a custom exercise, a program exercise, the name, a dish by hand, the public profile.
    @MainActor
    func testForms() {
        let app = launch()
        tap("tab-workout", in: app, scrolls: 0, wait: 20)
        tap("workout-tab-programs", in: app)
        tap("program-card-Upper*", in: app)
        tap("routine-day-*", in: app)
        if tap("routine-exercise-0", in: app, scrolls: 1) { shot("program-exercise", after: 1); app.swipeDown(velocity: .fast) }
        app.terminate()
        let second = launch()
        tap("tab-workout", in: second, scrolls: 0, wait: 20)
        tap("workout-menu", in: second)
        second.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'exercise library' OR label CONTAINS[c] 'kütüphane'")).firstMatch.tap()
        if tap("library-add-custom", in: second, scrolls: 0) { shot("custom-exercise", after: 1) }
        second.terminate()
        let third = launch()
        tap("tab-profile", in: third, scrolls: 0, wait: 20)
        tap("profile-settings", in: third)
        if tap("profile-edit", in: third) { shot("profile-edit", after: 1); back(third) }
        back(third)
        if tap("social-join", in: third) { shot("social-form", after: 1) }
    }
}
