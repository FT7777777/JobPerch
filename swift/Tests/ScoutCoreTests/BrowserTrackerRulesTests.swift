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

    func testPreferenceDefaultsOffAndPersists() throws {
        var settings = Settings()
        XCTAssertFalse(settings.browserBlockTrackers)
        settings.browserBlockTrackers = true
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertTrue(restored.browserBlockTrackers)
    }
}
