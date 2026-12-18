import XCTest
@testable import ScoutCore

final class WorkModeTests: XCTestCase {
    private func match(_ modes: Set<WorkMode>, _ workplace: String, _ location: String = "Atlanta, GA",
                       description: String = "Answer customer questions.") -> Job? {
        var s = Settings()
        s.categories = Categories.all
        s.homeState = "GA"
        s.requirePay = false
        s.workModes = modes
        var r = Raw(id: "job", title: "Customer Service Representative")
        r.location = location
        r.workplace = workplace
        r.desc = description
        r.url = "https://example.com/jobs/1"
        return evaluate(r, company: "Acme", saved: true, sc: ScanContext(settings: s), settings: s, isBoard: false).0
    }

    func testExplicitAttendanceRequirements() {
        var raw = Raw(id: "attendance", title: "Customer Service Representative")
        raw.location = "Atlanta, GA"
        raw.desc = "Remote work is not available."
        XCTAssertEqual(postingMode(raw), .office)
        raw.desc = "You must report daily to the office."
        XCTAssertEqual(postingMode(raw), .office)
        raw.desc = "You may work two days per week from home."
        XCTAssertEqual(postingMode(raw), .hybrid)
        raw.desc = "Remote job: No. Telework eligible: Yes."
        XCTAssertNil(postingMode(raw))
        raw.desc = "Remote job: No. Telework eligible: No."
        XCTAssertEqual(postingMode(raw), .office)
        raw.desc = "Our customers work in an office."
        XCTAssertNil(postingMode(raw))
        raw.desc = "On-site training, then fully remote."
        XCTAssertEqual(postingMode(raw), .remote)
        XCTAssertNotNil(match([.office], "", "Atlanta, GA", description: "Remote work is not available."))
        XCTAssertNil(match([.office], "", "Dallas, TX", description: "Remote work is not available."))
    }

    func testExplicitSplitDaysSchedule() {
        var raw = Raw(id: "split", title: "Customer Service Representative")
        raw.workplace = "Remote"
        raw.desc = "Schedule: 3 days onsite / 2 days remote."
        XCTAssertEqual(postingMode(raw), .hybrid)
        raw.desc = "Two days from home and three days in the office."
        XCTAssertEqual(postingMode(raw), .hybrid)
        raw.desc = "Three days of training on-site, then fully remote."
        XCTAssertEqual(postingMode(raw), .remote)
        XCTAssertNotNil(match([.hybrid], "remote", description: "Schedule: 3 days onsite / 2 days remote."))
        XCTAssertNil(match([.remote], "remote", description: "Schedule: 3 days onsite / 2 days remote."))
    }

    func testAllCombinations() throws {
        var keys = Set<String>()
        for mask in 1...7 {
            let modes = Set(WorkMode.allCases.enumerated().compactMap { (mask & (1 << $0.offset)) != 0 ? $0.element : nil })
            var settings = Settings()
            settings.workModes = modes
            keys.insert(searchKey(settings))
            let encoded = try JSONEncoder().encode(settings)
            XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: encoded).workModes, modes)
            let terms = ScanContext(settings: settings).terms(12)
            for mode in WorkMode.allCases {
                XCTAssertEqual(terms.contains(mode == .office ? "on-site" : mode.rawValue.lowercased()), modes.contains(mode))
                XCTAssertEqual(match(modes, mode.rawValue)?.workMode, modes.contains(mode) ? mode : nil)
            }
        }
        XCTAssertEqual(keys.count, 7)
    }

    func testLegacyAndLocalFiltering() throws {
        let empty = Data("{}".utf8)
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: empty).workModes, [.remote])
        XCTAssertEqual(try JSONDecoder().decode(Job.self, from: empty).workMode, .remote)
        XCTAssertNil(match([.office], "onsite", "Austin, TX"))
        XCTAssertNil(match([.hybrid], "hybrid", "United States"))
        XCTAssertNil(match([.office], ""))
        XCTAssertNil(match([.remote], "remote", description: "This position is on-site."))
        XCTAssertNotNil(match([.hybrid], "remote", description: "Three days per week in the office."))
        XCTAssertNotNil(match([.remote], "remote", description: "On-site training, then fully remote."))
        let office = try XCTUnwrap(match([.office], "on_site"))
        let hybrid = try XCTUnwrap(match([.hybrid], "Hybrid"))
        XCTAssertNotEqual(office.listingKey, hybrid.listingKey)
        XCTAssertEqual(try JSONDecoder().decode(Job.self, from: JSONEncoder().encode(office)).workMode, .office)
    }

    func testCombinedEmployerLocations() {
        XCTAssertEqual(combinedPostingLocations("", ["Austin, TX"]), "Austin, TX")
        XCTAssertEqual(combinedPostingLocations("Atlanta, GA", [" atlanta, ga ", "Austin, TX", ""]), "Atlanta, GA; Austin, TX")
        XCTAssertEqual(combinedPostingLocations("", []), "")
        XCTAssertEqual(statesIn(combinedPostingLocations("Atlanta, GA", ["Austin, TX"])), ["GA", "TX"])
        XCTAssertEqual(locationCheck("Remote - New Mexico", remoteFlag: true, state: "NM"), "New Mexico")
        XCTAssertEqual(eligibleRemoteStateCodes(location: "Remote - New Mexico", workplace: "remote", title: "Support Specialist", description: ""), ["NM"])
        XCTAssertTrue(eligibleRemoteStateCodes(location: "Remote - Mexico", workplace: "remote", title: "Support Specialist", description: "").isEmpty)
    }

    func testStructuredStateLocations() {
        XCTAssertEqual(statesIn("Atlanta, ga"), ["GA"])
        XCTAssertEqual(statesIn("US-ga | US-TX"), ["GA", "TX"])
        XCTAssertEqual(statesIn("Washington, D.C."), ["DC"])
        XCTAssertEqual(statesIn("Washington DC"), ["DC"])
        XCTAssertEqual(statesIn("West Virginia"), ["WV"])
        XCTAssertTrue(statesIn("work in or near the office").isEmpty)
        XCTAssertEqual(localPostingStates(location: "", title: "Support Specialist - Atlanta, GA"), ["GA"])
        XCTAssertEqual(localPostingStates(location: "Austin, TX", title: "Support Specialist - Atlanta, GA"), ["TX"])
        XCTAssertTrue(localPostingStates(location: "", title: "Support Specialist in Atlanta").isEmpty)
        XCTAssertNotNil(match([.hybrid], "hybrid", "Atlanta, ga"))
        XCTAssertNotNil(match([.office], "on-site", "US-ga"))
        XCTAssertNil(match([.office], "on-site", "US-tx"))
    }

    func testMultiStateSelectionAndMigration() throws {
        var s = try JSONDecoder().decode(Settings.self, from: Data(#"{"homeState":"TX"}"#.utf8))
        XCTAssertEqual(s.searchStates, ["TX"])
        s.setSearchStates(["GA", "TX", "FL"])
        XCTAssertEqual(s.searchStates, ["GA", "TX", "FL"])
        s.setSearchStates([])
        XCTAssertEqual(s.searchStates, ["GA", "TX", "FL"])
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(restored.searchStates, s.searchStates)
        let oldKey = searchKey(s)
        s.setSearchStates(["GA", "TX"])
        XCTAssertNotEqual(searchKey(s), oldKey)
        s.categories = Categories.all
        s.workModes = [.remote, .hybrid, .office]
        s.requirePay = false
        let sc = ScanContext(settings: s)
        func result(_ workplace: String, _ location: String, _ description: String = "Answer customer questions.") -> Job? {
            var raw = Raw(id: "multi", title: "Customer Service Representative")
            raw.workplace = workplace
            raw.location = location
            raw.desc = description
            raw.url = "https://example.com/jobs/1"
            return evaluate(raw, company: "Acme", saved: true, sc: sc, settings: s, isBoard: false).0
        }
        XCTAssertNotNil(result("hybrid", "Atlanta, GA"))
        XCTAssertNotNil(result("on-site", "Austin, TX"))
        XCTAssertNil(result("on-site", "Miami, FL"))
        XCTAssertNotNil(result("remote", "United States", "Eligible states: Texas and Florida."))
        XCTAssertNil(result("remote", "United States", "Eligible states: Florida and California."))
        let local = try XCTUnwrap(result("hybrid", "Atlanta, GA; Austin, TX"))
        XCTAssertEqual(local.eligibleStateCodes, ["GA", "TX"])
        XCTAssertTrue(jobMatchesSearchState(local, settings: s))
        XCTAssertEqual(scopeForSearchState(local, settings: s), "Georgia, Texas")
        XCTAssertNotNil(result("hybrid", "", "Job location: Austin, TX."))
        XCTAssertNil(result("hybrid", "", "Our customers live in Texas."))
    }

    func testStateSearchPriorityRotatesWithoutLosingPrimary() {
        var s = Settings()
        s.homeState = "GA"
        s.setSearchStates(["GA", "CA", "TX", "FL"])
        let day = Date(timeIntervalSince1970: 0)
        let a = prioritizedSearchStates(s, now: day)
        let b = prioritizedSearchStates(s, now: day.addingTimeInterval(86400))
        XCTAssertEqual(a, ["GA", "CA", "FL", "TX"])
        XCTAssertEqual(b, ["GA", "FL", "TX", "CA"])
        XCTAssertEqual(Set(a), s.searchStates)
        XCTAssertEqual(Set(b), s.searchStates)
    }

    func testMultiStateBoardPlan() {
        let plan = stateBoardSearchPlan(queries: ["claims", "support"], pages: [1, 2], states: ["GA", "TX"])
        XCTAssertEqual(plan.map { "\($0.0):\($0.1):\($0.2)" },
            ["claims:1:GA", "claims:1:TX", "support:1:GA", "support:1:TX",
             "claims:2:GA", "claims:2:TX", "support:2:GA", "support:2:TX"])
    }

    func testRemoteStateEligibilitySurvivesStateChanges() throws {
        let original = try XCTUnwrap(match([.remote], "remote", "United States",
            description: "Eligible states: Georgia, Texas, Florida. Answer customer questions."))
        XCTAssertEqual(original.eligibleStateCodes, ["FL", "GA", "TX"])
        let restored = try JSONDecoder().decode(Job.self, from: JSONEncoder().encode(original))
        var s = Settings()
        s.homeState = "TX"
        XCTAssertTrue(jobMatchesSearchState(restored, settings: s))
        XCTAssertEqual(scopeForSearchState(restored, settings: s), "3 eligible states (incl. TX)")
        s.homeState = "CA"
        XCTAssertFalse(jobMatchesSearchState(restored, settings: s))
        let exceptions = try XCTUnwrap(match([.remote], "remote", "United States",
            description: "Nationwide except California and New York. Answer customer questions."))
        XCTAssertFalse(jobMatchesSearchState(exceptions, settings: s))
        s.homeState = "FL"
        XCTAssertTrue(jobMatchesSearchState(exceptions, settings: s))
        let legacy = try JSONDecoder().decode(Job.self, from: Data("{}".utf8))
        XCTAssertNil(legacy.eligibleStateCodes)
    }

    func testBalancedEmployerSearchTerms() {
        var s = Settings()
        s.homeState = "GA"
        s.setSearchStates(["GA", "TX", "FL"])
        s.workModes = [.remote, .hybrid, .office]
        s.categories = [Cat.data, Cat.service]
        s.extraKeywords = ["claims"]
        let sc = ScanContext(settings: s, now: Date(timeIntervalSince1970: 0))
        let terms = sc.employerTerms(16)
        XCTAssertEqual(terms.first, "claims")
        XCTAssertTrue(terms.contains("Georgia"))
        XCTAssertTrue(terms.contains("GA"))
        XCTAssertTrue(terms.contains("data entry"))
        XCTAssertTrue(terms.contains("customer service"))
        XCTAssertTrue(terms.contains("remote"))
        XCTAssertTrue(terms.contains("hybrid"))
        XCTAssertTrue(terms.contains("on-site"))
        XCTAssertEqual(Set(terms.map { $0.lowercased() }).count, terms.count)
        XCTAssertLessThanOrEqual(terms.count, 16)
        XCTAssertTrue(sc.employerTerms(0).isEmpty)
    }

    func testSinglePassResultScopeMatchesExistingRules() {
        var settings = Settings()
        settings.selectedStates = ["GA", "TX"]
        var job = Job(id: "scope", title: "Support", company: "Acme")
        job.scope = "US-wide"
        for mode in WorkMode.allCases {
            job.workMode = mode
            let cases: [[String]?] = [nil, [], ["GA"], ["FL"], ["GA", "TX"], usStates.map(\.code)]
            for codes in cases {
                job.eligibleStateCodes = codes
                let expected = jobMatchesSearchState(job, settings: settings) ? scopeForSearchState(job, settings: settings) : nil
                XCTAssertEqual(matchingSearchScope(job, selected: settings.searchStates), expected)
            }
        }
    }

    func testMultiStateEmployerQueriesFavorDistinctStates() {
        var settings = Settings()
        settings.homeState = "GA"
        settings.selectedStates = ["GA", "TX", "FL", "NC"]
        settings.workModes = [.hybrid, .office]
        settings.categories = [Cat.data, Cat.service]
        let now = Date(timeIntervalSince1970: 0)
        let ordered = prioritizedSearchStates(settings, now: now)
        let scan = ScanContext(settings: settings, now: now)
        XCTAssertEqual(Array(scan.searchStateTerms.prefix(4)), ordered.map { Home.nameOf($0) })
        XCTAssertEqual(Array(scan.searchStateTerms.suffix(4)), ordered)
        let queries = scan.employerTerms(16)
        XCTAssertTrue(ordered.allSatisfy { queries.contains(Home.nameOf($0)) })
        XCTAssertLessThanOrEqual(queries.count, 16)
    }

    func testStateAwareSearchQueries() {
        var s = Settings()
        s.homeState = "GA"
        s.workModes = [.hybrid, .office]
        s.categories = [Cat.data, Cat.service]
        s.extraKeywords = ["claims"]
        let local = ScanContext(settings: s)
        XCTAssertEqual(local.localBoardTerms(3), ["claims", "data entry", "customer service"])
        XCTAssertTrue(local.employerTerms(12).contains("Georgia"))
        XCTAssertTrue(local.employerTerms(12).contains("GA"))
        XCTAssertTrue(local.employerTerms(12).contains("claims"))
        XCTAssertEqual(local.employerTerms(4).count, 4)
        s.homeState = "TX"
        let texas = ScanContext(settings: s)
        XCTAssertTrue(texas.employerTerms(12).contains("Texas"))
        XCTAssertFalse(texas.employerTerms(12).contains("Georgia"))
        XCTAssertTrue(local.employerTerms(12).contains("Georgia"))
        s.workModes = [.remote]
        let remote = ScanContext(settings: s)
        XCTAssertFalse(remote.employerTerms(12).contains("Texas"))
        XCTAssertTrue(remote.employerTerms(12).contains("remote"))
    }

    func testNationwideStateExceptions() {
        XCTAssertEqual(nationwideExcludedStates("Remote - United States except California, New York."), Set(["CA", "NY"]))
        XCTAssertNotNil(locationCheck("Remote - US except CA, NY", remoteFlag: true, state: "GA"))
        XCTAssertNil(locationCheck("Remote - US except CA, NY", remoteFlag: true, state: "CA"))
        XCTAssertNil(match([.remote], "remote", "United States", description: "Nationwide except Georgia and Florida."))
        XCTAssertEqual(match([.remote], "remote", "United States", description: "Nationwide except Texas and Florida.")?.scope, "US remote with state exceptions (incl. GA)")
        XCTAssertEqual(match([.remote], "remote", "Georgia", description: "Eligible states: Georgia, Texas.")?.scope, "Georgia")
        XCTAssertNil(nationwideExcludedStates("United States except during company holidays."))
    }

    func testFormattedStateLists() {
        XCTAssertEqual(explicitEligibleStates("Eligible states:\n- Georgia\n- Florida\n- TX\nResponsibilities:\nAnswer calls."), Set(["GA", "FL", "TX"]))
        XCTAssertEqual(explicitEligibleStates("Approved states: GA, FL, and TX."), Set(["GA", "FL", "TX"]))
        XCTAssertEqual(explicitEligibleStates("Eligible states: Georgia / Texas | Florida."), Set(["GA", "TX", "FL"]))
        XCTAssertEqual(nationwideExcludedStates("Nationwide except CA; NY."), Set(["CA", "NY"]))
        XCTAssertNil(explicitEligibleStates("Eligible states: Georgia and other locations as needed."))
        XCTAssertNil(explicitEligibleStates("Eligible states:\n- Georgia\n- Locations may vary."))
        XCTAssertNil(match([.remote], "remote", "United States", description: "Eligible states:\n- Texas\n- Florida\nResponsibilities:\nAnswer customer questions."))
    }

    func testExplicitStateAllowlists() {
        XCTAssertEqual(explicitEligibleStates("Eligible states: Texas, Florida and Georgia."), Set(["TX", "FL", "GA"]))
        XCTAssertEqual(explicitEligibleStates("Applicants must reside in one of the following states: TX, FL."), Set(["TX", "FL"]))
        XCTAssertNil(explicitEligibleStates("Eligible states vary depending on the business unit."))
        XCTAssertNil(explicitEligibleStates("Our headquarters are in Texas and Florida."))
        XCTAssertNil(match([.remote], "remote", "United States", description: "Eligible states: Texas, Florida. Answer customer questions."))
        let job = match([.remote], "remote", "United States", description: "Eligible states: Texas, Georgia. Answer customer questions.")
        XCTAssertEqual(job?.scope, "2 eligible states (incl. GA)")
        XCTAssertNotNil(match([.remote], "remote", "United States", description: "Our headquarters are in Texas and Florida."))
        XCTAssertTrue(titleExcludesHome("Support Specialist - Texas", state: "GA"))
        XCTAssertFalse(titleExcludesHome("Support Specialist - Texas", state: "TX"))
    }

    func testCachedJobsFollowSelectedState() {
        var settings = Settings()
        settings.homeState = "GA"
        var job = Job(id: "cached", title: "Support Agent", company: "Acme")
        job.scope = "Georgia"
        XCTAssertTrue(jobMatchesSearchState(job, settings: settings))
        settings.homeState = "TX"
        XCTAssertFalse(jobMatchesSearchState(job, settings: settings))
        job.scope = "2 states (incl. TX)"
        XCTAssertTrue(jobMatchesSearchState(job, settings: settings))
        job.scope = "US-wide"
        XCTAssertTrue(jobMatchesSearchState(job, settings: settings))
        job.snippet = "We cannot hire candidates in Texas."
        XCTAssertFalse(jobMatchesSearchState(job, settings: settings))
        job.snippet = ""
        job.workMode = .hybrid
        job.scope = "Georgia"
        XCTAssertFalse(jobMatchesSearchState(job, settings: settings))
        job.workMode = .office
        XCTAssertFalse(jobMatchesSearchState(job, settings: settings))
        settings.homeState = "GA"
        XCTAssertTrue(jobMatchesSearchState(job, settings: settings))
        XCTAssertNotNil(locationCheck("Remote - Texas only", remoteFlag: true, state: "TX"))
        XCTAssertNil(locationCheck("Remote - Texas only", remoteFlag: true, state: "GA"))
    }

    func testDiscoveryAndBoardScope() throws {
        var s = Settings()
        s.homeState = "GA"
        let job = J(["workplaceType": "hybrid", "categories": ["location": "Atlanta, GA"]] as [String: Any])
        XCTAssertFalse(Discovery.matchesOpening(job, settings: s))
        s.workModes = [.hybrid]
        XCTAssertTrue(Discovery.matchesOpening(job, settings: s))
        s.homeState = "TX"
        XCTAssertFalse(Discovery.matchesOpening(job, settings: s))
        let sources = builtInSources()
        let local = try XCTUnwrap(sources.first { $0.name == "The Muse (local)" })
        XCTAssertFalse(local.supports([.remote]))
        XCTAssertTrue(local.supports([.office]))
        XCTAssertFalse(try XCTUnwrap(sources.first { $0.name == "Remotive" }).supports([.hybrid]))
    }
}
