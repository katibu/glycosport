import XCTest

/// Apple's accessibility audit on each screen, with the same demo data as the screenshots.
/// Prints every issue as "AUDIT <screen> | <type> | <element> | <description>" and does not fail.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    private let app = XCUIApplication()

    func testAccessibilityAudit() throws {
        app.launchArguments = ["-demoConnected", "-demoReading", "-demoImport", "-app.language", "ca"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Glucosa del sensor")).firstMatch.waitForExistence(timeout: 10))
        audit("Ara")
        app.swipeUp()
        audit("Ara (avall)")
        app.buttons["Sessions"].tap()
        audit("Sessions")
        app.staticTexts["Tirada llarga a Collserola"].firstMatch.tap()
        audit("Sessió")
        app.swipeUp(); app.swipeUp()
        audit("Sessió (gràfiques)")
        app.buttons["Ajustos"].tap()
        audit("Ajustos")
    }

    private func audit(_ screen: String) {
        sleep(1)
        try? app.performAccessibilityAudit { issue in
            let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)'" } ?? "-"
            print("AUDIT \(screen) | \(issue.auditType.rawValue) | \(element) | \(issue.compactDescription)")
            return true   // collect, don't fail
        }
    }
}
