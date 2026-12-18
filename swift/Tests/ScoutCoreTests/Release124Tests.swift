import XCTest
@testable import ScoutCore

final class Release124Tests: XCTestCase {
    func testAlreadyRankedResultsAndReversedInputAgree() {
        var a = Job(id: "a", title: "Support", company: "Example")
        var b = Job(id: "b", title: "Support", company: "Example")
        a.stars = 5
        b.stars = 3
        XCTAssertEqual(rankedSearchResults([a, b]).map(\.id), ["a", "b"])
        XCTAssertEqual(rankedSearchResults([b, a]).map(\.id), ["a", "b"])
    }

    func testSavedComparisonShowsEligibilityAndEmployerChanges() {
        let old = Job(id: "a", title: "Support", company: "Example")
        var updated = Job(id: "a", title: "Support", company: "New Employer")
        updated.scope = "Georgia"
        let before = SavedSearchSnapshot(name: "Before", jobs: [old])
        let after = SavedSearchSnapshot(name: "After", jobs: [updated])
        XCTAssertEqual(after.compare(.updated, since: before).map(\.id), ["a"])
        let details = SavedSearchSnapshot.differences(from: old, to: updated)
        XCTAssertTrue(details.contains { $0.hasPrefix("Employer") })
        XCTAssertTrue(details.contains { $0.hasPrefix("Eligibility") })
        XCTAssertTrue(before.compare(.updated, since: before).isEmpty)
    }

    func testHistorySuggestionsIgnoreFutureAndSortTies() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let entries = [
            BrowserHistoryEntry(url: "https://b.example.com/jobs", visited: now),
            BrowserHistoryEntry(url: "https://a.example.com/jobs", visited: now),
            BrowserHistoryEntry(url: "https://future.example.com/jobs", visited: now.addingTimeInterval(60))
        ]
        XCTAssertEqual(browserAddressSuggestions(query: "", bookmarks: [], history: entries, now: now).map(\.url),
                       ["https://a.example.com/jobs", "https://b.example.com/jobs"])
    }

    func testResearchAchievementRequiresBothActions() {
        var state = AppState()
        state.counters[Counter.jobChecks] = 1
        XCTAssertNil(achievements(&state).all.first { $0.id == "carefulresearch-1" }?.unlocked)
        state.counters[Counter.sitesOpened] = 1
        XCTAssertTrue(achievements(&state).fresh.contains { $0.id == "carefulresearch-1" })
        XCTAssertTrue(achievements(&state).fresh.isEmpty)
    }
}
