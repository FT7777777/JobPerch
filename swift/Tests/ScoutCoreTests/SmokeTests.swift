import XCTest
@testable import ScoutCore

final class SmokeTests: XCTestCase {
    func testVersion() { XCTAssertFalse(AppInfo.version.isEmpty) }
}
