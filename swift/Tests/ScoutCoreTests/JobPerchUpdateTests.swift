import XCTest
@testable import ScoutCore

final class JobPerchUpdateTests: XCTestCase {
    func testScopedSearchAndExclusions() {
        var j = Job(id: "a", title: "Customer Service Agent", company: "Café Group")
        j.skills = ["Microsoft Excel"]
        j.summary = "Sales training and a 401(k)"
        XCTAssertTrue(jobMatchesQuery(j, #"title:"customer service" company:cafe skill:excel -title:sales 401k"#))
        XCTAssertFalse(jobMatchesQuery(j, "title:sales"))
        XCTAssertFalse(jobMatchesQuery(j, "skill:training"))
        XCTAssertFalse(jobMatchesQuery(j, "customer -sales"))
        XCTAssertFalse(jobMatchesQuery(j, #""service customer""#))
        XCTAssertTrue(jobMatchesQuery(j, "401k service"))
        XCTAssertTrue(jobMatchesQuery(j, "  "))
    }

    func testAvoidsRepeatedFullTextWork() {
        let j = Job(id: "a", title: "Support", company: "Acme")
        var calls = 0
        func text() -> String { calls += 1; return jobSearchText(j) }
        XCTAssertTrue(JobQuery("company:acme").matches(j, text: text))
        XCTAssertEqual(calls, 0)
        XCTAssertTrue(JobQuery("acme support").matches(j, text: text))
        XCTAssertEqual(calls, 1)
    }

    func testRelatedTitleVariants() {
        var profile = ResumeProfile()
        profile.titleWords = ["contact", "centre", "claims"]
        let matcher = ResumeMatcher(profile)
        let j = Job(id: "a", title: "Contact Center Claim Specialist", company: "A")
        XCTAssertEqual(matcher.match(j), matchJob(j, profile))
        profile.titleWords = ["contact"]
        XCTAssertGreaterThan(matcher.match(j).percent, matchJob(j, profile).percent)
    }

    func testMilestonesRequireSameApplicationAndUnlockOnce() {
        var state = AppState()
        let j = Job(id: "a", title: "Support", company: "Acme")
        state.tracker["a"] = Tracked(job: j, notes: "Called")
        state.tracker["b"] = Tracked(job: Job(id: "b", title: "Claims", company: "B"))
        state.tracker["b"]?.followedUp = true
        XCTAssertEqual(computeStats(state).documentedFollowUps, 0)
        state.tracker["a"]?.followedUp = true
        state.tracker["a"]?.interviewAt = Date()
        let ids = Set(achievements(&state).fresh.map(\.id))
        XCTAssertTrue(ids.contains("documented-1"))
        XCTAssertTrue(ids.contains("scheduled-1"))
        XCTAssertTrue(achievements(&state).fresh.isEmpty)
    }
}
