import XCTest
@testable import ScoutCore

final class PullSearchIntentTests: XCTestCase {
    func testSensitivityOptionsAndOff() {
        func refreshes(_ sensitivity: PullSearchSensitivity, delta: Double) -> Bool {
            var pull = PullSearchIntent(sensitivity: sensitivity)
            pull.begin(atTop: true, timestamp: 0)
            for i in 1...6 { _ = pull.update(vertical: delta, horizontal: 0, timestamp: Double(i) * 0.1) }
            return pull.release()
        }
        XCTAssertFalse(refreshes(.off, delta: 1000))
        XCTAssertTrue(refreshes(.standard, delta: 70))
        XCTAssertFalse(refreshes(.deliberate, delta: 70))
        XCTAssertTrue(refreshes(.deliberate, delta: 100))
        XCTAssertFalse(refreshes(.extraFirm, delta: 100))
        XCTAssertTrue(refreshes(.extraFirm, delta: 130))
    }

    func testGesturePreferencesPersistAndDefaultToDeliberate() throws {
        let legacy = try JSONDecoder().decode(Settings.self, from: Data("{}".utf8))
        XCTAssertEqual(legacy.pullSearchSensitivity, .deliberate)
        XCTAssertTrue(legacy.autoHidePageHeader)
        var settings = Settings()
        settings.pullSearchSensitivity = .off
        settings.autoHidePageHeader = false
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(restored.pullSearchSensitivity, .off)
        XCTAssertFalse(restored.autoHidePageHeader)
    }

    func testShortPullDoesNotSearch() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        XCTAssertEqual(pull.update(vertical: 100, horizontal: 0, timestamp: 0.1), 0)
        XCTAssertGreaterThan(pull.update(vertical: 30, horizontal: 0, timestamp: 0.2), 0)
        XCTAssertLessThan(pull.update(vertical: 190, horizontal: 0, timestamp: 0.4), 1)
        XCTAssertFalse(pull.release())
    }

    func testDeliberatePullSearchesOnlyOnceOnRelease() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...4 {
            XCTAssertLessThan(pull.update(vertical: 125, horizontal: 0, timestamp: Double(i) * 0.1), 1)
        }
        XCTAssertEqual(pull.update(vertical: 20, horizontal: 0, timestamp: 0.5), 1)
        XCTAssertTrue(pull.release())
        XCTAssertFalse(pull.release())
    }

    func testFastFlickCannotSearch() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...4 {
            XCTAssertLessThan(pull.update(vertical: 150, horizontal: 0, timestamp: Double(i) * 0.02), 1)
        }
        XCTAssertFalse(pull.release())
        pull.begin(atTop: true, timestamp: 0)
        XCTAssertLessThan(pull.update(vertical: 1000, horizontal: 0, timestamp: 0.5), 1)
        XCTAssertFalse(pull.release())
    }

    func testCannotArmWhenGestureBeginsAwayFromTop() {
        var pull = PullSearchIntent()
        pull.begin(atTop: false, timestamp: 0)
        XCTAssertEqual(pull.update(vertical: 800, horizontal: 0, timestamp: 0.5), 0)
        XCTAssertFalse(pull.release())
    }

    func testScrollIntoListCannotBecomePull() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        XCTAssertEqual(pull.update(vertical: -10, horizontal: 0, timestamp: 0.1), 0)
        for i in 1...5 {
            XCTAssertEqual(pull.update(vertical: 200, horizontal: 0, timestamp: Double(i) * 0.1), 0)
        }
        XCTAssertFalse(pull.release())
    }

    func testReversalAndHorizontalCancellation() {
        var pull = PullSearchIntent()
        func arm() {
            pull.begin(atTop: true, timestamp: 0)
            for i in 1...4 { _ = pull.update(vertical: 140, horizontal: 0, timestamp: Double(i) * 0.1) }
        }
        arm()
        XCTAssertLessThan(pull.update(vertical: -10, horizontal: 0, timestamp: 0.5), 1)
        XCTAssertFalse(pull.release())
        arm()
        XCTAssertEqual(pull.update(vertical: 1, horizontal: 50, timestamp: 0.5), 0)
        XCTAssertFalse(pull.release())
    }

    func testCancelledGestureCannotSearch() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...4 { _ = pull.update(vertical: 140, horizontal: 0, timestamp: Double(i) * 0.1) }
        pull.cancel()
        XCTAssertFalse(pull.release())
    }
}
