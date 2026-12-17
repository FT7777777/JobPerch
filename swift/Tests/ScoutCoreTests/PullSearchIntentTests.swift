import XCTest
@testable import ScoutCore

final class PullSearchIntentTests: XCTestCase {
    func testShortPullDoesNotSearch() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true)
        XCTAssertEqual(pull.update(vertical: 20, horizontal: 0), 0)
        XCTAssertGreaterThan(pull.update(vertical: 60, horizontal: 0), 0)
        XCTAssertLessThan(pull.update(vertical: 100, horizontal: 0), 1)
        XCTAssertFalse(pull.release())
    }

    func testLongPullSearchesOnlyOnceOnRelease() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true)
        XCTAssertLessThan(pull.update(vertical: 319, horizontal: 0), 1)
        XCTAssertEqual(pull.update(vertical: 1, horizontal: 0), 1)
        XCTAssertTrue(pull.release())
        XCTAssertFalse(pull.release())
    }

    func testCannotArmWhenGestureBeginsAwayFromTop() {
        var pull = PullSearchIntent()
        pull.begin(atTop: false)
        XCTAssertEqual(pull.update(vertical: 500, horizontal: 0), 0)
        XCTAssertFalse(pull.release())
    }

    func testReversalAndHorizontalCancellation() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true)
        XCTAssertEqual(pull.update(vertical: 350, horizontal: 0), 1)
        XCTAssertLessThan(pull.update(vertical: -10, horizontal: 0), 1)
        XCTAssertFalse(pull.release())
        pull.begin(atTop: true)
        _ = pull.update(vertical: 350, horizontal: 0)
        XCTAssertEqual(pull.update(vertical: 1, horizontal: 50), 0)
        XCTAssertFalse(pull.release())
    }

    func testCancelledGestureCannotSearch() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true)
        _ = pull.update(vertical: 350, horizontal: 0)
        pull.cancel()
        XCTAssertFalse(pull.release())
    }
}
