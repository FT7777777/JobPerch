import XCTest
@testable import ScoutCore

final class PullSearchIntentTests: XCTestCase {
    func testPullSearchNormalizesNaturalScrollDirection() {
        let natural = PullSearchScrollDelta(vertical: 42, horizontal: -9, invertedFromDevice: true)
        XCTAssertEqual(natural.vertical, -42)
        XCTAssertEqual(natural.horizontal, 9)

        let conventional = PullSearchScrollDelta(vertical: 42, horizontal: -9, invertedFromDevice: false)
        XCTAssertEqual(conventional.vertical, 42)
        XCTAssertEqual(conventional.horizontal, -9)
    }

    func testSensitivityOptionsAndOff() {
        func refreshes(_ sensitivity: PullSearchSensitivity, delta: Double) -> Bool {
            var pull = PullSearchIntent(sensitivity: sensitivity)
            pull.begin(atTop: true, timestamp: 0)
            for i in 1...12 { _ = pull.update(vertical: delta, horizontal: 0, timestamp: Double(i) * 0.11) }
            return pull.release()
        }
        XCTAssertFalse(refreshes(.off, delta: 1000))
        XCTAssertTrue(refreshes(.standard, delta: 60))
        XCTAssertFalse(refreshes(.deliberate, delta: 20))
        XCTAssertTrue(refreshes(.deliberate, delta: 60))
        XCTAssertTrue(refreshes(.deliberate, delta: 90))
        XCTAssertFalse(refreshes(.extraFirm, delta: 90))
        XCTAssertTrue(refreshes(.extraFirm, delta: 120))
    }

    func testFormerDefaultPullIsNotEnough() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...6 {
            XCTAssertLessThan(pull.update(vertical: 60, horizontal: 0, timestamp: Double(i) * 0.10), 1)
        }
        XCTAssertFalse(pull.release())
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...5 { _ = pull.update(vertical: 110, horizontal: 0, timestamp: Double(i) * 0.10) }
        XCTAssertTrue(pull.release())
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
        XCTAssertEqual(pull.update(vertical: 40, horizontal: 0, timestamp: 0.1), 0)
        XCTAssertEqual(pull.update(vertical: 10, horizontal: 0, timestamp: 0.2), 0)
        XCTAssertGreaterThan(pull.update(vertical: 50, horizontal: 0, timestamp: 0.3), 0)
        XCTAssertLessThan(pull.update(vertical: 100, horizontal: 0, timestamp: 0.4), 1)
        XCTAssertFalse(pull.release())
    }

    func testDeliberatePullSearchesOnlyOnceOnRelease() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...5 {
            XCTAssertLessThan(pull.update(vertical: 95, horizontal: 0, timestamp: Double(i) * 0.08), 1)
        }
        XCTAssertEqual(pull.update(vertical: 60, horizontal: 0, timestamp: 0.48), 1)
        XCTAssertTrue(pull.release())
        XCTAssertFalse(pull.release())
    }

    func testFirmerDefaultPullWithFeedback() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        XCTAssertGreaterThan(pull.update(vertical: 100, horizontal: 0, timestamp: 0.05), 0)
        _ = pull.update(vertical: 110, horizontal: 0, timestamp: 0.12)
        _ = pull.update(vertical: 110, horizontal: 0, timestamp: 0.19)
        XCTAssertLessThan(pull.update(vertical: 110, horizontal: 0, timestamp: 0.26), 1)
        XCTAssertLessThan(pull.update(vertical: 110, horizontal: 0, timestamp: 0.33), 1)
        XCTAssertEqual(pull.update(vertical: 70, horizontal: 0, timestamp: 0.40), 1)
        XCTAssertTrue(pull.release())
    }

    func testShorterStandardGestureAndFastFlick() {
        var pull = PullSearchIntent(sensitivity: .standard)
        for interval in [0.03, 0.11] {
            pull.begin(atTop: true, timestamp: 0)
            for i in 1...4 {
                _ = pull.update(vertical: 110, horizontal: 0, timestamp: Double(i) * interval)
            }
            XCTAssertEqual(pull.release(), interval == 0.11)
        }
    }

    func testFastFlickCannotSearchEvenAfterIdleEvent() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...8 {
            XCTAssertLessThan(pull.update(vertical: 150, horizontal: 0, timestamp: Double(i) * 0.02), 1)
        }
        XCTAssertLessThan(pull.update(vertical: 0, horizontal: 0, timestamp: 0.8), 1)
        XCTAssertFalse(pull.release())
        pull.begin(atTop: true, timestamp: 0)
        XCTAssertLessThan(pull.update(vertical: 1500, horizontal: 0, timestamp: 0.8), 1)
        XCTAssertFalse(pull.release())
    }

    func testPausedGestureAndLargeDeltasCannotTriggerSearch() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...7 { _ = pull.update(vertical: 140, horizontal: 0, timestamp: Double(i) * 0.1) }
        XCTAssertEqual(pull.update(vertical: 150, horizontal: 0, timestamp: 1.2), 0)
        XCTAssertFalse(pull.release())
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...6 { _ = pull.update(vertical: 10000, horizontal: 0, timestamp: Double(i) * 0.15) }
        XCTAssertFalse(pull.release())
    }

    func testCannotArmWhenGestureBeginsAwayFromTop() {
        var pull = PullSearchIntent()
        pull.begin(atTop: false, timestamp: 0)
        XCTAssertEqual(pull.update(vertical: 1200, horizontal: 0, timestamp: 0.8), 0)
        XCTAssertFalse(pull.release())
    }

    func testScrollIntoListCannotBecomePull() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        XCTAssertEqual(pull.update(vertical: -10, horizontal: 0, timestamp: 0.1), 0)
        for i in 1...8 {
            XCTAssertEqual(pull.update(vertical: 200, horizontal: 0, timestamp: Double(i) * 0.1), 0)
        }
        XCTAssertFalse(pull.release())
    }

    func testReversalAndHorizontalCancellation() {
        var pull = PullSearchIntent()
        func arm() {
            pull.begin(atTop: true, timestamp: 0)
            for i in 1...9 { _ = pull.update(vertical: 140, horizontal: 0, timestamp: Double(i) * 0.1) }
        }
        arm()
        XCTAssertLessThan(pull.update(vertical: -10, horizontal: 0, timestamp: 1.0), 1)
        XCTAssertFalse(pull.release())
        arm()
        XCTAssertEqual(pull.update(vertical: 1, horizontal: 50, timestamp: 0.9), 0)
        XCTAssertFalse(pull.release())
    }

    func testSteepDiagonalPullsBothWaysAndRejectsSidewaysMotion() {
        for horizontal in [-120.0, 120.0] {
            var pull = PullSearchIntent()
            pull.begin(atTop: true, timestamp: 0)
            for i in 1...6 { _ = pull.update(vertical: 12, horizontal: horizontal, timestamp: Double(i) * 0.1) }
            XCTAssertFalse(pull.release())
            pull.begin(atTop: true, timestamp: 0)
            for i in 1...9 { _ = pull.update(vertical: 12, horizontal: horizontal, timestamp: Double(i) * 0.1) }
            XCTAssertTrue(pull.release())
        }
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...8 { _ = pull.update(vertical: 0, horizontal: 120, timestamp: Double(i) * 0.1) }
        XCTAssertFalse(pull.release())
    }

    func testQuickLightPullAndOutOfOrderSamples() {
        var pull = PullSearchIntent(sensitivity: .standard)
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...4 { _ = pull.update(vertical: 65, horizontal: 0, timestamp: Double(i) * 0.07) }
        XCTAssertTrue(pull.release())
        pull.begin(atTop: true, timestamp: 0)
        _ = pull.update(vertical: 120, horizontal: 0, timestamp: 0.1)
        XCTAssertEqual(pull.update(vertical: 120, horizontal: 0, timestamp: 0.09), 0)
        XCTAssertFalse(pull.release())
    }

    func testDiagonalPullSurvivesIntermediateSidewaysSample() {
        for direction in [-1.0, 1.0] {
            var pull = PullSearchIntent()
            pull.begin(atTop: true, timestamp: 0)
            _ = pull.update(vertical: 15, horizontal: 90 * direction, timestamp: 0.05)
            let before = pull.update(vertical: 15, horizontal: 90 * direction, timestamp: 0.10)
            XCTAssertEqual(pull.update(vertical: 0, horizontal: 70 * direction, timestamp: 0.15), before)
            _ = pull.update(vertical: 15, horizontal: 90 * direction, timestamp: 0.20)
            _ = pull.update(vertical: 15, horizontal: 90 * direction, timestamp: 0.30)
            _ = pull.update(vertical: 15, horizontal: 90 * direction, timestamp: 0.40)
            _ = pull.update(vertical: 40, horizontal: 90 * direction, timestamp: 0.50)
            XCTAssertTrue(pull.release())
        }
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        _ = pull.update(vertical: 10, horizontal: 80, timestamp: 0.05)
        XCTAssertEqual(pull.update(vertical: 0, horizontal: 80, timestamp: 0.40), 0)
        XCTAssertFalse(pull.release())
    }

    func testLightPullWithInitialSidewaysWobble() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        XCTAssertEqual(pull.update(vertical: 0, horizontal: 8, timestamp: 0.01), 0)
        for i in 1...8 {
            _ = pull.update(vertical: 70, horizontal: 0, timestamp: Double(i) * 0.065)
        }
        XCTAssertTrue(pull.release())
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...3 {
            _ = pull.update(vertical: 0, horizontal: 6, timestamp: Double(i) * 0.02)
        }
        XCTAssertFalse(pull.active)
        XCTAssertFalse(pull.release())
    }

    func testOutOfOrderIdleEventCancelsPull() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        _ = pull.update(vertical: 70, horizontal: 0, timestamp: 0.1)
        _ = pull.update(vertical: 0, horizontal: 0, timestamp: 0.2)
        XCTAssertEqual(pull.update(vertical: 70, horizontal: 0, timestamp: 0.15), 0)
        XCTAssertFalse(pull.active)
    }

    func testFirmerPullAndStaleRelease() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...4 {
            _ = pull.update(vertical: 70, horizontal: 0, timestamp: Double(i) * 0.1)
        }
        XCTAssertFalse(pull.release(timestamp: 0.41))
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...5 {
            _ = pull.update(vertical: 110, horizontal: 0, timestamp: Double(i) * 0.1)
        }
        XCTAssertFalse(pull.release(timestamp: 1.0))
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...5 {
            _ = pull.update(vertical: 110, horizontal: 0, timestamp: Double(i) * 0.1)
        }
        XCTAssertTrue(pull.release(timestamp: 0.55))
    }

    func testArmedPullToleratesSmallSidewaysWobble() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...5 { _ = pull.update(vertical: 110, horizontal: 0, timestamp: Double(i) * 0.1) }
        XCTAssertEqual(pull.update(vertical: 0, horizontal: 7, timestamp: 0.52), 1)
        XCTAssertTrue(pull.release(timestamp: 0.55))
    }

    func testCancelledGestureCannotSearch() {
        var pull = PullSearchIntent()
        pull.begin(atTop: true, timestamp: 0)
        for i in 1...9 { _ = pull.update(vertical: 140, horizontal: 0, timestamp: Double(i) * 0.1) }
        pull.cancel()
        XCTAssertFalse(pull.release())
    }
}
