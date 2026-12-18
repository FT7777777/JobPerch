import XCTest
@testable import ScoutCore

final class BrowserBookmarkTests: XCTestCase {
    func testSuggestionUsesCanonicalPinnedNameRatherThanLegacyDuplicate() {
        let ordinary = BrowserBookmark(url: "https://example.com/jobs", name: "Old name")
        let pinned = BrowserBookmark(url: ordinary.url, name: "New name", pinned: true)
        XCTAssertTrue(browserAddressSuggestions(query: "old name", bookmarks: [ordinary, pinned], history: []).isEmpty)
        XCTAssertEqual(browserAddressSuggestions(query: "new name", bookmarks: [ordinary, pinned], history: []).first?.title, pinned.name)
    }

    func testUpdatesAndEditsPreservePinnedWinnerAndDiscardUnsafeDuplicates() throws {
        let ordinary = BrowserBookmark(url: "https://example.com/jobs", name: "Ordinary")
        let pinned = BrowserBookmark(url: ordinary.url, name: "Pinned", pinned: true)
        let unsafe = BrowserBookmark(url: "https://example.com/login", name: "Unsafe", pinned: true)
        let items = [ordinary, unsafe, pinned]
        let updated = try XCTUnwrap(updatedBrowserBookmarks(items, url: XCTUnwrap(URL(string: pinned.url)), name: "Updated"))
        XCTAssertEqual(updated, [BrowserBookmark(url: pinned.url, name: "Updated", pinned: true)])
        let edited = try XCTUnwrap(editedBrowserBookmark(items, id: pinned.id, name: "Edited"))
        XCTAssertEqual(edited, [BrowserBookmark(url: pinned.url, name: "Edited", pinned: true)])
        XCTAssertNil(editedBrowserBookmark(items, id: unsafe.id, name: "No"))
    }

    func testOnlySafeCanonicalBookmarksOpenAndPinnedDuplicatesWin() {
        let regular = BrowserBookmark(url: "https://example.com/jobs", name: "Ordinary")
        let pinned = BrowserBookmark(url: regular.url, name: "Pinned", pinned: true)
        let next = BrowserBookmark(url: "https://example.org/careers", name: "Next")
        let unsafe = [
            BrowserBookmark(url: "http://example.com", name: "Insecure"),
            BrowserBookmark(url: "https://example.com/login", name: "Sign-in"),
            BrowserBookmark(url: "https://example.com/jobs?token=secret", name: "Token"),
            BrowserBookmark(url: "https://example.com/jobs#form", name: "Fragment")
        ]
        XCTAssertEqual(openableBrowserBookmarks([regular, next, pinned] + unsafe), [pinned, next])
    }

    func testSearchOnlySafePinnedBookmarksWithAccentInsensitiveTerms() {
        let pinned = BrowserBookmark(url: "https://example.com/caf%C3%A9", name: "Résumé", pinned: true)
        let other = BrowserBookmark(url: "https://example.org/cafe", name: "Resume")
        let unsafe = BrowserBookmark(url: "https://example.com/login", name: "Resume", pinned: true)
        XCTAssertEqual(matchingBrowserBookmarks([other, unsafe, pinned], query: "resume cafe", pinnedOnly: true), [pinned])
        XCTAssertEqual(matchingBrowserBookmarks([other, unsafe, pinned], query: "resume cafe").count, 2)
    }

    func testPinnedBookmarksAndLegacyDecoding() throws {
        let old = try JSONDecoder().decode(BrowserBookmark.self, from: Data(#"{"url":"https://example.com","name":"Original"}"#.utf8))
        XCTAssertFalse(old.isPinned)
        let pinned = try XCTUnwrap(editedBrowserBookmark([old], id: old.id, name: "Renamed", pinned: true))
        XCTAssertTrue(pinned[0].isPinned)
        XCTAssertEqual(pinned[0].name, "Renamed")
        let url = try XCTUnwrap(URL(string: "https://other.example.com/jobs"))
        let limited = try XCTUnwrap(updatedBrowserBookmarks(pinned, url: url, name: "Other", limit: 1))
        XCTAssertEqual(limited.first?.id, old.id)
        let restored = try JSONDecoder().decode([BrowserBookmark].self, from: JSONEncoder().encode(pinned))
        XCTAssertTrue(restored[0].isPinned)
    }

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
