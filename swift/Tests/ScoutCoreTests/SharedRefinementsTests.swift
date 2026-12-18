import XCTest
@testable import ScoutCore

final class SharedRefinementsTests: XCTestCase {
    func testArchiveEmployerCountsAndBalancedSearchBadges() {
        let first = Job(id: "a", title: "Agent", company: "Café")
        let duplicateEmployer = Job(id: "b", title: "Clerk", company: " CAFE ")
        let other = Job(id: "c", title: "Clerk", company: "Other")
        let narrow = SavedSearchSnapshot(name: "One", jobs: [first, duplicateEmployer, first])
        let broad = SavedSearchSnapshot(name: "Two", jobs: [first, other])
        XCTAssertEqual(ArchiveSnapshotStats(narrow).employers, 1)
        XCTAssertEqual(ArchiveSnapshotStats(broad).employers, 2)
        XCTAssertEqual(ArchiveSnapshotOrder.employers.ordered([narrow, broad], pinned: []).map(\.id), [broad.id, narrow.id])
        XCTAssertEqual(ArchiveSnapshotOrder.employers.ordered([narrow, broad], pinned: [narrow.id]).map(\.id), [narrow.id, broad.id])
        var state = AppState()
        state.searches = 1
        _ = achievements(&state)
        XCTAssertNil(state.unlocked["searchshortlist-1"])
        state.bump(Counter.searchSnapshots)
        _ = achievements(&state)
        XCTAssertNotNil(state.unlocked["searchshortlist-1"])
    }

    func testKeywordRelevanceRanksTitlesAndEmployers() async throws {
        let exact = Job(id: "exact", title: "Support", company: "Acme")
        let prefix = Job(id: "prefix", title: "Support Specialist", company: "Acme")
        let employer = Job(id: "employer", title: "Agent", company: "Support Partners")
        var description = Job(id: "description", title: "Agent", company: "Acme")
        description.summary = "Provide support to clients."
        let query = JobQuery("support -sales")
        XCTAssertTrue(query.hasRelevanceTerms)
        XCTAssertGreaterThan(query.relevance(exact), query.relevance(prefix))
        XCTAssertGreaterThan(query.relevance(prefix), query.relevance(employer))
        XCTAssertGreaterThan(query.relevance(employer), query.relevance(description))
        XCTAssertFalse(JobQuery("has:pay -sales").hasRelevanceTerms)
        XCTAssertEqual(JobQuery("company:support").relevance(exact), 0)
        let index = JobResultIndex([description, employer, prefix, exact], profile: nil)
        let rows = try await index.results(query: "support", bestFirst: false, order: .relevance)
        XCTAssertEqual(rows.map(\.id), ["exact", "prefix", "employer", "description"])
    }

    func testScopedPostingRequirementsAndRestrictedRemoteCoverage() {
        var job = Job(id: "one", title: "Support", company: "Acme")
        job.workMode = .remote
        job.degree = "Degree not stated"
        job.asks = ["Three years customer support", "Zendesk familiarity"]
        func matches(_ query: String) -> Bool {
            JobQuery(query).matches(job) { XCTFail("Unexpected description scan"); return "" }
        }
        XCTAssertTrue(matches("requirement:zendesk has:requirements"))
        XCTAssertFalse(matches("requirement:excel"))
        XCTAssertFalse(matches("is:restrictedremote"))
        job.eligibleStateCodes = ["GA", "FL"]
        XCTAssertTrue(matches("is:restrictedremote requirement:zendesk"))
        job.workMode = .hybrid
        XCTAssertFalse(matches("is:restrictedremote"))
        XCTAssertTrue(canRefineJobQuery("requirement:zendesk", from: "requirement:zen"))
    }

    func testArchiveStatsCountUniqueJobsAndPinnedSorting() {
        var job = Job(id: "one", title: "Support", company: "Acme")
        job.isNew = true
        let repeated = SavedSearchSnapshot(name: "Duplicates", jobs: [job, job, job])
        let larger = SavedSearchSnapshot(name: "Larger", jobs: [job, Job(id: "two", title: "Agent", company: "Acme")])
        let stats = ArchiveSnapshotStats(repeated)
        XCTAssertEqual(stats.total, 1)
        XCTAssertEqual(stats.new, 1)
        XCTAssertEqual(ArchiveSnapshotOrder.largest.ordered([repeated, larger], pinned: [], stats: [repeated.id: stats]).map(\.id), [larger.id, repeated.id])
    }

    func testRecordedStateCoverageAndRequirementsFlags() {
        var job = Job(id: "test", title: "Support", company: "Acme")
        job.degree = "Degree not stated"
        func matches(_ query: String) -> Bool {
            JobQuery(query).matches(job) { XCTFail("Unexpected description scan"); return "" }
        }
        XCTAssertFalse(matches("has:stateeligibility|requirements"))
        job.eligibleStateCodes = ["GA"]
        XCTAssertTrue(matches("has:stateeligibility state:GA -has:requirements"))
        job.reqs.other = ["1099"]
        XCTAssertTrue(matches("has:stateeligibility has:requirements"))
        XCTAssertFalse(matches("-has:requirements"))
    }

    func testArchiveNewCountAndOrderingUseFirstStoredJob() {
        var old = Job(id: "old", title: "Support", company: "Acme")
        old.isNew = false
        var repeated = old
        repeated.isNew = true
        var fresh = old
        fresh.id = "new"; fresh.isNew = true
        let duplicates = SavedSearchSnapshot(name: "Duplicates", jobs: [old, repeated])
        let new = SavedSearchSnapshot(name: "New", jobs: [fresh, fresh])
        XCTAssertFalse(duplicates.containsNewJobs)
        XCTAssertEqual(duplicates.matchingSavedJobs([]).map(\.id), [old.id])
        XCTAssertEqual(new.newJobCount, 1)
        XCTAssertEqual(ArchiveSnapshotOrder.newJobs.ordered([duplicates, new], pinned: []).map(\.id), [new.id, duplicates.id])
        XCTAssertEqual(ArchiveSnapshotOrder.newJobs.ordered([duplicates, new], pinned: [duplicates.id]).map(\.id), [duplicates.id, new.id])
    }

    func testHourlyPayAndSupportedApplicationFlagsAreIndependent() {
        var job = Job(id: "test", title: "Support", company: "Acme")
        job.pay = "Competitive"
        job.url = "http://example.com/jobs"
        XCTAssertFalse(JobQuery("has:hourlypay").matches(job) { "" })
        XCTAssertFalse(JobQuery("has:application").matches(job) { "" })
        job.payHourly = 20
        job.url = "https://example.com/jobs"
        XCTAssertTrue(JobQuery("has:hourlypay has:application").matches(job) { XCTFail("unexpected description scan"); return "" })
        job.followUrl = "https://localhost/jobs"
        XCTAssertFalse(JobQuery("has:applylink").matches(job) { "" })
    }

    func testArchiveNewFilterUsesSavedBadgeNotCurrentDate() {
        var job = Job(id: "old", title: "Support", company: "Acme")
        job.isNew = false
        XCTAssertFalse(SavedSearchSnapshot(name: "Empty", jobs: []).containsNewJobs)
        XCTAssertFalse(SavedSearchSnapshot(name: "Existing", jobs: [job]).containsNewJobs)
        job.isNew = true
        XCTAssertTrue(SavedSearchSnapshot(name: "New", jobs: [job]).containsNewJobs)
    }

    func testEducationAndLocationFlagsDoNotScanDescription() {
        var job = Job(id: "1", title: "Support", company: "Acme")
        job.degree = "Degree not stated"
        job.location = ""
        XCTAssertFalse(JobQuery("has:education").matches(job) { XCTFail("unexpected full text"); return "" })
        XCTAssertFalse(JobQuery("has:location").matches(job) { XCTFail("unexpected full text"); return "" })
        job.degree = "No degree required"
        job.location = "Atlanta, GA"
        XCTAssertTrue(JobQuery("has:education has:location").matches(job) { XCTFail("unexpected full text"); return "" })
        XCTAssertFalse(JobQuery("-has:degree").matches(job) { "" })
    }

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

    func testRetrievedQueryUsesCurrentTimeAndNeverInfersPostingDate() async throws {
        let now = Date()
        var recent = Job(id: "recent", title: "Support", company: "Example")
        recent.lastRetrieved = now.addingTimeInterval(-1800)
        var future = recent
        future.id = "future"; future.lastRetrieved = now.addingTimeInterval(60)
        let unknown = Job(id: "unknown", title: "Support", company: "Example")
        let query = JobQuery("retrieved:1h -has:date", now: now)
        XCTAssertTrue(query.matches(recent) { XCTFail("Unexpected text scan"); return "" })
        XCTAssertFalse(query.matches(future) { "" })
        XCTAssertFalse(query.matches(unknown) { "" })
        XCTAssertTrue(JobQuery("has:retrieved", now: now).matches(recent) { "" })
        XCTAssertFalse(JobQuery("retrieved:invalid", now: now).matches(recent) { "" })
        let index = JobResultIndex([recent], profile: nil)
        let before = try await index.results(query: "retrieved:1h", bestFirst: false, now: now)
        let after = try await index.results(query: "retrieved:1h", bestFirst: false, now: now.addingTimeInterval(3601))
        XCTAssertEqual(before.map(\.id), ["recent"])
        XCTAssertTrue(after.isEmpty)
    }

    func testRetrievedOrderingIgnoresUnknownAndFutureTimestamps() async throws {
        let now = Date()
        var recent = Job(id: "recent", title: "Agent", company: "Example")
        recent.lastRetrieved = now.addingTimeInterval(-60)
        var old = recent; old.id = "older"; old.lastRetrieved = now.addingTimeInterval(-6000)
        var future = recent; future.id = "future"; future.lastRetrieved = now.addingTimeInterval(60)
        let unknown = Job(id: "unknown", title: "Agent", company: "Example")
        let jobs = [future, old, unknown, recent]
        XCTAssertEqual(jobs.sorted { moreRecentlyRetrieved($0, $1, now: now) }.map(\.id), ["recent", "older", "future", "unknown"])
        let rows = try await JobResultIndex(jobs, profile: nil).results(query: "", bestFirst: false, order: .retrieved, now: now)
        XCTAssertEqual(rows.map(\.id), ["recent", "older", "future", "unknown"])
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
        XCTAssertEqual(AchievementListMode.starter.badges(in: badges).map(\.id), ["easy", "near"])
    }

    func testArchiveSortKeepsPinnedFirst() {
        let job = Job(id: "one", title: "Support", company: "Example")
        let a = SavedSearchSnapshot(name: "A support", jobs: [job])
        let b = SavedSearchSnapshot(name: "B claims", jobs: [])
        let c = SavedSearchSnapshot(name: "C billing", jobs: [job, Job(id: "two", title: "Billing", company: "Example")])
        XCTAssertEqual(ArchiveSnapshotOrder.name.ordered([c, b, a], pinned: [c.id]).map(\.id), [c.id, a.id, b.id])
        XCTAssertEqual(ArchiveSnapshotOrder.smallest.ordered([c, a, b], pinned: []).map(\.id), [b.id, a.id, c.id])
        XCTAssertEqual(ArchiveSnapshotOrder.recent.ordered([c, a, b], pinned: [c.id], recent: [b.id, a.id, b.id]).map(\.id), [c.id, b.id, a.id])
    }

    func testBrowserSuggestionsAccentInsensitiveAndExcludeSensitiveLinks() {
        let valid = BrowserBookmark(url: "https://example.com/jobs", name: "Café Careers")
        let sensitive = BrowserBookmark(url: "https://example.com/login", name: "Café Careers")
        let results = browserAddressSuggestions(query: "cafe", bookmarks: [valid, sensitive], history: [])
        XCTAssertEqual(results.map(\.url), [valid.url])
        let decoded = BrowserHistoryEntry(url: "https://example.com/jobs/r%C3%A9sum%C3%A9", visited: Date())
        XCTAssertEqual(browserAddressSuggestions(query: "resume", bookmarks: [], history: [decoded]).map(\.url), [decoded.url])
    }
}
