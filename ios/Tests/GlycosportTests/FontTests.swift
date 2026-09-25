import UIKit
import XCTest
@testable import Glycosport

final class FontTests: XCTestCase {
    func testEveryBundledPlexFontIsRegistered() {
        for name in PlexFont.all {
            XCTAssertNotNil(UIFont(name: name, size: 17), "\(name) is missing from UIAppFonts or the bundle")
        }
    }
}
