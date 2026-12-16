import XCTest
@testable import ScoutCore

final class AchievementProgressionTests: XCTestCase {
    func testEasierGoalsPreserveLegacyIDs() {
        var state = AppState()
        state.counters[Counter.saved] = 3
        let result = achievements(&state)
        let badge = result.all.first { $0.id == "saved-5" }
        XCTAssertEqual(badge?.goal, 3)
        XCTAssertNotNil(badge?.unlocked)
        XCTAssertTrue(result.fresh.contains { $0.id == "saved-5" })
        XCTAssertEqual(result.all.first { $0.id == "checks-25" }?.goal, 13)
        XCTAssertEqual(result.all.first { $0.id == "trust-5" }?.goal, 5)
    }

    func testPreviouslyEarnedBadgeKeepsDateAndDoesNotNotifyAgain() {
        var state = AppState()
        let earned = Date(timeIntervalSince1970: 100)
        state.unlocked["saved-5"] = earned
        state.unlocked["complete-searching"] = earned
        let result = achievements(&state)
        XCTAssertEqual(result.all.first { $0.id == "saved-5" }?.unlocked, earned)
        XCTAssertEqual(result.all.first { $0.id == "complete-searching" }?.unlocked, earned)
        XCTAssertFalse(result.fresh.contains { $0.id == "saved-5" || $0.id == "complete-searching" })
    }

    func testNewRoutinesUseExistingHistoryAndNotifyOnce() {
        var state = AppState()
        state.searches = 2
        state.counters[Counter.saved] = 2
        state.counters[Counter.jobChecks] = 2
        let result = achievements(&state)
        for id in ["starter-search2", "routine-shortlist-2", "routine-check-2"] {
            XCTAssertTrue(result.fresh.contains { $0.id == id }, id)
        }
        XCTAssertFalse(result.all.first { $0.id == "routine-check-3" }?.unlocked != nil)
        XCTAssertTrue(achievements(&state).fresh.isEmpty)
    }

    func testCategoryMilestoneNeedsFiveEarnedBadges() {
        var state = AppState()
        state.counters[Counter.saved] = 5
        let initial = achievements(&state)
        let setup = initial.all.filter { $0.group == "Your setup" }
        state.unlocked.removeAll()
        for badge in setup.prefix(4) { state.unlocked[badge.id] = Date() }
        state.counters.removeAll()
        XCTAssertNil(achievements(&state).all.first { $0.id == "complete-your-setup" }?.unlocked)
        state.unlocked[setup[4].id] = Date()
        let result = achievements(&state)
        let milestone = result.all.first { $0.id == "complete-your-setup" }
        XCTAssertEqual(milestone?.goal, 5)
        XCTAssertNotNil(milestone?.unlocked)
    }

    func testFreshAccountAndUniqueBadgeIDs() {
        var state = AppState()
        let result = achievements(&state)
        XCTAssertTrue(result.fresh.isEmpty)
        XCTAssertEqual(Set(result.all.map(\.id)).count, result.all.count)
        let added = result.all.filter { $0.id.hasPrefix("starter-") || $0.id.hasPrefix("routine-") }
        XCTAssertEqual(added.count, 20)
        XCTAssertTrue(result.all.allSatisfy { $0.goal > 0 })
    }
}
