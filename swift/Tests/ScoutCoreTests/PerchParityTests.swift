import XCTest
@testable import ScoutCore

final class PerchParityTests: XCTestCase {
    func testSidebarDestinations() {
        let pages = PerchPage.groups.flatMap(\.items)
        XCTAssertEqual(pages, [.jobs, .history, .sites, .check, .today, .saved, .applied, .achievements, .companies])
        XCTAssertEqual(PerchPage.history.sidebarParent, .history)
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

    func testPreparedRefinementsMatchAccentsAndTrimOnce() async throws {
        var first = Job(id: "1", title: "Support", company: "Café")
        first.skills = ["Réception"]
        first.reqs.benefits = ["Health insurance"]
        first.payHourly = 25
        var second = first
        second.id = "2"
        second.payHourly = 40
        var filters = ResultFilters()
        filters.detail.company = "  cafe  "
        filters.detail.skill = "reception"
        filters.maxHourlyPay = 30
        filters.benefits = ["Health insurance"]
        let now = Date()
        XCTAssertTrue(filters.matches(first, isSaved: false, now: now))
        let index = JobResultIndex([first, second], profile: nil)
        let rows = try await index.results(query: "", bestFirst: false, filters: filters, now: now)
        XCTAssertEqual(rows.map(\.id), ["1"])
        XCTAssertEqual(filters.detail.company, "  cafe  ")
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

extension PerchParityTests {
    func testHashRoutingRetainsJobIDsAndIgnoresPageAnchors() {
        var job = Job(id: "1", title: "Specialist", company: "Example")
        func identity(_ suffix: String) -> String {
            job.followUrl = "https://careers.example.com/" + suffix
            return job.searchIdentityKey
        }
        XCTAssertNotEqual(identity("#/jobs/123"), identity("#/jobs/124"))
        XCTAssertNotEqual(identity("#?jobId=A"), identity("#?jobId=B"))
        XCTAssertEqual(identity("jobs/1#apply"), identity("jobs/1#description"))
        XCTAssertEqual(identity("#/jobs/123?utm_source=board"), identity("#/jobs/123"))
        XCTAssertFalse(identity("#access_token=EXAMPLE").contains("EXAMPLE"))
    }

    func testScopedKeywordsAndVisibility() async throws {
        let a = Job(id: "a", title: "Customer Support Agent", company: "Example")
        let b = Job(id: "b", title: "Support Manager", company: "Other")
        let index = JobResultIndex([a, b], profile: nil)
        let scoped = try await index.results(query: "title:support title:agent company:example", bestFirst: false)
        XCTAssertEqual(scoped.map(\.id), ["a"])
        let active = try await index.results(query: "support", bestFirst: false, hiddenIDs: ["a"])
        XCTAssertEqual(active.map(\.id), ["b"])
        let hidden = try await index.results(query: "support", bestFirst: false, hiddenIDs: ["a"], hiddenOnly: true, favorites: ["example"])
        XCTAssertEqual(hidden.map(\.id), ["a"])
        let empty = try await index.results(query: "support", bestFirst: false, favorites: [])
        XCTAssertTrue(empty.isEmpty)
    }

    func testSnapshotDescribesOnlyRealChanges() {
        let job = Job(id: "a", title: "Agent", company: "Example")
        var revised = job
        revised.isNew = true
        XCTAssertTrue(SavedSearchSnapshot.differences(from: job, to: revised).isEmpty)
        revised.workMode = .hybrid
        revised.pay = "$23/hour"
        let changes = SavedSearchSnapshot.differences(from: job, to: revised)
        XCTAssertEqual(changes.count, 2)
        XCTAssertTrue(changes.contains { $0.contains("Remote → Hybrid") })
        XCTAssertTrue(changes.contains { $0.contains("$23/hour") })
    }

    func testTodayGoalRespectsPinEvenAfterEarning() {
        let a = Achievement(id: "a", icon: "star", name: "A", desc: "", goal: 5, have: 4, unlocked: nil)
        let b = Achievement(id: "b", icon: "star", name: "B", desc: "", goal: 2, have: 1, unlocked: nil)
        let c = Achievement(id: "c", icon: "star", name: "C", desc: "", goal: 1, have: 1, unlocked: Date())
        XCTAssertEqual(todayAchievement([b, a, c], focus: "missing"), a)
        XCTAssertEqual(todayAchievement([a, b, c], focus: "b"), b)
        XCTAssertEqual(todayAchievement([a, b, c], focus: "c"), c)
        XCTAssertNil(todayAchievement([c], focus: ""))
    }

    func testArchiveJobSearchMatchesOneJobAcrossTitleAndEmployer() {
        let snapshot = SavedSearchSnapshot(name: "Monday scan", jobs: [
            Job(id: "one", title: "Member Support", company: "Café Credit"),
            Job(id: "two", title: "Operations Analyst", company: "Other Employer")
        ])

        XCTAssertTrue(snapshot.containsJob(matching: ["SUPPORT", "cafe"]))
        XCTAssertFalse(snapshot.containsJob(matching: ["support", "analyst"]))
        XCTAssertFalse(snapshot.containsJob(matching: ["Monday"]))
        XCTAssertFalse(SavedSearchSnapshot(name: "Empty", jobs: []).containsJob(matching: ["support"]))
        XCTAssertEqual(snapshot.matchingSavedJobs(["SUPPORT", "cafe"]).map(\.id), ["one"])
        XCTAssertEqual(snapshot.matchingSavedJobs([]), snapshot.jobs)

        var oldDuplicate = snapshot.jobs[0]
        oldDuplicate.title = "Payroll Clerk"
        let duplicateSnapshot = SavedSearchSnapshot(name: "Duplicates", jobs: [snapshot.jobs[0], oldDuplicate])
        XCTAssertFalse(duplicateSnapshot.containsJob(matching: ["payroll"]))
        XCTAssertTrue(duplicateSnapshot.matchingSavedJobs(["payroll"]).isEmpty)
        XCTAssertEqual(duplicateSnapshot.matchingSavedJobs(["support"]).map(\.id), ["one"])
    }

    func testSharedAchievementHistoryIsLimitedStableAndNewestFirst() {
        func badge(_ id: String, date: Date?) -> Achievement {
            Achievement(id: id, icon: "star", name: id, desc: "", goal: 2, have: date == nil ? 1 : 2, unlocked: date)
        }
        let sameDay = Date(timeIntervalSince1970: 100)
        let source = [badge("b", date: sameDay), badge("a", date: sameDay),
                      badge("locked", date: nil)] + (1...8).map { badge("new\($0)", date: sameDay.addingTimeInterval(Double($0))) }

        XCTAssertEqual(AchievementListMode.recent.badges(in: source).map(\.id), (1...8).reversed().map { "new\($0)" })
        XCTAssertEqual(Array(AchievementListMode.earned.badges(in: source).suffix(2)).map(\.id), ["a", "b"])
        XCTAssertEqual(AchievementListMode.oneAway.badges(in: source).map(\.id), ["locked"])
    }

    func testSuggestedArchiveBaselinePrefersLatestSameNameOverUnrelatedSearch() throws {
        func make(_ name: String, id: String, at time: Int) throws -> SavedSearchSnapshot {
            let input = "{\"id\":\"00000000-0000-0000-0000-00000000000\(id)\",\"name\":\"\(name)\",\"savedAt\":\(time),\"jobs\":[]}"
            return try JSONDecoder().decode(SavedSearchSnapshot.self, from: Data(input.utf8))
        }
        let current = try make("Café Support", id: "1", at: 100)
        let earlier = try make("CAFE  SUPPORT", id: "2", at: 75)
        let older = try make("café support", id: "3", at: 50)
        let unrelated = try make("Other search", id: "4", at: 90)
        let future = try make("Café Support", id: "5", at: 150)
        let match = current.suggestedBaseline(from: [future, older, unrelated, current, earlier])

        XCTAssertEqual(match?.snapshot.id, earlier.id)
        XCTAssertEqual(match?.sameName, true)
        XCTAssertEqual(current.suggestedBaseline(from: [unrelated])?.snapshot.id, unrelated.id)
        XCTAssertEqual(current.suggestedBaseline(from: [unrelated])?.sameName, false)
        XCTAssertNil(current.suggestedBaseline(from: [current, future]))
    }

    func testInProgressBadgesExcludeUnstartedAndEarnedAndRankByCompletion() {
        func badge(_ id: String, have: Int, goal: Int, earned: Bool = false) -> Achievement {
            Achievement(id: id, icon: "star", name: id, desc: "", goal: goal, have: have, unlocked: earned ? Date() : nil)
        }
        let candidates = [
            badge("some", have: 4, goal: 12), badge("near", have: 3, goal: 4),
            badge("blank", have: 0, goal: 5), badge("done", have: 4, goal: 4, earned: true)
        ]
        XCTAssertEqual(AchievementListMode.started.badges(in: candidates).map(\.id), ["near", "some"])
    }

    func testComparisonReportShowsChangesWithoutApplicationLinks() {
        let stable = Job(id: "stable", title: "Unchanged role", company: "Example")
        let dropped = Job(id: "drop", title: "Missing role", company: "Example")
        let added = Job(id: "add", title: "New role", company: "Example")
        var old = Job(id: "update", title: "Agent", company: "Example")
        old.url = "https://example.com/private-test-link"
        old.pay = "$18/hour"
        var revised = old
        revised.pay = "$22/hour"
        let before = SavedSearchSnapshot(name: "Earlier", jobs: [stable, dropped, old])
        let after = SavedSearchSnapshot(name: "Current", jobs: [stable, added, revised, revised])
        let text = String(decoding: after.comparisonReport(since: before), as: UTF8.self)

        XCTAssertTrue(text.contains("Added: 1 · Missing: 1 · Changed: 1 · Unchanged: 1"))
        XCTAssertTrue(text.contains("Pay · $18/hour → $22/hour"))
        XCTAssertTrue(text.contains("Missing role"))
        XCTAssertTrue(text.contains("New role"))
        XCTAssertFalse(text.contains("private-test-link"))
        XCTAssertFalse(text.contains("Unchanged role"))
    }

    func testComparisonTracksRequirementsAndIgnoresReorderedLabels() {
        var before = Job(id: "1", title: "Support", company: "Example")
        before.skills = ["Phone", "Email"]
        before.eligibleStateCodes = ["GA", "FL"]
        before.reqs.benefits = ["401(k)"]
        var after = before
        after.skills = ["email", "Phone", "Phone"]
        after.eligibleStateCodes = ["FL", "GA"]
        let baseline = SavedSearchSnapshot(name: "Before", jobs: [before])
        XCTAssertEqual(SavedSearchSnapshot(name: "After", jobs: [after]).comparisonCounts(since: baseline).updated, 0)
        XCTAssertTrue(SavedSearchSnapshot.differences(from: before, to: after).isEmpty)
        after.reqs.benefits.append("Health insurance")
        after.reqs.experience = ["Entry level"]
        after.eligibleStateCodes = ["GA"]
        let snapshot = SavedSearchSnapshot(name: "After", jobs: [after])
        XCTAssertEqual(snapshot.comparisonCounts(since: baseline).updated, 1)
        XCTAssertEqual(snapshot.compare(.updated, since: baseline).map(\.id), ["1"])
        let changes = SavedSearchSnapshot.differences(from: before, to: after)
        XCTAssertEqual(changes.count, 3)
        XCTAssertTrue(changes.contains { $0.hasPrefix("Benefits ·") })
        XCTAssertTrue(changes.contains { $0.hasPrefix("Experience ·") })
        XCTAssertTrue(changes.contains { $0.hasPrefix("Eligible states ·") })
    }

    func testLastOpenedSnapshotResolvesByIdentityAndIgnoresStaleIDs() {
        var original = SavedSearchSnapshot(name: "Original", jobs: [])
        let other = SavedSearchSnapshot(name: "Renamed", jobs: [])
        let storedID = original.id.uuidString
        original.name = "Renamed"

        XCTAssertEqual(SavedSearchArchive.lastOpened(storedID.lowercased(), in: [other, original])?.id, original.id)
        XCTAssertNil(SavedSearchArchive.lastOpened(storedID, in: [other]))
        XCTAssertNil(SavedSearchArchive.lastOpened("not a uuid", in: [other, original]))
    }

    func testSavedJobIdentitySurvivesSortAndLegacyDuplicateRows() async throws {
        var first = Job(id: "first", title: "Support", company: "Example")
        first.payHourly = 18
        first.url = "https://example.com/careers/support"
        var second = Job(id: "second", title: "Claims", company: "Example")
        second.payHourly = 24
        var duplicate = first
        duplicate.url = "https://example.com/careers/old-support"
        let archive = SavedSearchSnapshot(name: "Saved", jobs: [first, duplicate, second])
        let index = JobResultIndex(archive.matchingSavedJobs([]), profile: nil)
        let original = try await index.results(query: "", bestFirst: false)
        let byPay = try await index.results(query: "", bestFirst: false, order: .pay)
        XCTAssertEqual(original.map(\.id), ["first", "second"])
        XCTAssertEqual(byPay.map(\.id), ["second", "first"])
        XCTAssertEqual(byPay.last?.job.url, first.url)
    }

    func testArchiveShortlistPreservesShownOrderAndOriginalSnapshot() throws {
        let first = Job(id: "first", title: "Agent", company: "Example")
        let second = Job(id: "second", title: "Specialist", company: "Example")
        let original = SavedSearchSnapshot(name: "Search", jobs: [first, second])
        let shortlist = try XCTUnwrap(SavedSearchSnapshot.shortlist(named: "  Follow up  ", from: [second, second, first]))
        XCTAssertNotEqual(shortlist.id, original.id)
        XCTAssertEqual(shortlist.name, "Follow up")
        XCTAssertEqual(shortlist.jobs.map(\.id), ["second", "first"])
        XCTAssertEqual(original.jobs.map(\.id), ["first", "second"])
        XCTAssertNil(SavedSearchSnapshot.shortlist(named: " ", from: [first]))
        XCTAssertNil(SavedSearchSnapshot.shortlist(named: "Empty", from: []))
    }

    func testRecentArchiveHistoryMigratesOldKeyAndKeepsFiveUniqueSnapshots() {
        let former = UUID()
        var history = ArchiveOpenHistory(stored: "", previous: former.uuidString)
        XCTAssertEqual(history.ids, [former])
        let opened = (1...6).map { _ in UUID() }
        for id in opened { history.opened(id) }
        XCTAssertEqual(history.ids, Array(opened.reversed().prefix(5)))
        history.opened(opened[3])
        XCTAssertEqual(history.ids.first, opened[3])
        XCTAssertEqual(history.ids.count, 5)
        history.remove(opened[3])
        history.retain(Set([opened[4], opened[5]]))
        XCTAssertEqual(ArchiveOpenHistory(stored: history.encoded).ids, [opened[5], opened[4]])
    }

    func testNextAchievementPrefersSameCategoryAfterCompletionAndFallsBack() {
        let completed = Achievement(id: "done", icon: "star", name: "Done", desc: "", goal: 2, have: 2, unlocked: Date(), group: "Searching")
        let related = Achievement(id: "related", icon: "star", name: "Related", desc: "", goal: 5, have: 2, unlocked: nil, group: "Searching")
        let unrelated = Achievement(id: "outside", icon: "star", name: "Outside", desc: "", goal: 5, have: 4, unlocked: nil, group: "Applying")
        XCTAssertEqual(nextAchievementGoal(after: completed, in: [completed, unrelated, related])?.id, related.id)
        XCTAssertEqual(nextAchievementGoal(after: completed, in: [completed, unrelated])?.id, unrelated.id)
        XCTAssertNil(nextAchievementGoal(after: related, in: [unrelated]))
        XCTAssertNil(nextAchievementGoal(after: completed, in: [completed]))
    }

    func testArchivePinTogglingPreservesOtherPinsAndRecoversMalformedData() {
        let first = UUID(), second = UUID()
        let old = ArchiveSnapshotPins.toggling(first, in: Data("invalid".utf8))
        let both = ArchiveSnapshotPins.toggling(second, in: old)
        XCTAssertEqual(ArchiveSnapshotPins.ids(in: both), Set([first, second]))
        XCTAssertEqual(ArchiveSnapshotPins.ids(in: ArchiveSnapshotPins.toggling(first, in: both)), Set([second]))
    }

    func testGoalShortcutsOnlyRouteMappedUnfinishedBadges() {
        func badge(_ id: String, earned: Bool = false) -> Achievement {
            Achievement(id: id, icon: "star", name: id, desc: "", goal: 3, have: 1, unlocked: earned ? Date() : nil)
        }
        XCTAssertEqual(badge("comparisonexport-3").goalActionPage, .jobs)
        XCTAssertEqual(badge("checks-5").goalActionPage, .check)
        XCTAssertEqual(badge("carefulresearch-3").goalActionPage, .check)
        XCTAssertEqual(badge("saved-5").goalActionPage, .saved)
        XCTAssertEqual(AchievementListMode.actionable.badges(in: [badge("saved-5"), badge("unknown-1"), badge("checks-5", earned: true)]).map(\.id), ["saved-5"])
        XCTAssertEqual(badge("interviewnotes-2").goalActionPage, .applied)
        XCTAssertNil(badge("checks-5", earned: true).goalActionPage)
        XCTAssertNil(badge("unknown-1").goalActionPage)
    }
}
