import XCTest
@testable import ScoutCore

final class BrowserHistorySearchTests: XCTestCase {
    func testGroupingAndPeriods() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let today = BrowserHistoryEntry(url: "https://careers.example.com/today", visited: now)
        let older = BrowserHistoryEntry(url: "https://careers.example.com/older", visited: now.addingTimeInterval(-8 * 86_400))
        let expired = BrowserHistoryEntry(url: "https://careers.example.com/expired", visited: now.addingTimeInterval(-91 * 86_400))
        let entries = [older, expired, today]
        let all = groupedBrowserHistory(entries, query: "", now: now, calendar: calendar)
        XCTAssertEqual(all.flatMap(\.entries), [today, older])
        XCTAssertEqual(groupedBrowserHistory(entries, query: "", period: .week, now: now, calendar: calendar).flatMap(\.entries), [today])
        XCTAssertEqual(groupedBrowserHistory(entries, query: "older", period: .month, now: now, calendar: calendar).flatMap(\.entries), [older])
    }

    func testSearchRejectsUnsafeLegacyRowsEvenWithoutTerms() {
        let now = Date()
        let good = BrowserHistoryEntry(url: "https://example.com/jobs", visited: now)
        let bad = ["http://example.com/jobs", "https://example.com/login", "https://example.com/jobs?token=secret"].map {
            BrowserHistoryEntry(url: $0, visited: now)
        }
        XCTAssertEqual(matchingBrowserHistory(bad + [good], query: ""), [good])
        XCTAssertEqual(matchingBrowserHistory(bad + [good], query: "secret"), [])
    }

    func testSearchByDomainAndPath() {
        let now = Date()
        let a = BrowserHistoryEntry(url: "https://careers.example.org/jobs/support", visited: now)
        let b = BrowserHistoryEntry(url: "https://other.example.org/jobs/claims", visited: now)
        XCTAssertEqual(matchingBrowserHistory([a, b], query: "CAREERS support"), [a])
        XCTAssertEqual(matchingBrowserHistory([a, b], query: "jobs"), [a, b])
        XCTAssertEqual(matchingBrowserHistory([a, b], query: "missing"), [])
        let accented = BrowserHistoryEntry(url: "https://careers.example.org/jobs/r%C3%A9sum%C3%A9", visited: now)
        XCTAssertEqual(matchingBrowserHistory([a, b, accented], query: "resume careers"), [accented])
        XCTAssertEqual(matchingBrowserHistory([a, b], query: "  "), [a, b])
    }
}
