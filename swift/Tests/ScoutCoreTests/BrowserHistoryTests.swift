import XCTest
@testable import ScoutCore

final class BrowserHistoryTests: XCTestCase {
    func testSanitizedAddresses() {
        XCTAssertEqual(browserHistoryAddress(URL(string: "https://careers.example.com/jobs/42?token=abc#form")!),
                       "https://careers.example.com/jobs/42")
        for link in ["https://example.com/oauth/callback?code=123", "https://example.com/login",
                     "https://example.com/account", "http://example.com/jobs", "https://127.0.0.1/"] {
            XCTAssertNil(browserHistoryAddress(URL(string: link)!), link)
        }
    }

    func testDeduplicationAndLimit() {
        let now = Date()
        let one = URL(string: "https://example.com/jobs/1")!
        let two = URL(string: "https://example.com/jobs/2")!
        var history = updatedBrowserHistory([], visit: one, now: now, limit: 2)
        history = updatedBrowserHistory(history, visit: two, now: now, limit: 2)
        history = updatedBrowserHistory(history, visit: one, now: now, limit: 2)
        XCTAssertEqual(history.map(\.url), [one.absoluteString, two.absoluteString])
        let three = URL(string: "https://example.com/jobs/3")!
        history = updatedBrowserHistory(history, visit: three, now: now, limit: 2)
        XCTAssertEqual(history.map(\.url), [three.absoluteString, one.absoluteString])
        history = updatedBrowserHistory(history, visit: two, now: now.addingTimeInterval(91 * 86_400), limit: 2)
        XCTAssertEqual(history.map(\.url), [two.absoluteString])
    }

    func testPrivacySettingsRoundTrip() throws {
        var settings = Settings()
        XCTAssertTrue(settings.rememberBrowserSessions)
        XCTAssertTrue(settings.rememberBrowserHistory)
        XCTAssertFalse(settings.useApplicationBrowser)
        settings.rememberBrowserSessions = false
        settings.rememberBrowserHistory = false
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertFalse(restored.rememberBrowserSessions)
        XCTAssertFalse(restored.rememberBrowserHistory)
    }
}
