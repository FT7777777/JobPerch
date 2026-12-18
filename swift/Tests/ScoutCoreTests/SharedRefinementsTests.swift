import XCTest
@testable import ScoutCore

final class SharedRefinementsTests: XCTestCase {
    func testStructuredExperienceDirectAndEntryFlags() {
        var job = Job(id: "one", title: "Support", company: "Example")
        job.reqs.experience = ["Entry level"]
        job.followUrl = "https://example.com/jobs"
        job.reqs.benefits = ["Health insurance"]
        func matches(_ query: String) -> Bool {
            JobQuery(query).matches(job) {
                XCTFail("Structured queries should not read posting text")
                return ""
            }
        }
        XCTAssertTrue(matches("has:experience has:direct is:entrylevel"))
        XCTAssertTrue(matches("has:\"health insurance\" is:\"entry level\""))
        XCTAssertFalse(matches("-has:experience"))
        XCTAssertFalse(matches("-has:fictional"))
        XCTAssertTrue(matches("has:experience|fictional"))
        XCTAssertFalse(matches("-mode:fictional"))
    }

    func testWhitespaceDoesNotRepeatResultFiltering() async throws {
        let index = JobResultIndex([Job(id: "one", title: "Support", company: "Example")], profile: nil)
        let before = try await index.results(query: "title:support", bestFirst: false)
        let passes = await index.filterPasses
        let after = try await index.results(query: "  title:support  ", bestFirst: false)
        let afterPasses = await index.filterPasses
        XCTAssertEqual(before.map(\.id), after.map(\.id))
        XCTAssertEqual(passes, afterPasses)
    }

    func testQuickWinsPrioritizeFewestRemainingSteps() {
        func badge(_ id: String, have: Int, goal: Int, earned: Bool = false) -> Achievement {
            Achievement(id: id, icon: "star", name: id, desc: "", goal: goal, have: have, unlocked: earned ? Date() : nil)
        }
        let badges = [badge("far", have: 98, goal: 100), badge("easy", have: 0, goal: 1),
                      badge("done", have: 1, goal: 1, earned: true),
                      badge("near", have: 1, goal: 2)]
        XCTAssertEqual(AchievementListMode.quickWins.badges(in: badges).map(\.id), ["near", "easy", "far"])
    }

    func testArchiveSortKeepsPinnedFirst() {
        let job = Job(id: "one", title: "Support", company: "Example")
        let a = SavedSearchSnapshot(name: "A support", jobs: [job])
        let b = SavedSearchSnapshot(name: "B claims", jobs: [])
        let c = SavedSearchSnapshot(name: "C billing", jobs: [job, job])
        XCTAssertEqual(ArchiveSnapshotOrder.name.ordered([c, b, a], pinned: [c.id]).map(\.id), [c.id, a.id, b.id])
        XCTAssertEqual(ArchiveSnapshotOrder.smallest.ordered([c, a, b], pinned: []).map(\.id), [b.id, a.id, c.id])
    }

    func testBrowserSuggestionsAccentInsensitiveAndExcludeSensitiveLinks() {
        let valid = BrowserBookmark(url: "https://example.com/jobs", name: "Café Careers")
        let sensitive = BrowserBookmark(url: "https://example.com/login", name: "Café Careers")
        let results = browserAddressSuggestions(query: "cafe", bookmarks: [valid, sensitive], history: [])
        XCTAssertEqual(results.map(\.url), [valid.url])
    }
}
