import XCTest
@testable import ScoutCore

final class BrowserPageZoomTests: XCTestCase {
    func testBoundsAndInvalidValues() {
        XCTAssertEqual(browserPageZoom(0.1), 0.5)
        XCTAssertEqual(browserPageZoom(3), 2)
        XCTAssertEqual(browserPageZoom(.nan), 1)
        XCTAssertEqual(browserPageZoom(.infinity), 1)
    }

    func testPresetSteps() {
        XCTAssertEqual(browserNextPageZoom(1, direction: 1), 1.1)
        XCTAssertEqual(browserNextPageZoom(1, direction: -1), 0.9)
        XCTAssertEqual(browserNextPageZoom(1.2, direction: 1), 1.25)
        XCTAssertEqual(browserNextPageZoom(2, direction: 1), 2)
        XCTAssertEqual(browserNextPageZoom(0.5, direction: -1), 0.5)
    }
}
