import XCTest
@testable import ScoutCore

final class BrowserHistorySearchTests: XCTestCase {
    func testSearchByDomainAndPath() {
        let now = Date()
        let a = BrowserHistoryEntry(url: "https://careers.example.org/jobs/support", visited: now)
        let b = BrowserHistoryEntry(url: "https://other.example.org/jobs/claims", visited: now)
        XCTAssertEqual(matchingBrowserHistory([a, b], query: "CAREERS support"), [a])
        XCTAssertEqual(matchingBrowserHistory([a, b], query: "jobs"), [a, b])
        XCTAssertEqual(matchingBrowserHistory([a, b], query: "missing"), [])
        XCTAssertEqual(matchingBrowserHistory([a, b], query: "  "), [a, b])
    }
}
