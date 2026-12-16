import XCTest
@testable import ScoutCore

final class PageHeaderScrollIntentTests: XCTestCase {
    func testDeliberateDownAndUpGestures() {
        var intent = PageHeaderScrollIntent()
        XCTAssertNil(intent.update(vertical: -12, horizontal: 1))
        XCTAssertEqual(intent.update(vertical: -12, horizontal: 1), false)
        XCTAssertNil(intent.update(vertical: 8, horizontal: 0))
        XCTAssertEqual(intent.update(vertical: 16, horizontal: 0), true)
    }

    func testIgnoresJitterHorizontalAndReversals() {
        var intent = PageHeaderScrollIntent()
        XCTAssertNil(intent.update(vertical: -18, horizontal: 0))
        XCTAssertNil(intent.update(vertical: 12, horizontal: 0))
        XCTAssertNil(intent.update(vertical: 0.1, horizontal: 0))
        XCTAssertNil(intent.update(vertical: 20, horizontal: 40))
        XCTAssertNil(intent.update(vertical: -12, horizontal: 0))
        XCTAssertEqual(intent.update(vertical: -12, horizontal: 0), false)
        intent.reset()
        XCTAssertNil(intent.update(vertical: 12, horizontal: 0))
    }
}
