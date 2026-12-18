import XCTest
@testable import ScoutCore

final class BrowserHistoryTests: XCTestCase {
    func testExactClipboardAddressFlagsPrivateLinkComponents() throws {
        let ordinary = try XCTUnwrap(URL(string: "https://example.org/jobs"))
        XCTAssertEqual(browserExactAddressCopyPlan(ordinary),
                       BrowserAddressCopyPlan(address: ordinary.absoluteString, requiresConfirmation: false))
        for value in ["https://example.org/jobs?token=secret", "https://example.org/jobs#application",
                      "https://example.org/signin", "https://example.org/account"] {
            let address = try XCTUnwrap(URL(string: value))
            XCTAssertEqual(browserExactAddressCopyPlan(address),
                           BrowserAddressCopyPlan(address: address.absoluteString, requiresConfirmation: true))
        }
        let insecure = try XCTUnwrap(URL(string: "http://example.org/jobs"))
        XCTAssertNil(browserExactAddressCopyPlan(insecure))
    }

    func testGroupedHistoryKeepsNewestSafeCanonicalEntryPerAddress() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let newest = BrowserHistoryEntry(url: "https://example.com/jobs", visited: now)
        let older = BrowserHistoryEntry(url: newest.url, visited: now.addingTimeInterval(-172_800))
        let token = BrowserHistoryEntry(url: "https://example.com/jobs?token=secret", visited: now)
        let credentials = BrowserHistoryEntry(url: "https://example.com/signin", visited: now)
        let next = BrowserHistoryEntry(url: "https://other.example.com/careers", visited: now.addingTimeInterval(-60))
        let groups = groupedBrowserHistory([older, token, next, newest, credentials], query: "", now: now)
        XCTAssertEqual(groups.flatMap(\.entries), [newest, next])
    }

    func testSessionSearchUsesOnlyTitleAndHost() throws {
        let address = try XCTUnwrap(URL(string: "https://jobs.example.org/private-path?token=secret#private-fragment"))
        let insecure = try XCTUnwrap(URL(string: "http://jobs.example.org/"))
        XCTAssertTrue(browserSessionPageMatches("resume EXAMPLE", title: "Résumé and experience", address: address))
        XCTAssertTrue(browserSessionPageMatches("    ", title: nil, address: address))
        XCTAssertTrue(browserSessionPageMatches("jobs.example", title: nil, address: address))
        XCTAssertFalse(browserSessionPageMatches("resume unrelated", title: "Résumé", address: address))
        for hidden in ["private-path", "token", "secret", "private-fragment"] {
            XCTAssertFalse(browserSessionPageMatches(hidden, title: "Application", address: address))
        }
        XCTAssertFalse(browserSessionPageMatches("", title: "Application", address: insecure))
    }

    func testLiveSessionTitlesUseSafeReadableFallbacks() throws {
        let page = try XCTUnwrap(URL(string: "https://example.org/jobs?token=secret"))
        let unsupported = try XCTUnwrap(URL(string: "http://example.org/secret"))
        XCTAssertEqual(browserSessionPageTitle("  Job   application\nform ", address: page, fallback: "Page"),
                       "Job application form")
        XCTAssertEqual(browserSessionPageTitle("  ", address: page, fallback: "Page"), "example.org")
        XCTAssertEqual(browserSessionPageTitle(nil, address: unsupported, fallback: "Page"), "Page")
        XCTAssertEqual(browserSessionPageTitle(nil, address: nil, fallback: "Page"), "Page")
        XCTAssertEqual(browserSessionPageTitle(String(repeating: "a", count: 200), address: page, fallback: "Page").count, 160)
    }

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
        XCTAssertTrue(settings.useApplicationBrowser)
        settings.rememberBrowserSessions = false
        settings.rememberBrowserHistory = false
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertFalse(restored.rememberBrowserSessions)
        XCTAssertFalse(restored.rememberBrowserHistory)
    }
}
