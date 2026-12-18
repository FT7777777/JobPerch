import XCTest
@testable import ScoutCore

final class AppLaunchModeTests: XCTestCase {
    func testUsualAppAndSingleModesAreUnchanged() {
        XCTAssertEqual(AppLaunchMode(arguments: []), .interactive)
        XCTAssertEqual(AppLaunchMode(arguments: ["--source", "jobs"]), .interactive)
        XCTAssertEqual(AppLaunchMode(arguments: ["--self-test"]), .selfTest)
        XCTAssertEqual(AppLaunchMode(arguments: ["--ui-test"]), .windowTest)
        XCTAssertEqual(AppLaunchMode(arguments: ["--auto-search"]), .automaticSearch)
    }

    func testConflictingModesCannotStartARealSearchOrWindow() {
        let flags = ["--self-test", "--ui-test", "--auto-search"]
        for left in flags {
            for right in flags where right != left {
                XCTAssertEqual(AppLaunchMode(arguments: [left, right]), .conflictingModes)
            }
        }
        XCTAssertEqual(AppLaunchMode(arguments: flags), .conflictingModes)
    }

    func testRepeatAndSubstringDoNotSelectAnExtraMode() {
        XCTAssertEqual(AppLaunchMode(arguments: ["--ui-test", "--ui-test"]), .windowTest)
        XCTAssertEqual(AppLaunchMode(arguments: ["--auto-search=off"]), .interactive)
    }
}
