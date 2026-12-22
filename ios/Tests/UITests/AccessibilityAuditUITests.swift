import XCTest

/// Automated accessibility audits on the critical screens (P097) plus the core workout flow at the largest
/// accessibility text size. Audits skip `.dynamicType`/`.textClipped`: SwiftUI charts and system bars report
/// false positives there (documented in docs/ERISILEBILIRLIK.md); the large-text flow test covers clipping instead.
final class AccessibilityAuditUITests: XCTestCase {
    private static let auditTypes: XCUIAccessibilityAuditType = [
        .contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .trait,
    ]

    @MainActor
    private func launch(largeText: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-fake-auth", "-uitest-onboarded", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    @MainActor
    private func select(_ tab: String, in app: XCUIApplication) {
        let button = app.buttons["tab-\(tab)"]
        XCTAssertTrue(button.waitForExistence(timeout: 15), app.debugDescription)
        button.tap()
    }

    /// Names the element in the log; the audit's own message only says what kind of problem it found.
    @MainActor
    private func audit(_ app: XCUIApplication, on screen: String) throws {
        try app.performAccessibilityAudit(for: Self.auditTypes) { issue in
            let element = issue.element.map { "'\($0.label)' id '\($0.identifier)' \($0.frame)" } ?? "no element"
            print("AUDIT \(screen): \(issue.compactDescription) \(element)")
            return false
        }
    }

    @MainActor
    func testCriticalTabsPassAudit() throws {
        let app = launch()
        for tab in ["nutrition", "workout", "analysis", "coach", "profile"] {
            select(tab, in: app)
            try audit(app, on: tab)
        }
    }

    @MainActor
    func testActiveWorkoutPassesAudit() throws {
        let app = launch()
        startWorkoutWithExercise(app)
        try audit(app, on: "live workout")
    }

    /// Start → complete a set → finish, at the largest accessibility size (the set row switches to a vertical layout).
    @MainActor
    func testWorkoutFlowAtLargestTextSize() throws {
        let app = launch(largeText: true)
        startWorkoutWithExercise(app)
        let complete = app.buttons["set-complete-0"]
        XCTAssertTrue(complete.waitForExistence(timeout: 10), app.debugDescription)
        complete.tap()
        let later = app.buttons["rest-primer-later"]
        if later.waitForExistence(timeout: 5) { later.tap() }
        XCTAssertTrue(app.buttons["Undo complete"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["workout-finish"].exists)
    }

    @MainActor
    private func startWorkoutWithExercise(_ app: XCUIApplication) {
        select("workout", in: app)
        // No program yet: "Create" opens the choices; the quick workout needs no program.
        // The Workout tab loads slowly on CI (Debug build), so wait for the button before tapping.
        let create = app.buttons["workout-create"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 45), app.debugDescription)
        create.tap()
        app.buttons["create-quick-workout"].firstMatch.tap()
        XCTAssertTrue(app.buttons["workout-add-exercise"].waitForExistence(timeout: 10), app.debugDescription)
        app.buttons["Add exercise"].firstMatch.tap()
        let firstRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'library-row-'")).firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 15), app.debugDescription)
        firstRow.tap()
        let addButton = app.buttons["library-add-button"]
        if addButton.waitForExistence(timeout: 3) { addButton.tap() }
        XCTAssertTrue(app.buttons["set-complete-0"].waitForExistence(timeout: 10), app.debugDescription)
    }
}
