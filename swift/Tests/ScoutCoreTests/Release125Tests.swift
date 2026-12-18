import XCTest
@testable import ScoutCore

final class Release125Tests: XCTestCase {
    func testSearchCacheBudgetAndNoReplacement() {
        var cache = SearchTextCache(byteLimit: 150)
        cache.insert("support", at: 1)
        cache.insert("billing", at: 2)
        XCTAssertEqual(cache.value(at: 1), "support")
        XCTAssertEqual(cache.value(at: 2), "billing")
        cache.insert("new", at: 1)
        cache.insert("extra", at: 3)
        XCTAssertEqual(cache.value(at: 1), "support")
        XCTAssertNil(cache.value(at: 3))
        XCTAssertLessThanOrEqual(cache.estimatedBytes, 150)
        XCTAssertEqual(cache.count, 2)
        var disabled = SearchTextCache(byteLimit: 0)
        disabled.insert("support", at: 0)
        XCTAssertEqual(disabled.count, 0)
    }

    func testComparisonCountsMatchEveryComparison() {
        let a = Job(id: "a", title: "Agent", company: "Example")
        let b = Job(id: "b", title: "Support", company: "Example")
        let c = Job(id: "c", title: "Billing", company: "Other")
        var changed = a
        changed.payHourly = 24
        let old = SavedSearchSnapshot(name: "Old", jobs: [a, b])
        let current = SavedSearchSnapshot(name: "New", jobs: [changed, c])
        let counts = current.comparisonCounts(since: old)
        XCTAssertEqual(counts.added, current.compare(.added, since: old).count)
        XCTAssertEqual(counts.removed, current.compare(.removed, since: old).count)
        XCTAssertEqual(counts.updated, current.compare(.updated, since: old).count)
        XCTAssertEqual(counts.retained, current.compare(.retained, since: old).count)
        XCTAssertEqual(counts.added, 1)
        XCTAssertEqual(counts.removed, 1)
        XCTAssertEqual(counts.updated, 1)
        XCTAssertEqual(counts.retained, 1)
    }

    func testEarnedProgressStaysComplete() {
        var state = AppState()
        let date = Date(timeIntervalSince1970: 100)
        state.unlocked["saved-5"] = date
        let badge = achievements(&state).all.first { $0.id == "saved-5" }
        XCTAssertEqual(badge?.unlocked, date)
        XCTAssertEqual(badge?.have, badge?.goal)
    }
}
