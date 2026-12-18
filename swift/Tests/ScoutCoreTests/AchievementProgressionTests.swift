import XCTest
@testable import ScoutCore

final class AchievementProgressionTests: XCTestCase {
    func testArchiveExpertRequiresTenOfBothActions() {
        var state = AppState()
        for _ in 0..<10 { state.bump(Counter.quickArchiveReviews) }
        for _ in 0..<9 { state.recordSearchExport(comparing: true) }
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "archiveinsight-10" })
        state.recordSearchExport(comparing: true)
        XCTAssertTrue(achievements(&state).fresh.contains { $0.id == "archiveinsight-10" })
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "archiveinsight-10" })
    }

    func testArchiveInsightRequiresBothReviewAndComparisonExport() {
        var state = AppState()
        state.bump(Counter.quickArchiveReviews)
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "archiveinsight-1" })
        state.recordSearchExport(comparing: true)
        XCTAssertTrue(achievements(&state).fresh.contains { $0.id == "archiveinsight-1" })
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "archiveinsight-1" })
    }

    func testNotStartedModeOnlyShowsUntouchedGoals() {
        var state = AppState()
        state.bump(Counter.jobChecks)
        let badges = achievements(&state).all
        let untouched = AchievementListMode.notStarted.badges(in: badges)
        XCTAssertFalse(untouched.isEmpty)
        XCTAssertTrue(untouched.allSatisfy { $0.unlocked == nil && $0.have == 0 && $0.goal > 0 })
        XCTAssertEqual(untouched.map(\.goal), untouched.map(\.goal).sorted())
    }

    func testPrecomputedStatsProduceIdenticalAchievements() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var original = AppState()
        original.searches = 5
        original.counters[Counter.jobsFound] = 100
        original.favoriteCompanies = ["example"]
        let job = Job(id: "a", title: "Support Specialist", company: "Example")
        original.tracker[job.id] = Tracked(job: job, applied: now)
        var direct = original, prepared = original
        let first = achievements(&direct, now: now)
        let stats = computeStats(prepared, now: now)
        let second = achievements(&prepared, stats: stats, now: now)
        XCTAssertEqual(first.all, second.all)
        XCTAssertEqual(first.fresh, second.fresh)
        XCTAssertEqual(direct.unlocked, prepared.unlocked)
        XCTAssertEqual(stats.favApplied, 1)
    }

    func testEasierGoalsPreserveLegacyIDs() {
        var state = AppState()
        state.counters[Counter.saved] = 2
        let result = achievements(&state)
        let badge = result.all.first { $0.id == "saved-5" }
        XCTAssertEqual(badge?.goal, 2)
        XCTAssertNotNil(badge?.unlocked)
        XCTAssertTrue(result.fresh.contains { $0.id == "saved-5" })
        XCTAssertEqual(result.all.first { $0.id == "checks-25" }?.goal, 9)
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

    func testCategoryMilestoneNeedsThreeEarnedBadges() {
        var state = AppState()
        state.counters[Counter.saved] = 5
        let initial = achievements(&state)
        let setup = initial.all.filter { $0.group == "Your setup" }
        state.unlocked.removeAll()
        for badge in setup.prefix(2) { state.unlocked[badge.id] = Date() }
        state.counters.removeAll()
        XCTAssertNil(achievements(&state).all.first { $0.id == "complete-your-setup" }?.unlocked)
        state.unlocked[setup[2].id] = Date()
        let result = achievements(&state)
        let milestone = result.all.first { $0.id == "complete-your-setup" }
        XCTAssertEqual(milestone?.goal, 3)
        XCTAssertNotNil(milestone?.unlocked)
    }

    func testNewSafetyRoutineNeedsBothActions() {
        var state = AppState()
        state.counters[Counter.saved] = 4
        XCTAssertNil(achievements(&state).all.first { $0.id == "path-checksave-1" }?.unlocked)
        state.counters[Counter.jobChecks] = 2
        let result = achievements(&state)
        XCTAssertTrue(result.fresh.contains { $0.id == "path-checksave-2" })
        XCTAssertNil(result.all.first { $0.id == "path-checksave-4" }?.unlocked)
        XCTAssertTrue(achievements(&state).fresh.isEmpty)
    }

    func testReducedSearchTargets() {
        var state = AppState()
        state.searches = 5
        let result = achievements(&state)
        XCTAssertEqual(result.all.first { $0.id == "search10" }?.goal, 5)
        XCTAssertNotNil(result.all.first { $0.id == "search10" }?.unlocked)
        XCTAssertEqual(result.all.first { $0.id == "search50" }?.goal, 15)
        XCTAssertEqual(result.all.first { $0.id == "search100" }?.goal, 30)
    }

    func testFreshAccountAndUniqueBadgeIDs() {
        var state = AppState()
        let result = achievements(&state)
        XCTAssertTrue(result.fresh.isEmpty)
        XCTAssertEqual(Set(result.all.map(\.id)).count, result.all.count)
        let added = result.all.filter { $0.id.hasPrefix("starter-") || $0.id.hasPrefix("routine-") }
        XCTAssertEqual(added.count, 20)
        XCTAssertEqual(result.all.filter { $0.id.hasPrefix("path-") }.count, 24)
        XCTAssertTrue(result.all.allSatisfy { $0.goal > 0 })
    }

    func testComparisonExportsEarnTheirOwnAchievement() {
        var state = AppState()
        state.recordSearchExport(comparing: false)
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "comparisonexport-1" })
        state.recordSearchExport(comparing: true)
        XCTAssertEqual(state.counters[Counter.searchExports], 2)
        XCTAssertEqual(state.counters[Counter.comparisonExports], 1)
        XCTAssertTrue(achievements(&state).fresh.contains { $0.id == "comparisonexport-1" })
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "comparisonexport-1" })
    }

    func testResearchRegularRequiresBothCounters() {
        var state = AppState()
        for _ in 0..<10 { state.bump(Counter.jobChecks) }
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "carefulresearch-10" })
        for _ in 0..<10 { state.bump(Counter.sitesOpened) }
        XCTAssertTrue(achievements(&state).fresh.contains { $0.id == "carefulresearch-10" })
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "carefulresearch-10" })
    }

    func testArchiveCuratorRequiresBothSavingAndExporting() {
        var state = AppState()
        for _ in 0..<10 { state.bump(Counter.searchSnapshots) }
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "searcharchive-10" })
        for _ in 0..<10 { state.recordSearchExport(comparing: false) }
        XCTAssertTrue(achievements(&state).fresh.contains { $0.id == "searcharchive-10" })
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "searcharchive-10" })
    }

    func testArchiveMilestoneTiersUnlockOnce() {
        var state = AppState()
        for _ in 0..<9 { state.recordSearchExport(comparing: true); state.bump(Counter.quickArchiveReviews) }
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "comparisonexport-10" || $0.id == "quickarchivereview-10" })
        state.recordSearchExport(comparing: true)
        state.bump(Counter.quickArchiveReviews)
        let ids = Set(achievements(&state).fresh.map(\.id))
        XCTAssertTrue(ids.contains("comparisonexport-10"))
        XCTAssertTrue(ids.contains("quickarchivereview-10"))
        XCTAssertFalse(achievements(&state).fresh.contains { ids.contains($0.id) })
    }

    func testImmediateArchiveReviewOnlyCreditsFreshSnapshotOnce() {
        let snapshot = UUID()
        var ordinary = ImmediateArchiveReview(snapshotID: nil)
        XCTAssertFalse(ordinary.opened(snapshot))

        var review = ImmediateArchiveReview(snapshotID: snapshot)
        XCTAssertFalse(review.opened(UUID()))
        XCTAssertTrue(review.opened(snapshot))
        XCTAssertFalse(review.opened(snapshot))

        var state = AppState()
        state.bump(Counter.searchSnapshots)
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "quickarchivereview-1" })
        state.bump(Counter.quickArchiveReviews)
        XCTAssertTrue(achievements(&state).fresh.contains { $0.id == "quickarchivereview-1" })
    }
}
