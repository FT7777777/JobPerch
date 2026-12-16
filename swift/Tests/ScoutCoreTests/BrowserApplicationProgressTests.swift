import XCTest
@testable import ScoutCore

final class BrowserApplicationProgressTests: XCTestCase {
    func testRoundTrip() throws {
        let item = BrowserApplicationProgress(completed: [.reviewedJob, .preparedResume], notes: "Check schedule")
        let decoded = try JSONDecoder().decode(BrowserApplicationProgress.self, from: JSONEncoder().encode(item))
        XCTAssertEqual(decoded, item)
        XCTAssertEqual(BrowserApplicationStep.allCases.count, 6)
    }

    func testKeepsMostRecentEntries() {
        let now = Date()
        let older = BrowserApplicationProgress(updated: now.addingTimeInterval(-60))
        let newer = BrowserApplicationProgress(updated: now)
        let result = boundedBrowserApplicationProgress(["old": older, "new": newer], limit: 1)
        XCTAssertEqual(Set(result.keys), ["new"])
        XCTAssertTrue(boundedBrowserApplicationProgress(result, limit: 0).isEmpty)
    }
}
