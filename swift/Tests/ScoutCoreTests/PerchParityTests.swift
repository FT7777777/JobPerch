import XCTest
@testable import ScoutCore

final class PerchParityTests: XCTestCase {
    func testSidebarDestinations() {
        let pages = PerchPage.groups.flatMap(\.items)
        XCTAssertEqual(pages, [.today, .jobs, .saved, .sites, .check, .companies, .applied, .achievements])
        XCTAssertEqual(Set(pages.map(\.key)).count, pages.count)
        XCTAssertTrue(PerchPage.allCases.allSatisfy { pages.contains($0.sidebarParent) })
    }

    func testRepeatedPagesPreserveRevisionsAndEmployers() {
        let raw = Raw(id: "42", title: "Agent")
        var changed = raw
        changed.pay = "$25/hr"
        let a = BoardJob(raw: raw, company: "A", source: "Board")
        let b = BoardJob(raw: changed, company: "A", source: "Board")
        let c = BoardJob(raw: raw, company: "C", source: "Board")
        XCTAssertEqual(uniquePostings([a, b, a, c, b]) { $0.raw.id }, [a, b, c])
    }

    func testRefiningReusesTextSearch() async throws {
        let now = Date()
        var first = Job(id: "1", title: "Support", company: "A")
        first.payHourly = 20
        first.isNew = true
        var second = first
        second.id = "2"
        second.payHourly = 30
        second.isNew = false
        var expired = first
        expired.id = "3"
        expired.closes = now.addingTimeInterval(-1)
        let unrelated = Job(id: "4", title: "Cook", company: "B")
        let index = JobResultIndex([first, second, expired, unrelated], profile: nil)
        let sorted = try await index.results(query: "support", bestFirst: false, order: .pay, hideClosed: true, now: now)
        XCTAssertEqual(sorted.map(\.id), ["2", "1"])
        var filters = ResultFilters()
        filters.minHourlyPay = 19
        let fresh = try await index.results(query: "support", bestFirst: false, filters: filters, newOnly: true, hideClosed: true, now: now)
        XCTAssertEqual(fresh.map(\.id), ["1"])
        let passes = await index.filterPasses
        XCTAssertEqual(passes, 1)
        XCTAssertFalse(dailyPickEligible(expired, quickOnly: false, now: now))
    }

    func testSavedChangesIgnoreSeenStatus() {
        let a = Job(id: "a", title: "Agent", company: "A")
        let b = Job(id: "b", title: "Agent", company: "B")
        let c = Job(id: "c", title: "Agent", company: "C")
        let old = SavedSearchSnapshot(name: "Old", jobs: [a, b, b])
        var seen = a
        seen.isNew = true
        let current = SavedSearchSnapshot(name: "Current", jobs: [seen, c])
        XCTAssertEqual(current.compare(.added, since: old).map(\.id), ["c"])
        XCTAssertEqual(current.compare(.retained, since: old).map(\.id), ["a"])
        XCTAssertTrue(current.compare(.updated, since: old).isEmpty)
        seen.payHourly = 22
        let revised = SavedSearchSnapshot(name: "Revised", jobs: [seen])
        XCTAssertEqual(revised.compare(.updated, since: old).map(\.id), ["a"])
        XCTAssertEqual(revised.compare(.removed, since: current).map(\.id), ["c"])
    }

    func testFavoriteJournalRequiresNotes() {
        var state = AppState()
        state.favoriteCompanies = ["example"]
        let job = Job(id: "a", title: "Agent", company: "Example")
        state.tracker[job.id] = Tracked(job: job, applied: Date())
        XCTAssertNil(achievements(&state).all.first { $0.id == "favoritejournal-1" }?.unlocked)
        state.tracker[job.id]?.notes = "Call on Friday"
        XCTAssertNotNil(achievements(&state).all.first { $0.id == "favoritejournal-1" }?.unlocked)
    }
}
