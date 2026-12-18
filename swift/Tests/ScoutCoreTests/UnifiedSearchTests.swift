import XCTest
@testable import ScoutCore

final class UnifiedSearchTests: XCTestCase {
    func testDecisionShortcutsHonorObservedDatesDirectLinksAndEligibility() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func checkedQuery(_ text: String) throws -> JobQuery {
            let shortcut = try XCTUnwrap(ResultShortcut.examples.first { $0.query == text })
            return JobQuery(shortcut.query, now: now)
        }

        var job = Job(id: "shortcut-fixture", title: "Support associate", company: "Example")
        job.closes = now.addingTimeInterval(7_200)
        job.followUrl = "https://example.com/careers/apply"
        let deadline = try checkedQuery("closing:3d has:direct")
        XCTAssertTrue(deadline.matches(job, text: { "" }))
        job.followUrl = ""
        XCTAssertFalse(deadline.matches(job, text: { "" }))

        let observed = try checkedQuery("seen:24h -is:retained -is:expired")
        job.firstSeen = now.addingTimeInterval(-3_600)
        XCTAssertTrue(observed.matches(job, text: { "" }))
        job.note = cachedBoardNote
        XCTAssertFalse(observed.matches(job, text: { "" }))

        let nationwide = try checkedQuery("mode:remote is:nationwide -is:expired")
        job.workMode = .remote
        job.scope = "US-wide"
        XCTAssertTrue(nationwide.matches(job, text: { "" }))
        job.eligibleStateCodes = ["GA"]
        XCTAssertFalse(nationwide.matches(job, text: { "" }))
    }

    func testCompletionIncludesBothCountsAndSkipsPartialScans() throws {
        XCTAssertNil(SearchSummary(total: 2, new: 1, stopped: true, problemsOnly: false))
        XCTAssertNil(SearchSummary(total: 2, new: 1, stopped: false, problemsOnly: true))
        let summary = try XCTUnwrap(SearchSummary(total: 27, new: 4, stopped: false, problemsOnly: false))
        XCTAssertEqual(summary.message, "27 jobs found · 4 new")
        XCTAssertEqual(SearchSummary(total: 0, new: 0, stopped: false, problemsOnly: false)?.message, "0 jobs found · 0 new")
        XCTAssertEqual(SearchSummary(total: 1, new: 0, stopped: false, problemsOnly: false)?.message, "1 job found · 0 new")
    }

    func testAlertBatchScoresOnceAndExcludesClosedAndHidden() {
        var a = JobAlert(name: "Chat", words: ["chat"])
        var b = JobAlert(name: "Support", words: ["support"])
        a.minMatch = 70
        b.minMatch = 75
        var job = Job(id: "eligible", title: "Chat support", company: "A")
        job.isNew = true
        var closed = Job(id: "closed", title: job.title, company: "B")
        closed.closes = .distantPast
        let hidden = Job(id: "hidden", title: job.title, company: "C")
        var calls = 0
        let matches = AlertMatches(jobs: [closed, job, hidden], alerts: [a, b], excluding: [hidden.id]) { _ in
            calls += 1
            return 80
        }
        XCTAssertEqual(matches.newCount, 1)
        XCTAssertEqual(matches.positions[a.id], [1])
        XCTAssertEqual(matches.positions[b.id], [1])
        XCTAssertEqual(calls, 1)
        a.enabled = false
        let paused = AlertMatches(jobs: [job], alerts: [a]) { _ in 90 }
        XCTAssertEqual(paused.positions[a.id], [0])
        XCTAssertEqual(paused.newCount, 0)
        XCTAssertEqual(JobAlert.titleTerms(" Chat ,email, CHAT,  ,phone "), ["Chat", "email", "phone"])
    }

    func testUnreadableArchiveDoesNotHideOtherSnapshots() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let snapshot = SavedSearchSnapshot(name: "OK", jobs: [])
        try SavedSearchArchive.save(snapshot, in: root)
        let file = root.appendingPathComponent("saved-searches/broken.json")
        try Data("broken".utf8).write(to: file)
        let report = try SavedSearchArchive.read(root, skipUnreadable: true)
        XCTAssertEqual(report.snapshots.map(\.id), [snapshot.id])
        XCTAssertEqual(report.skipped, 1)
        XCTAssertThrowsError(try SavedSearchArchive.load(in: root))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testSharedSiteCatalogRespectsArrangements() {
        XCTAssertEqual(Set(jobSites.map(\.id)).count, jobSites.count)
        XCTAssertFalse(availableSites([.office]).contains { $0.remoteOnly })
        XCTAssertTrue(availableSites([.remote]).contains { $0.name == "Indeed" })
        let link = siteSearchURL("example.com", "chat & email", 7, modes: [.hybrid], states: ["Georgia", "Ohio"])
        XCTAssertTrue(link.contains("Georgia") && link.contains("Ohio") && link.contains("qdr:w"))
    }

    func testSharedSiteSearchFindsMultipleTermsAndEmployerPlatforms() {
        let all = availableSites([.office], matching: "career pages employer")
        XCTAssertTrue(all.contains { $0.name == "Greenhouse career pages" })
        XCTAssertTrue(all.contains { $0.name == "Workday career pages" })
        XCTAssertTrue(availableSites([.remote], matching: "medical coding").contains { $0.name == "AAPC Healthcare Careers" })
        XCTAssertTrue(availableSites([.office], matching: "remote-only").isEmpty)
        XCTAssertTrue(isJobBoard("https://jobs.aapc.com/jobs/1"))
    }

    func testSiteGoalSurvivesCounterChange() {
        var state = AppState()
        state.bump(Counter.sitesOpened)
        state.bump(Counter.saved)
        _ = achievements(&state)
        XCTAssertNotNil(state.unlocked["site-shortlist-1"])
        state.counters.removeAll()
        _ = achievements(&state)
        XCTAssertNotNil(state.unlocked["site-shortlist-1"])
    }
}
