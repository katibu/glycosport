import XCTest

/// App Store screenshots, run by store/tools/ios-screenshots/make.sh with the demo data already in
/// the app's Documents. GLYCO_LANG picks the language, GLYCO_OUT the folder the PNGs go to.
@MainActor
final class ScreenshotTests: XCTestCase {
    private let app = XCUIApplication()
    private var language = "ca"
    private var out = ""

    private func t(_ ca: String, _ es: String, _ en: String) -> String {
        language == "ca" ? ca : (language == "es" ? es : en)
    }

    func testScreenshots() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        language = environment["GLYCO_LANG"] ?? "ca"
        out = environment["GLYCO_OUT"] ?? NSTemporaryDirectory()
        app.launchArguments = ["-demoConnected", "-demoReading", "-demoImport", "-app.language", language]
        app.launch()
        // The reading card is one element whose spoken label starts with its title.
        let now = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", t("Glucosa del sensor", "Glucosa del sensor", "Sensor glucose"))).firstMatch
        XCTAssertTrue(now.waitForExistence(timeout: 10))
        shot("1-now")

        scroll(toTop: app.staticTexts[t("Camí de la dada", "Camino del dato", "Data path")], at: 0.55)
        shot("2-chart")

        app.buttons[t("Sessions", "Sesiones", "Sessions")].tap()
        let run = app.staticTexts[t("Tirada llarga a Collserola", "Tirada larga en Collserola", "Long run in Collserola")]
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        shot("3-sessions")

        run.tap()
        scroll(toTop: app.staticTexts[t("Relació exercici–glucosa", "Relación ejercicio–glucosa", "Exercise–glucose relationship")], at: 0.17)
        shot("4-session")

        app.buttons[t("Ajustos", "Ajustes", "Settings")].tap()
        let picker = app.buttons.matching(NSPredicate(format: "label CONTAINS 'CareLink'")).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        XCTAssertTrue(app.buttons["Dexcom Share"].waitForExistence(timeout: 5))
        shot("5-sources")
    }

    /// Drags the page slowly until `element` starts at `fraction` of the screen height.
    private func scroll(toTop element: XCUIElement, at fraction: CGFloat) {
        // The window, not the app: on an open iPhone Duo the app's frame is still the outer display's.
        let pane = app.windows.firstMatch
        let height = pane.frame.height
        for _ in 0..<12 {
            let delta = element.exists && element.frame.minY > 0 ? element.frame.minY - height * fraction : height * 0.5
            if abs(delta) < 20 { break }
            let step = max(-height * 0.4, min(height * 0.4, delta))
            let start = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let end = start.withOffset(CGVector(dx: 0, dy: -step))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
        }
    }

    private func shot(_ name: String) {
        sleep(1)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(language)-\(name).png"))
        // An open iPhone Duo's inner display is out of XCUIScreen's reach: make.sh captures it while a marker file waits.
        if ProcessInfo.processInfo.environment["GLYCO_INNER"]?.isEmpty == false {
            let marker = URL(fileURLWithPath: out).appendingPathComponent("\(language)-\(name).wait")
            FileManager.default.createFile(atPath: marker.path, contents: nil)
            for _ in 0..<30 where FileManager.default.fileExists(atPath: marker.path) { sleep(1) }
        }
    }
}
