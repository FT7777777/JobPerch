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
