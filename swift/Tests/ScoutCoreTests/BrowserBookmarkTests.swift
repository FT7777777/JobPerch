import XCTest
@testable import ScoutCore

final class BrowserBookmarkTests: XCTestCase {
    func testBookmarkSanitizesAndUpdates() throws {
        let url = try XCTUnwrap(URL(string: "https://careers.example.com/jobs?token=secret#form"))
        let first = try XCTUnwrap(updatedBrowserBookmarks([], url: url, name: "Careers"))
        XCTAssertEqual(first.first?.url, "https://careers.example.com/jobs")
        let updated = try XCTUnwrap(updatedBrowserBookmarks(first, url: url, name: "New label"))
        XCTAssertEqual(updated.count, 1)
        XCTAssertEqual(updated.first?.name, "New label")
        XCTAssertEqual(matchingBrowserBookmarks(updated, query: "new example"), updated)
        XCTAssertTrue(matchingBrowserBookmarks(updated, query: "secret").isEmpty)
    }

    func testSensitiveAndInsecureAddressesRejected() throws {
        for link in ["https://example.com/login", "https://example.com/oauth/callback", "http://example.com"] {
            XCTAssertNil(updatedBrowserBookmarks([], url: try XCTUnwrap(URL(string: link)), name: "Unsafe"))
        }
    }
}
