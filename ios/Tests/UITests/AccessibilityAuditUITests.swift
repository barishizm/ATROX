import XCTest

/// Automated accessibility audits on the critical screens (P097) plus the core workout flow at the largest
/// accessibility text size. Audits skip `.dynamicType`/`.textClipped`: SwiftUI charts and system bars report
/// false positives there (documented in docs/ERISILEBILIRLIK.md); the large-text flow test covers clipping instead.
final class AccessibilityAuditUITests: XCTestCase {
    private static let auditTypes: XCUIAccessibilityAuditType = [
        .contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .trait,
    ]

    @MainActor
    private func launch(largeText: Bool = false, light: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-fake-auth", "-uitest-onboarded", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchArguments += ["-settings.theme", light ? "light" : "dark"]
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

    /// Every issue with the element it is about; the audit's own failure stops at the first and names nothing.
    ///
    /// The audit also walks the tabs that are kept behind the one on screen, and in the simulator it calls white text on
    /// black a contrast failure now and then. So what is not on screen is left out, and a contrast issue is checked
    /// against the pixels: it counts when the text really is below 4.5 : 1. Text that is scrolling out under the tab bar's
    /// fade is not judged, nor the size of the muscles on the figure: every muscle also has a full-size row below it.
    @MainActor
    private func audit(_ app: XCUIApplication, on screen: String) throws -> [String] {
        var issues: [String] = []
        let tabBar = app.buttons["tab-nutrition"], map = app.descendants(matching: .any)["muscle-map"]
        let barTop = tabBar.exists ? tabBar.frame.minY : app.frame.maxY
        let figure = map.exists && map.isHittable ? map.frame : .null
        try app.performAccessibilityAudit(for: Self.auditTypes) { issue in
            guard let element = issue.element else {
                issues.append("\(screen): \(issue.compactDescription)")
                return true
            }
            guard element.exists, element.isHittable else { return true }
            if issue.auditType == .hitRegion, figure.contains(element.frame) { return true }
            var detail = ""
            if issue.auditType == .contrast {
                if element.frame.maxY > barTop { return true }
                // Text by text: in a picture of a whole row the title would vouch for everything beside it.
                let texts = element.staticTexts.allElementsBoundByIndex.filter { $0.exists && $0.isHittable && $0.frame.maxY <= barTop }
                let ratio = (texts.isEmpty ? [element] : texts).map { Self.contrast(in: $0.screenshot().image) }.min() ?? 0
                if ratio >= 4.5 { return true }
                detail = String(format: " %.1f : 1", ratio)
            }
            issues.append("\(screen): \(issue.compactDescription)\(detail) '\(element.label)' id '\(element.identifier)' \(element.frame)")
            return true
        }
        issues.forEach { print("AUDIT \($0)") }
        return issues
    }

    /// WCAG contrast between the lightest and the darkest pixel of a picture.
    private static func contrast(in image: UIImage) -> Double {
        guard let source = image.cgImage else { return 0 }
        let width = source.width, height = source.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return 0 }
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        let linear = (0...255).map { value -> Double in
            let part = Double(value) / 255
            return part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        var lightest = 0.0, darkest = 1.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let luminance = 0.2126 * linear[Int(pixels[index])] + 0.7152 * linear[Int(pixels[index + 1])] + 0.0722 * linear[Int(pixels[index + 2])]
            lightest = max(lightest, luminance)
            darkest = min(darkest, luminance)
        }
        return (lightest + 0.05) / (darkest + 0.05)
    }

    @MainActor
    func testLoggingTabsPassAudit() throws { try auditTabs(Self.logging, launch()) }

    @MainActor
    func testLoggingTabsPassAuditInLight() throws { try auditTabs(Self.logging, launch(light: true)) }

    @MainActor
    func testReadingTabsPassAudit() throws { try auditTabs(Self.reading, launch()) }

    @MainActor
    func testReadingTabsPassAuditInLight() throws { try auditTabs(Self.reading, launch(light: true)) }

    /// Every tab, in two tests: five pages in one take longer than a test may on a slow runner.
    private static let logging = ["nutrition", "workout"], reading = ["analysis", "coach", "profile"]

    @MainActor
    private func auditTabs(_ tabs: [String], _ app: XCUIApplication) throws {
        var issues: [String] = []
        for tab in tabs {
            select(tab, in: app)
            issues += try audit(app, on: tab)
        }
        XCTAssertEqual(issues, [])
    }

    @MainActor
    func testActiveWorkoutPassesAuditInLight() throws {
        let app = launch(light: true)
        startWorkoutWithExercise(app)
        XCTAssertEqual(try audit(app, on: "live workout, light"), [])
    }

    @MainActor
    func testActiveWorkoutPassesAudit() throws {
        let app = launch()
        startWorkoutWithExercise(app)
        XCTAssertEqual(try audit(app, on: "live workout"), [])
    }

    /// Start → complete a set → finish, at the largest accessibility size (the set row switches to a vertical layout).
    @MainActor
    func testWorkoutFlowAtLargestTextSize() throws {
        let app = launch(largeText: true)
        startWorkoutWithExercise(app)
        let complete = app.buttons["set-complete-0"]
        XCTAssertTrue(complete.waitForExistence(timeout: 10), app.debugDescription)
        complete.tap()
        app.enterSetNumbersIfAsked()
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
