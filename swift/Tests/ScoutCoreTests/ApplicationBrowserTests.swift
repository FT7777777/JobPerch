import XCTest
@testable import ScoutCore

final class ApplicationBrowserTests: XCTestCase {
    func testDefaultsAndMigration() throws {
        XCTAssertEqual(Settings().openLinksWith, "safari")
        XCTAssertFalse(Settings().useApplicationBrowser)
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"openLinksWith":"default"}"#.utf8))
        XCTAssertEqual(old.openLinksWith, "safari")
        XCTAssertFalse(old.useApplicationBrowser)
        let chrome = try JSONDecoder().decode(Settings.self, from: Data(#"{"openLinksWith":"chrome"}"#.utf8))
        XCTAssertEqual(chrome.openLinksWith, "chrome")
    }

    func testExplicitChoicePersists() throws {
        var settings = Settings()
        settings.openLinksWith = "default"
        settings.useApplicationBrowser = true
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded.openLinksWith, "default")
        XCTAssertTrue(decoded.useApplicationBrowser)
    }

    func testNavigationRestrictions() throws {
        for link in ["https://careers.example.com/job", "https://login.example.org:443/"] {
            XCTAssertTrue(applicationBrowserURLAllowed(try XCTUnwrap(URL(string: link))))
        }
        for link in ["http://example.org", "file:///tmp/a", "https://example.org@evil.org",
                     "https://localhost/", "https://127.0.0.1/", "https://[::1]/",
                     "https://careers.internal/", "https://example.org:8443/"] {
            XCTAssertFalse(applicationBrowserURLAllowed(try XCTUnwrap(URL(string: link))), link)
        }
    }
}
