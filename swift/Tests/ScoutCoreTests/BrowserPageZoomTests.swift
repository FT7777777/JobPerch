import XCTest
@testable import ScoutCore

final class BrowserPageZoomTests: XCTestCase {
    func testZoomLabelsUseRoundedAndClampedPercentages() {
        XCTAssertEqual(browserPageZoomLabel(0.67), "67%")
        XCTAssertEqual(browserPageZoomLabel(1.24999), "125%")
        XCTAssertEqual(browserPageZoomLabel(0.1), "50%")
        XCTAssertEqual(browserPageZoomLabel(5), "200%")
        XCTAssertEqual(browserPageZoomLabel(.nan), "100%")
    }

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
