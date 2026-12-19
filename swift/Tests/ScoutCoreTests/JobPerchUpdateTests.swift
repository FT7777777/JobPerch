import XCTest
@testable import ScoutCore

final class JobPerchUpdateTests: XCTestCase {
    func testSidebarRestoration() {
        for page in PerchPage.allCases {
            XCTAssertEqual(PerchPage.launchPage(last: page.sidebarParent.key, fallback: "today"), page.sidebarParent)
        }
        XCTAssertEqual(PerchPage.launchPage(last: nil, fallback: "jobs"), .jobs)
        XCTAssertEqual(PerchPage.launchPage(last: "removed", fallback: "saved"), .saved)
        XCTAssertEqual(PerchPage.launchPage(last: "add", fallback: "unknown"), .today)
    }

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
        var j = Job(id: "a", title: "Support", company: "Acme")
        j.summary = "Review billing invoices."
        var calls = 0
        func text() -> String { calls += 1; return jobSearchText(j) }
        XCTAssertTrue(JobQuery("company:acme").matches(j, text: text))
        XCTAssertEqual(calls, 0)
        XCTAssertTrue(JobQuery("acme support").matches(j, text: text))
        XCTAssertFalse(JobQuery("-support").matches(j, text: text))
        XCTAssertEqual(calls, 0)
        XCTAssertTrue(JobQuery("billing invoices").matches(j, text: text))
        XCTAssertEqual(calls, 1)
    }

    func testBroadExclusionsSkipDetailsWhenTitleOrEmployerAlreadyDisqualify() {
        var listing = Job(id: "sales", title: "Sales Agent", company: "Acme")
        listing.summary = "Manage the Zendesk customer queue."
        func assertNoDetailLookup(_ query: String) {
            XCTAssertFalse(JobQuery(query).matches(listing) {
                XCTFail("A known exclusion should avoid full posting text")
                return ""
            })
        }
        assertNoDetailLookup("zendesk -sales")
        assertNoDetailLookup("zendesk -marketing|acme")

        listing.title = "Support Agent"
        XCTAssertTrue(jobMatchesQuery(listing, "zendesk -sales"))
        XCTAssertFalse(jobMatchesQuery(listing, #"support -"customer queue""#))
    }

    func testStateQueriesMatchEligibilityNotOfficeText() {
        var job = Job(id: "a", title: "Claims Processor", company: "Acme")
        job.workMode = .remote
        job.location = "HQ: Atlanta, GA"
        job.eligibleStateCodes = ["NY", "NC"]
        func match(_ query: String) -> Bool {
            JobQuery(query).matches(job) {
                XCTFail("An eligibility query should not read the full normalized text")
                return ""
            }
        }
        XCTAssertTrue(match(#"mode:remote state:ny|"north carolina""#))
        XCTAssertTrue(match(#"state:"new york" -state:ga"#))
        XCTAssertTrue(match("state:ny state:nc"))
        XCTAssertFalse(match("state:ga"))
        XCTAssertFalse(match("-state:nc"))
        XCTAssertFalse(match("state:invalid"))
        XCTAssertFalse(match("-state:invalid"))
        XCTAssertTrue(match("location:atlanta"))

        job.eligibleStateCodes = nil
        job.scope = "New York"
        job.location = "Remote (NY)"
        XCTAssertTrue(match("state:ny"))
        XCTAssertFalse(match("state:ga"))
    }

    func testSeenWindowUsesDiscoveryTimeNotSourcePostingTime() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var olderPosting = Job(id: "older-posting", title: "Claims", company: "Acme")
        olderPosting.posted = now.addingTimeInterval(-10 * 86_400)
        olderPosting.firstSeen = now.addingTimeInterval(-23 * 3_600)
        var undatedPosting = Job(id: "undated", title: "Claims", company: "Acme")
        undatedPosting.firstSeen = now
        let noDiscoveryDate = Job(id: "no-discovery-date", title: "Claims", company: "Acme")
        var futureDiscoveryDate = Job(id: "future", title: "Claims", company: "Acme")
        futureDiscoveryDate.firstSeen = now.addingTimeInterval(1)
        let index = JobResultIndex([olderPosting, undatedPosting, noDiscoveryDate, futureDiscoveryDate], profile: nil)

        let recent = try await index.results(query: "seen:24h", bestFirst: false, now: now)
        XCTAssertEqual(recent.map(\.id), ["older-posting", "undated"])
        let notRecent = try await index.results(query: "-seen:24h", bestFirst: false, now: now)
        XCTAssertEqual(notRecent.map(\.id), ["no-discovery-date", "future"])
        let postedRecently = try await index.results(query: "seen:24h posted:7d", bestFirst: false, now: now)
        XCTAssertTrue(postedRecently.isEmpty)
        _ = try await index.results(query: "seen:24h", bestFirst: false, now: now)
        let rolledForward = try await index.results(query: "seen:24h", bestFirst: false, now: now.addingTimeInterval(2 * 3_600))
        XCTAssertEqual(rolledForward.map(\.id), ["undated", "future"])
    }

    func testRetainedFilterUsesPartialSourceMarkerWithoutReadingPostingText() async throws {
        var retained = Job(id: "retained", title: "Support", company: "Acme")
        retained.note = "Source note. " + cachedBoardNote
        var fresh = Job(id: "fresh", title: "Support", company: "Acme")
        fresh.isNew = true
        var unrelated = Job(id: "other", title: "Support", company: "Acme")
        unrelated.note = "Confirm availability before applying."
        let index = JobResultIndex([retained, fresh, unrelated], profile: nil)
        let previous = try await index.results(query: "is:retained", bestFirst: false)
        XCTAssertEqual(previous.map(\.id), ["retained"])
        let withoutPrevious = try await index.results(query: "-is:retained", bestFirst: false)
        XCTAssertEqual(withoutPrevious.map(\.id), ["fresh", "other"])
        let newOrRetained = try await index.results(query: "is:new|retained", bestFirst: false)
        XCTAssertEqual(newOrRetained.map(\.id), ["retained", "fresh"])
        let counts = await index.cachedCounts
        XCTAssertEqual(counts.texts, 0)
    }

    func testNationwideQueryRequiresRemoteAndCompleteStateCoverage() async throws {
        var wide = Job(id: "wide", title: "Support", company: "Acme")
        wide.eligibleStateCodes = usStates.map(\.code)
        var limited = Job(id: "limited", title: "Support", company: "Acme")
        limited.scope = "US-wide" // Structured coverage must win over a stale label.
        limited.eligibleStateCodes = wide.eligibleStateCodes?.filter { $0 != "GA" }
        var office = Job(id: "office", title: "Support", company: "Acme")
        office.workMode = .office
        office.eligibleStateCodes = wide.eligibleStateCodes
        var legacy = Job(id: "legacy", title: "Support", company: "Acme")
        legacy.scope = "US-wide"
        let index = JobResultIndex([wide, limited, office, legacy], profile: nil)
        let nationwide = try await index.results(query: "mode:remote is:nationwide", bestFirst: false)
        XCTAssertEqual(nationwide.map(\.id), ["wide", "legacy"])
        let notNationwide = try await index.results(query: "-is:nationwide", bestFirst: false)
        XCTAssertEqual(notNationwide.map(\.id), ["limited", "office"])
        let counts = await index.cachedCounts
        XCTAssertEqual(counts.texts, 0)
    }

    func testSearchBenefitFlagsUseStructuredSignalsWithoutLoadingDescriptions() {
        var job = Job(id: "a", title: "Support", company: "Acme")
        job.summary = "Bring your own equipment. No health insurance."
        func match(_ query: String) -> Bool {
            JobQuery(query).matches(job) {
                XCTFail("Structured flags should not load description text")
                return ""
            }
        }
        XCTAssertFalse(match("mode:remote has:equipment|healthinsurance"))
        job.reqs.setup = ["Equipment provided"]
        XCTAssertTrue(match("has:equipment|healthinsurance"))
        XCTAssertTrue(match("has:equipment -has:healthinsurance"))
        job.reqs.benefits = ["Health insurance"]
        XCTAssertTrue(match("has:equipment has:healthinsurance"))
        XCTAssertFalse(match("has:pto|paidtraining|retirement"))
        job.reqs.benefits += ["Paid time off", "Paid training"]
        XCTAssertTrue(match("has:pto has:paidtraining -has:retirement"))
        XCTAssertTrue(match("has:retirement|pto"))
        job.reqs.benefits = ["401(k)"]
        XCTAssertTrue(match("has:retirement -has:pto -has:paidtraining"))
        job.reqs.benefits = ["Health insurance"]
        XCTAssertFalse(match("-has:equipment|healthinsurance"))
        XCTAssertTrue(match("has:unknownflag|equipment"))
        XCTAssertFalse(match("has:unknownflag"))
    }

    func testQuotedPhrasesStayInsideOneField() {
        var job = Job(id: "a", title: "Customer", company: "Service Group")
        job.summary = "Coordinate claims."
        job.snippet = "Training provided."
        XCTAssertFalse(jobMatchesQuery(job, #""customer service""#))
        XCTAssertFalse(jobMatchesQuery(job, #""claims training""#))
        XCTAssertTrue(jobMatchesQuery(job, "customer service"))
        XCTAssertTrue(jobMatchesQuery(job, #"customer -"claims training""#))
        job.title = "Customer\n    Sèrvice Representative"
        XCTAssertTrue(jobMatchesQuery(job, #""customer service""#))
        XCTAssertTrue(jobMatchesQuery(job, #"title:"customer   service""#))
        XCTAssertFalse(jobMatchesQuery(job, #"customer -"customer service""#))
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

extension JobPerchUpdateTests {
    func testEitherToolIsEnoughAndBothDoNotDoubleScore() {
        var j = Job(id: "pair", title: "Support", company: "Example")
        j.skills = ["HubSpot", "Salesforce", "Excel"]
        j.asks = ["Salesforce or HubSpot required", "Excel preferred"]
        var p = ResumeProfile()
        let neither = matchJob(j, p)
        XCTAssertTrue(neither.gaps.contains { $0.contains("required skills") && $0.contains("Salesforce or HubSpot") })
        p.skills = ["HubSpot"]
        let one = matchJob(j, p)
        XCTAssertGreaterThan(one.percent, neither.percent)
        XCTAssertFalse(one.gaps.contains { $0.contains("Salesforce") })
        XCTAssertTrue(one.good.contains { $0.contains("through HubSpot") })
        p.skills.append("Salesforce")
        XCTAssertEqual(one.percent, matchJob(j, p).percent)
        p.skills = ["HubSpot"]
        j.asks.append("Salesforce required")
        XCTAssertTrue(matchJob(j, p).gaps.contains { $0.contains("required skills") && $0.contains("Salesforce") })
        j.asks = ["Salesforce or HubSpot and Excel required"]
        XCTAssertFalse(matchJob(j, p).good.contains { $0.contains("through HubSpot") })
    }

    func testScopedChoicesAndNegativeGroups() {
        var j = Job(id: "j", title: "Billing Clerk", company: "Example")
        j.jobType = "Part-time"
        j.location = "Atlanta, GA"
        j.reqs.benefits = ["401(k)", "Health insurance"]
        j.reqs.schedule = ["Night shift"]
        j.summary = "Denver office"
        XCTAssertTrue(jobMatchesQuery(j, #"title:claims|billing location:atlanta benefit:"health insurance" type:parttime -schedule:weekends"#))
        XCTAssertFalse(jobMatchesQuery(j, "location:denver"))
        XCTAssertFalse(jobMatchesQuery(j, "benefit:401k -schedule:weekends|night"))
        XCTAssertFalse(jobMatchesQuery(j, "title:support|sales"))
        XCTAssertTrue(jobMatchesQuery(j, "denver|houston billing"))
    }

    func testCachedRowsAndMinimum() async throws {
        var p = ResumeProfile()
        p.categories = [Cat.service]
        p.skills = ["Excel"]
        var strong = Job(id: "1", title: "Support", company: "Acme")
        strong.skills = ["Excel"]
        strong.category = Cat.service
        strong.summary = "Prepare monthly reports."
        var weak = Job(id: "2", title: "Clerk", company: "Other")
        weak.skills = ["Tableau"]
        weak.summary = "Organize and file monthly reports."
        let index = JobResultIndex([weak, strong], profile: p)
        let first = try await index.results(query: "company:acme", bestFirst: true)
        XCTAssertEqual(first.map(\.id), ["1"])
        let before = await index.cachedCounts
        XCTAssertEqual(before.texts, 0)
        XCTAssertEqual(before.scores, 1)
        let sorted = try await index.results(query: "clerk|support", bestFirst: true)
        XCTAssertEqual(sorted.map(\.id), ["1", "2"])
        let filtered = try await index.results(query: "support|clerk", bestFirst: false, minimum: matchJob(strong, p).percent)
        XCTAssertEqual(filtered.map(\.id), ["1"])
        let after = await index.cachedCounts
        XCTAssertEqual(after.texts, 0)
        XCTAssertEqual(after.scores, 2)
        let description = try await index.results(query: "reports", bestFirst: false)
        XCTAssertEqual(description.map(\.id), ["2", "1"])
        let withDescriptions = await index.cachedCounts
        XCTAssertEqual(withDescriptions.texts, 2)
        let unranked = try await JobResultIndex([weak, strong], profile: nil).results(query: "", bestFirst: true, minimum: 90)
        XCTAssertEqual(unranked.map(\.id), ["2", "1"])
    }

    func testPreparedAlertsSkipUnneededScoring() {
        var a = JobAlert(words: ["  SUPPORT "], minStars: 3)
        let j = Job(id: "id", title: "Support", company: "Acme")
        a.minMatch = 75
        XCTAssertFalse(a.prepared().matches(j) { XCTFail("Excluded by stars"); return 100 })
        a.minStars = 0
        XCTAssertTrue(a.prepared().matches(j) { 75 })
        XCTAssertFalse(a.prepared().matches(j) { 74 })
        XCTAssertTrue(a.prepared().matches(j) { nil })
        a.minMatch = 0
        XCTAssertTrue(a.prepared().matches(j) { XCTFail("No threshold"); return 0 })
    }

    func testTimeAndInterviewMilestones() {
        let now = Date()
        var job = Job(id: "a", title: "Support", company: "Acme")
        job.closes = now.addingTimeInterval(48 * 3600)
        job.firstSeen = now.addingTimeInterval(5)
        var state = AppState()
        state.tracker[job.id] = Tracked(job: job, notes: "Ask about shifts", applied: now)
        state.tracker[job.id]?.interviewAt = now.addingTimeInterval(3600)
        let stats = computeStats(state, now: now)
        XCTAssertEqual(stats.quick, 0)
        let result = achievements(&state, now: now)
        XCTAssertTrue(result.fresh.contains { $0.id == "ahead-1" })
        XCTAssertTrue(result.fresh.contains { $0.id == "interviewnotes-1" })
        let next = nextMilestones(result.all, limit: 3)
        XCTAssertEqual(next.count, 3)
        XCTAssertTrue(next.allSatisfy { $0.unlocked == nil })
        state.tracker[job.id]?.job.closes = now.addingTimeInterval(47 * 3600)
        XCTAssertEqual(computeStats(state).earlySubmissions, 0)
        XCTAssertTrue(achievements(&state).fresh.isEmpty)
    }
}

extension JobPerchUpdateTests {
    func testPayAndModeFilters() {
        var job = Job(id: "1", title: "Support", company: "Remote Staffing")
        job.workMode = .office
        XCTAssertFalse(jobMatchesQuery(job, "mode:remote"))
        XCTAssertFalse(jobMatchesQuery(job, "maxpay:30"))
        job.payHourly = 20.50
        XCTAssertTrue(jobMatchesQuery(job, "mode:hybrid|onsite minpay:$20.50 maxpay:21"))
        XCTAssertFalse(jobMatchesQuery(job, "minpay:20.51"))
        XCTAssertFalse(jobMatchesQuery(job, "-mode:in-office"))
        XCTAssertFalse(JobQuery("support mode:wfh").matches(job) { XCTFail("Read a rejected posting"); return "" })
        XCTAssertFalse(JobQuery("support minpay:23").matches(job) { XCTFail("Read a rejected posting"); return "" })
    }

    func testSupportEvidenceIsDirectional() {
        XCTAssertTrue(findSkills("Customer support in contact-centres").contains("Call center"))
        XCTAssertTrue(findSkills("Customer support").contains("Customer service"))
        var job = Job(id: "1", title: "Representative", company: "Acme")
        job.skills = ["Customer service"]
        var profile = ResumeProfile()
        let absent = matchJob(job, profile)
        profile.skills = ["Inbound calls"]
        let partial = matchJob(job, profile)
        profile.skills = ["Customer support"]
        let exact = matchJob(job, profile)
        XCTAssertGreaterThan(exact.percent, partial.percent)
        XCTAssertGreaterThan(partial.percent, absent.percent)
        job.skills = ["Inbound calls"]
        XCTAssertTrue(matchJob(job, profile).gaps.contains { $0.contains("Inbound calls") })
    }

    func testArrangementBadgesStaySeparate() {
        var state = AppState()
        for mode in WorkMode.allCases {
            var job = Job(id: mode.rawValue, title: "Support", company: "Acme")
            job.workMode = mode
            state.tracker[job.id] = Tracked(job: job)
        }
        let earned = achievements(&state).fresh.filter { $0.id.hasPrefix("arrangement-") }
        XCTAssertEqual(earned.count, 3)
        XCTAssertTrue(earned.allSatisfy { $0.goal == 1 })
        XCTAssertTrue(achievements(&state).fresh.isEmpty)
    }
}

extension JobPerchUpdateTests {
    func testFreshnessAndDeadlineWindows() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var j = Job(id: "a", title: "Analyst", company: "Example")
        func matches(_ q: String) -> Bool {
            JobQuery(q, now: now).matches(j) { XCTFail("Unneeded full-text lookup"); return "" }
        }
        XCTAssertFalse(matches("posted:24h"))
        XCTAssertFalse(matches("closing:7d"))
        XCTAssertTrue(matches("-closing:7d"))
        j.posted = now.addingTimeInterval(-86400)
        j.closes = now.addingTimeInterval(7 * 86400)
        j.source = "Greenhouse"
        j.reqs.setup = ["Equipment provided"]
        XCTAssertTrue(matches("posted:24h closing:7d source:greenhouse setup:equipment"))
        XCTAssertFalse(matches("posted:23h"))
        XCTAssertFalse(matches("closing:6d"))
        j.posted = now.addingTimeInterval(1)
        j.closes = now.addingTimeInterval(-1)
        XCTAssertFalse(matches("posted:2d"))
        XCTAssertFalse(matches("closing:1d"))
    }

    func testSpecificOfficeToolsAndPartialEvidence() {
        let p = resumeProfile("Skills\nGoogle Sheets, VLOOKUP, pivot tables")
        XCTAssertTrue(p.skills.contains("Google Sheets"))
        XCTAssertTrue(p.skills.contains("VLOOKUP"))
        XCTAssertTrue(p.skills.contains("Pivot tables"))
        var j = Job(id: "1", title: "Analyst", company: "A")
        j.skills = findSkills("Google Docs required")
        let unrelated = matchJob(j, p)
        j.skills = ["Google Workspace"]
        j.asks = ["Google Workspace required"]
        let related = matchJob(j, p)
        XCTAssertTrue(related.gaps.contains { $0.contains("Verify the required skill") })
        XCTAssertGreaterThan(related.percent, unrelated.percent)
        j.skills = ["Google Sheets"]
        j.asks = ["Google Sheets required"]
        XCTAssertGreaterThan(matchJob(j, p).percent, related.percent)
        XCTAssertTrue(findSkills("Google Slides, PowerPoint, XLOOKUP").contains("Google Slides"))
    }

    func testFreshAndOrganizedBadges() {
        let now = Date()
        var s = AppState()
        var j = Job(id: "fresh", title: "Analyst", company: "A")
        j.posted = now.addingTimeInterval(-48 * 3600)
        s.tracker[j.id] = Tracked(job: j, notes: "Ask about hours", applied: now)
        s.tracker[j.id]?.interviewAt = now.addingTimeInterval(86400)
        XCTAssertEqual(computeStats(s).documentedInterviews, 0)
        s.tracker[j.id]?.followedUp = true
        let fresh = achievements(&s).fresh.map(\.id)
        XCTAssertTrue(fresh.contains("freshposting-1"))
        XCTAssertTrue(fresh.contains("interviewtrail-1"))
        s.tracker[j.id]?.job.posted = now.addingTimeInterval(1)
        XCTAssertEqual(computeStats(s).recentApplications, 0)
        XCTAssertFalse(competition(s.tracker[j.id]!.job, now: now).why.contains { $0.contains("last day") })
        XCTAssertTrue(achievements(&s).fresh.isEmpty)
    }
}

extension JobPerchUpdateTests {
    func testMixedEducationClauses() {
        var p = ResumeProfile()
        p.education = "bachelor"
        var j = Job(id: "1", title: "Analyst", company: "Example")
        j.degree = "Degree required"
        j.snippet = "Bachelor's degree required, master's preferred."
        let meets = matchJob(j, p)
        XCTAssertFalse(meets.gaps.contains { $0.contains("degree level") })
        j.snippet = "Bachelor's preferred. Master's degree required."
        XCTAssertLessThan(matchJob(j, p).percent, meets.percent)
        j.snippet = "MBA preferred"
        j.asks = ["Associate degree required"]
        p.education = "associate"
        XCTAssertEqual(matchJob(j, p).percent, meets.percent)
    }

    func testQuotedAlternativesAndDegreeFilters() {
        var j = Job(id: "1", title: "Member Support Specialist", company: "Acme Health")
        j.degree = "No degree required"
        j.reqs.experience = ["Entry level"]
        XCTAssertTrue(jobMatchesQuery(j, #"title:"customer service"|"member support" degree:none experience:"entry level""#))
        XCTAssertTrue(jobMatchesQuery(j, "company:Other|“Acme Health” -degree:required"))
        XCTAssertFalse(jobMatchesQuery(j, #"title:"customer service"|"acme health""#))
        XCTAssertFalse(jobMatchesQuery(j, #"-title:"sales lead"|"member support""#))
        XCTAssertFalse(jobMatchesQuery(j, "degree:required"))
        j.degree = "Degree not stated"
        XCTAssertTrue(jobMatchesQuery(j, "degree:unknown"))
        XCTAssertFalse(jobMatchesQuery(j, "degree:none"))
    }

    func testRankChangesReuseOnlyTimelessFilters() async throws {
        var j = Job(id: "1", title: "Support", company: "Acme")
        j.posted = Date().addingTimeInterval(-500)
        let index = JobResultIndex([j], profile: ResumeProfile())
        let first = try await index.results(query: "support", bestFirst: false, minimum: 100)
        XCTAssertTrue(first.isEmpty)
        let second = try await index.results(query: "support", bestFirst: true)
        XCTAssertEqual(second.map(\.id), ["1"])
        let passes = await index.filterPasses
        XCTAssertEqual(passes, 1)
        for _ in 0..<2 { _ = try await index.results(query: "posted:24h", bestFirst: false) }
        let total = await index.filterPasses
        XCTAssertEqual(total, 3)
    }

    func testUniqueEmployerAndDayProgress() {
        var state = AppState()
        let today = Date()
        for (i, name) in ["Acme", " ACME ", "Beta"].enumerated() {
            let job = Job(id: String(i), title: "Support", company: name)
            let date = Calendar.current.date(byAdding: .day, value: i == 2 ? -1 : 0, to: today)!
            var entry = Tracked(job: job, notes: "Called", applied: date)
            entry.followedUp = true
            state.tracker[job.id] = entry
        }
        let stats = computeStats(state)
        XCTAssertEqual(stats.employersFollowedUp, 2)
        XCTAssertEqual(stats.organizedDays, 2)
        let result = achievements(&state)
        XCTAssertTrue(result.fresh.contains { $0.id == "followcompanies-2" })
        XCTAssertTrue(result.fresh.contains { $0.id == "noteddays-2" })
        let next = nextMilestones(result.all)
        XCTAssertEqual(Set(next.map(\.group)).count, 4)
        XCTAssertTrue(achievements(&state).fresh.isEmpty)
    }
}

extension JobPerchUpdateTests {
    func testOptionalExperienceAndRequiredMinimum() {
        var profile = ResumeProfile()
        profile.years = 1
        var job = Job(id: "job", title: "Support Agent", company: "A")
        job.reqs = jobRequirements("5 years of experience preferred. 6 months of experience required.")
        XCTAssertEqual(statedExperienceMonths(job), 6)
        XCTAssertTrue(job.reqs.experience.contains("Preferred: 5+ years of experience"))
        let fit = matchJob(job, profile)
        XCTAssertTrue(fit.gaps.contains { $0.contains("(optional)") })
        XCTAssertFalse(starParts(job, direct: true).flatMap(\.bad).contains { $0.contains("5+ years") })
        job.reqs = jobRequirements("5 years of experience required.")
        XCTAssertLessThan(matchJob(job, profile).percent, fit.percent)
        job.reqs = jobRequirements("Preferred: 3 years of experience")
        XCTAssertNil(statedExperienceMonths(job))
        XCTAssertFalse(jobMatchesQuery(job, "maxexp:1y"))
        XCTAssertFalse(starParts(job, direct: true).flatMap(\.good).contains { $0.contains("No experience") })
    }

    func testDurationAndApplicationFilters() {
        var j = Job(id: "j", title: "Billing", company: "B")
        j.reqs = jobRequirements("18-24 months of billing experience.")
        j.applyMins = 10
        XCTAssertTrue(jobMatchesQuery(j, "maxexp:18m maxapply:10"))
        XCTAssertFalse(jobMatchesQuery(j, "maxexp:1y"))
        XCTAssertFalse(jobMatchesQuery(j, "maxapply:9m"))
        XCTAssertTrue(jobMatchesQuery(j, "maxexp:2"))
        j.reqs = jobRequirements("0–2 years of experience")
        XCTAssertTrue(jobMatchesQuery(j, "maxexp:0"))
        j.applyMins = 0
        XCTAssertFalse(jobMatchesQuery(j, "maxapply:15"))
        j.reqs = jobRequirements("Entry level")
        XCTAssertFalse(jobMatchesQuery(j, "maxexp:0"))
        j.reqs = jobRequirements("No experience required. 24 months of experience preferred.")
        XCTAssertTrue(jobMatchesQuery(j, "maxexp:0"))
    }

    func testMondayWeeksCountDaysAndAllowBreaks() throws {
        var state = AppState()
        let cal = Calendar.current
        let monday = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 12)))
        for (index, offset) in [0, 0, 6, 14].enumerated() {
            let j = Job(id: String(index), title: "Sales", company: "A")
            state.tracker[j.id] = Tracked(job: j, applied: try XCTUnwrap(cal.date(byAdding: .day, value: offset, to: monday)))
        }
        let stats = computeStats(state, now: monday.addingTimeInterval(15 * 86400))
        XCTAssertEqual(stats.bestWeek, 3)
        XCTAssertEqual(stats.activeWeeks, 2)
        XCTAssertEqual(stats.steadyWeeks, 1)
        XCTAssertEqual(stats.weekStreak, 1)
        let ids = achievements(&state).fresh.map(\.id)
        XCTAssertTrue(ids.contains("activeweeks-2"))
        XCTAssertTrue(ids.contains("steadyweeks-1"))
        XCTAssertTrue(achievements(&state).fresh.isEmpty)
    }
}

extension JobPerchUpdateTests {
    func testKeepTitleEvidenceTogether() throws {
        let job = Job(id: "a", title: "Medical Billing Specialist", company: "A")
        var split = ResumeProfile()
        split.titleWords = ["medical", "billing", "clerk", "receptionist"]
        split.roleTitleTerms = [["medical", "receptionist"], ["billing", "clerk"]]
        var together = split
        together.roleTitleTerms = [["medical", "billing"]]
        let score = matchJob(job, together).percent
        XCTAssertGreaterThan(score, matchJob(job, split).percent)
        together.roleTitleTerms = nil
        XCTAssertEqual(matchJob(job, together).percent, score)
        let extracted = resumeProfile("WORK EXPERIENCE\nCustomer Service Representative | Acme\nMedical Billing Specialist | Health Co")
        XCTAssertEqual(extracted.roleTitleTerms?.count, 2)
        XCTAssertEqual(try JSONDecoder().decode(ResumeProfile.self, from: JSONEncoder().encode(extracted)), extracted)
    }

    func testStructuredFlagsRequireEvidence() {
        let now = Date()
        var j = Job(id: "1", title: "New benefits", company: "Pay")
        j.reqs.benefits = ["No benefits"]
        func check(_ q: String) -> Bool {
            JobQuery(q, now: now).matches(j) { XCTFail("No description should be loaded"); return "" }
        }
        XCTAssertFalse(check("has:benefits|pay"))
        XCTAssertFalse(check("is:new"))
        XCTAssertTrue(check("-is:expired"))
        j.isNew = true
        j.pay = "$20 per hour"
        j.reqs.benefits = ["Paid leave"]
        XCTAssertTrue(check("is:new has:pay has:benefits -is:expired"))
        j.closes = now.addingTimeInterval(-10)
        XCTAssertTrue(check("is:expired has:deadline"))
        XCTAssertFalse(check("-is:expired"))
        XCTAssertTrue(JobQuery("-is:expired").timeSensitive)
    }

    func testNarrowingRestoresExcludedResults() async throws {
        let jobs = ["Billing", "Billboard", "Sales"].map { Job(id: $0, title: $0, company: "A") }
        let index = JobResultIndex(jobs, profile: nil)
        func ids(_ query: String) async throws -> [String] {
            try await index.results(query: query, bestFirst: false).map(\.id)
        }
        let initial = try await ids("bill")
        XCTAssertEqual(initial, ["Billing", "Billboard"])
        let narrow = try await ids("billing")
        let scanned = await index.lastExamined
        XCTAssertEqual(scanned, 2)
        XCTAssertEqual(narrow, ["Billing"])
        let expanded = try await ids("billing|sales")
        XCTAssertEqual(expanded, ["Billing", "Sales"])
        _ = try await ids("billing")
        let back = try await ids("bill")
        XCTAssertEqual(back, initial)
        let excluded = try await ids("-bill")
        XCTAssertEqual(excluded, ["Sales"])
        let changed = try await ids("-billing")
        XCTAssertEqual(changed, ["Billboard", "Sales"])
    }

    func testBadgeSearchAndOneAway() {
        let badge = Achievement(id: "a", icon: "star", name: "Keep It Going", desc: "Add notes", goal: 4, have: 3, unlocked: nil, group: "Applying")
        let earned = Achievement(id: "b", icon: "star", name: "First", desc: "Earn it", goal: 1, have: 0, unlocked: Date())
        XCTAssertTrue(badge.oneAway)
        XCTAssertFalse(earned.oneAway)
        XCTAssertEqual(searchBadges([badge, earned], query: "NOTES applying keep"), [badge])
        XCTAssertEqual(searchBadges([badge, earned], query: "  "), [badge, earned])
        XCTAssertTrue(searchBadges([badge], query: "applying interview").isEmpty)
    }
}

extension JobPerchUpdateTests {
    func testSuggestionsPreferPrefixesAndFoldAccents() {
        let jobs = [
            Job(id: "1", title: "Associate Café Specialist", company: "A Café"),
            Job(id: "2", title: "Café Assistant", company: "Café Group")
        ]
        let index = JobSuggestionIndex(jobs: jobs)
        XCTAssertEqual(index.matches("cafe", limit: 1).titles, ["Café Assistant"])
        XCTAssertEqual(index.matches("cafe", limit: 1).companies, ["Café Group"])
    }

    func testArchiveComparisonCountsUniqueIDs() {
        let old = Job(id: "old", title: "Agent", company: "Example")
        let shared = Job(id: "same", title: "Support", company: "Example")
        var changed = shared
        changed.title = "Senior Support"
        let fresh = Job(id: "new", title: "Claims", company: "Example")
        let stable = Job(id: "stable", title: "Assistant", company: "Example")
        let before = SavedSearchSnapshot(name: "Before", jobs: [old, old, shared, stable, stable])
        let after = SavedSearchSnapshot(name: "After", jobs: [changed, changed, fresh, fresh, stable, stable])
        let counts = after.comparisonCounts(since: before)
        XCTAssertEqual(counts.added, 1)
        XCTAssertEqual(counts.removed, 1)
        XCTAssertEqual(counts.updated, 1)
        XCTAssertEqual(counts.retained, 2)
        XCTAssertEqual(counts[.unchanged], 1)
        XCTAssertEqual(after.compare(.unchanged, since: before).map(\.id), ["stable"])
        for type in SnapshotChange.allCases {
            XCTAssertEqual(after.compare(type, since: before).count, counts[type])
        }
    }

    func testHistoryMaintenanceRejectsFutureAndUnsafeEntries() throws {
        let now = Date()
        let address = "https://example.com/jobs"
        let entries = [
            BrowserHistoryEntry(url: address, visited: now.addingTimeInterval(-60)),
            BrowserHistoryEntry(url: address, visited: now.addingTimeInterval(-120)),
            BrowserHistoryEntry(url: "https://example.com/login", visited: now),
            BrowserHistoryEntry(url: "https://example.com/future", visited: now.addingTimeInterval(60))
        ]
        let visit = try XCTUnwrap(URL(string: "https://other.example.com/careers"))
        let updated = updatedBrowserHistory(entries, visit: visit, now: now)
        XCTAssertEqual(updated.map(\.url), [visit.absoluteString, address])
    }
}

extension JobPerchUpdateTests {
    func testRestoreRejectsCorruptResultsBeforeReplacingState() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = Store(dir: dir)
        store.write { _, state, _ in state.searches = 7 }
        let backup = try XCTUnwrap(store.backup())
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: backup) as? [String: Any])
        var files = try XCTUnwrap(json["files"] as? [String: String])
        files["results.json"] = Data("{}".utf8).base64EncodedString()
        json["files"] = files
        XCTAssertThrowsError(try store.restore(JSONSerialization.data(withJSONObject: json)))
        XCTAssertEqual(store.state.searches, 7)
    }

    func testBlankResultQuerySkipsTextMatching() async throws {
        let index = JobResultIndex([Job(id: "a", title: "Support", company: "Example")], profile: nil)
        let rows = try await index.results(query: "  ", bestFirst: false)
        let examined = await index.lastExamined
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(examined, 0)
    }
}

extension JobPerchUpdateTests {
    func testVisitedPageHistoryRequiresBothOptInsAndExcludesPrivateSession() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/jobs?tracking=1#top"))
        XCTAssertNil(browserVisitedPageAddress(url, rememberLinks: false, rememberPages: true, privateSession: false))
        XCTAssertNil(browserVisitedPageAddress(url, rememberLinks: true, rememberPages: false, privateSession: false))
        XCTAssertNil(browserVisitedPageAddress(url, rememberLinks: true, rememberPages: true, privateSession: true))
        XCTAssertEqual(browserVisitedPageAddress(url, rememberLinks: true, rememberPages: true, privateSession: false), "https://example.com/jobs")
        let login = try XCTUnwrap(URL(string: "https://example.com/login"))
        XCTAssertNil(browserVisitedPageAddress(login, rememberLinks: true, rememberPages: true, privateSession: false))
    }

    func testSearchArchiveMilestoneRequiresCompletedSaveAndExport() {
        var state = AppState()
        state.counters[Counter.searchSnapshots] = 1
        XCTAssertFalse(achievements(&state).all.contains { $0.id == "searcharchive-1" && $0.unlocked != nil })
        state.counters[Counter.searchExports] = 1
        XCTAssertTrue(achievements(&state).fresh.contains { $0.id == "searcharchive-1" })
        XCTAssertFalse(achievements(&state).fresh.contains { $0.id == "searcharchive-1" })
    }
}
