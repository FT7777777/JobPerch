import XCTest
@testable import ScoutCore

final class ScopeCacheTests: XCTestCase {
    func testReuseAndInvalidation() {
        var j = Job(id: "id", title: "Billing", company: "Acme")
        j.eligibleStateCodes = ["GA"]
        var jobs = [j, j]
        jobs[1].title = "Sales"
        let cache = JobScopeIndex(jobs: jobs, selected: ["GA"])
        XCTAssertTrue(cache.represents(jobs, selected: ["GA"]))
        XCTAssertFalse(cache.represents(jobs, selected: ["TX"]))
        XCTAssertTrue(cache.searchText(at: 0).contains("georgia"))
        XCTAssertFalse(cache.searchText(at: 1).contains("billing"))
        XCTAssertTrue(cache.searchText(at: 1).contains("sales"))
        jobs[0].title = "Different"
        XCTAssertFalse(cache.represents(jobs, selected: ["GA"]))
        XCTAssertEqual(cache.scopedJob(at: 0)?.title, "Billing")
        XCTAssertEqual(cache.evaluatedCount, 2)
    }

    func testNegativeAndLegacyScopes() {
        var old = Job(id: "old", title: "Agent", company: "Example")
        old.scope = "US-wide"
        var excluded = old
        excluded.eligibleStateCodes = ["TX"]
        let jobs = [old, excluded]
        let index = JobScopeIndex(jobs: jobs, selected: ["GA"])
        for _ in 0..<3 {
            XCTAssertEqual(index.scopedJob(at: 0)?.scope, "US-wide")
            XCTAssertNil(index.scopedJob(at: 1))
            XCTAssertEqual(index.searchText(at: 1), "")
        }
        XCTAssertEqual(index.evaluatedCount, 2)
    }

    func testStateSelectionAndPrimaryRoundTrip() throws {
        var s = Settings()
        s.setSearchStates(["GA", "NY", "TX", "INVALID"])
        s.homeState = "TX"
        s.setSearchStates([])
        XCTAssertEqual(s.searchStates, ["GA", "NY", "TX"])
        XCTAssertEqual(s.searchStateNames, ["Georgia", "New York", "Texas"])
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(restored.searchStates, s.searchStates)
        XCTAssertEqual(restored.homeState, "TX")
        s.setSearchStates(["NY"])
        XCTAssertEqual(s.homeState, "NY")
    }
}
