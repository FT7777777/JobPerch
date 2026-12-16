import XCTest
@testable import ScoutCore

final class BrowserTrackerRulesTests: XCTestCase {
    func testRulesLimitScope() throws {
        let data = Data(applicationBrowserTrackerRulesJSON().utf8)
        let rules = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertEqual(rules.count, 6)
        for rule in rules {
            let trigger = try XCTUnwrap(rule["trigger"] as? [String: Any])
            XCTAssertEqual(trigger["load-type"] as? [String], ["third-party"])
            let types = try XCTUnwrap(trigger["resource-type"] as? [String])
            XCTAssertFalse(types.contains("document"))
            XCTAssertEqual((rule["action"] as? [String: String])?["type"], "block")
        }
    }

    func testTrackerHostBoundaries() throws {
        let rules = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(applicationBrowserTrackerRulesJSON().utf8)) as? [[String: Any]])
        let trigger = try XCTUnwrap(rules.first?["trigger"] as? [String: Any])
        let regex = try NSRegularExpression(pattern: try XCTUnwrap(trigger["url-filter"] as? String))
        func matches(_ text: String) -> Bool {
            regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        }
        XCTAssertTrue(matches("https://ads.doubleclick.net/path"))
        XCTAssertTrue(matches("https://doubleclick.net?x=1"))
        XCTAssertFalse(matches("https://doubleclick.net.example.com/"))
        XCTAssertFalse(matches("https://example.com/path/doubleclick.net"))
        XCTAssertFalse(matches("https://example.com?x=.doubleclick.net/"))
    }

    func testPreferenceDefaultsOffAndPersists() throws {
        var settings = Settings()
        XCTAssertFalse(settings.browserBlockTrackers)
        settings.browserBlockTrackers = true
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertTrue(restored.browserBlockTrackers)
    }
}
