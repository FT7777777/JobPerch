import XCTest
@testable import ScoutCore

final class ParityUpdateTests: XCTestCase {
    func testBackspaceReusesIndicesButRefreshesDateFilters() async throws {
        let jobs = ["Billing", "Billboard", "Sales"].map { Job(id: $0, title: $0, company: "A") }
        let index = JobResultIndex(jobs, profile: nil)
        _ = try await index.results(query: "bill", bestFirst: false)
        _ = try await index.results(query: "billing", bestFirst: false)
        let restored = try await index.results(query: "bill", bestFirst: false)
        let scans = await index.lastExamined
        XCTAssertEqual(scans, 0)
        XCTAssertEqual(restored.map(\.id), ["Billing", "Billboard"])
        for _ in 0..<2 { _ = try await index.results(query: "posted:1d", bestFirst: false) }
        let passes = await index.filterPasses
        XCTAssertEqual(passes, 4)
    }

    func testAdditionsUseIdentityAndRetainOrder() {
        let old = Job(id: "1", title: "Support", company: "A")
        let new = Job(id: "2", title: "Support", company: "A")
        let third = Job(id: "3", title: "Billing", company: "B")
        let baseline = SavedSearchSnapshot(name: "First", jobs: [old])
        let current = SavedSearchSnapshot(name: "Later", jobs: [third, old, new])
        XCTAssertEqual(current.additions(since: baseline).map(\.id), ["3", "2"])
        XCTAssertTrue(current.additions(since: current).isEmpty)
    }

    func testStructuredFiltersAndSupportShortcut() throws {
        var job = Job(id: "1", title: "Email Support Agent", company: "A")
        let query = try XCTUnwrap(ResultShortcut.examples.first { $0.query.contains("email support") })
        XCTAssertTrue(jobMatchesQuery(job, query.query))
        XCTAssertFalse(jobMatchesQuery(job, "has:summary has:estimate"))
        job.summary = "Help customers"
        job.applyMins = 8
        XCTAssertTrue(jobMatchesQuery(job, "has:summary has:estimate"))
        job.closes = .distantPast
        XCTAssertFalse(jobMatchesQuery(job, query.query))
    }

    func testPreparationRequiresBothActionsAndStaysEarned() {
        var state = AppState()
        var stats = computeStats(state)
        stats.scheduledInterviews = 1
        let id = "interview-calendar-1"
        _ = achievements(&state, stats: stats)
        XCTAssertNil(state.unlocked[id])
        stats.counters[Counter.prepOpened] = 1
        XCTAssertTrue(achievements(&state, stats: stats).fresh.contains { $0.id == id })
        stats.scheduledInterviews = 0
        _ = achievements(&state, stats: stats)
        XCTAssertNotNil(state.unlocked[id])
    }
}
