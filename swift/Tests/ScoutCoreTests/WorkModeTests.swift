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
