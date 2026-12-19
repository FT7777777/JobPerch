import XCTest
@testable import ScoutCore

final class ShortcutTests: XCTestCase {
    func testPinsPersistWithoutDuplicates() {
        var pins = PinnedQueries()
        pins.pin("   ")
        XCTAssertTrue(pins.queries.isEmpty)
        let phrase = #"title:"customer service"|"member support" -sales"#
        pins.pin(phrase)
        pins.pin("  \(phrase.uppercased())\n")
        pins.pin("minpay:20 mode:remote")
        XCTAssertEqual(pins.queries, ["minpay:20 mode:remote", phrase])
        var restored = PinnedQueries(data: pins.data)
        XCTAssertEqual(restored, pins)
        XCTAssertTrue(restored.contains(phrase.uppercased()))
        restored.remove("  \(phrase.uppercased()) ")
        XCTAssertEqual(restored.queries, ["minpay:20 mode:remote"])
        XCTAssertEqual(pins.queries.count, 2)
    }

    func testMovePinnedSearchPreservesSpellingAndDoesNotDuplicate() {
        var pins = PinnedQueries()
        pins.pin("Café")
        pins.pin("Support")
        pins.moveToTop(" café ")
        pins.moveToTop("missing")
        XCTAssertEqual(pins.queries, ["Café", "Support"])
        XCTAssertEqual(PinnedQueries(data: pins.data), pins)
    }

    func testEditingPinKeepsPositionAndRejectsDuplicateOrEmpty() {
        var pins = PinnedQueries()
        pins.pin("Support")
        pins.pin("Claims")
        XCTAssertFalse(pins.replace("Claims", with: "support"))
        XCTAssertFalse(pins.replace("Claims", with: " "))
        XCTAssertFalse(pins.replace("missing", with: "Finance"))
        XCTAssertTrue(pins.replace("Support", with: " Customer Service "))
        XCTAssertEqual(pins.queries, ["Claims", "Customer Service"])
        XCTAssertEqual(PinnedQueries(data: pins.data), pins)
    }

    func testPinAtCapacityCanExplicitlyReplaceOldestAndPromotesExisting() {
        var pins = PinnedQueries()
        for number in 0..<PinnedQueries.maximumSavedQueries {
            pins.pin("role-\\(number)")
        }
        let oldest = pins.queries.last
        pins.pinReplacingOldest("new role")
        XCTAssertEqual(pins.queries.count, PinnedQueries.maximumSavedQueries)
        XCTAssertEqual(pins.queries.first, "new role")
        XCTAssertFalse(pins.queries.contains("role-0"))
        XCTAssertEqual(pins.queries.last, "role-1")
        XCTAssertNotNil(oldest)

        pins.pinReplacingOldest(" ROLE-1 ")
        XCTAssertEqual(pins.queries.count, PinnedQueries.maximumSavedQueries)
        XCTAssertEqual(pins.queries.first, "role-1")
        XCTAssertTrue(pins.queries.contains("new role"))
    }

    func testPinnedSearchStorageStaysBounded() throws {
        var pins = PinnedQueries()
        for number in 0..<(PinnedQueries.maximumSavedQueries + 5) {
            pins.pin("role-\(number)")
        }
        XCTAssertEqual(pins.queries.count, PinnedQueries.maximumSavedQueries)
        XCTAssertFalse(pins.replace("role-0", with: String(repeating: "x", count: PinnedQueries.maximumQueryUTF8Length + 1)))

        let oversized = String(repeating: "x", count: PinnedQueries.maximumQueryUTF8Length + 1)
        let restored = PinnedQueries(data: try JSONEncoder().encode(["keep", oversized]))
        XCTAssertEqual(restored.queries, ["keep"])
    }

    func testInvalidAndDuplicateStoredQueries() throws {
        XCTAssertTrue(PinnedQueries(data: Data([0xff])).queries.isEmpty)
        let data = try JSONEncoder().encode(["", " Café ", "café", "客服", "a|b"])
        XCTAssertEqual(PinnedQueries(data: data).queries, ["Café", "客服", "a|b"])
    }

    func testSearchGuideExamplesAreUsableFilters() throws {
        let now = Date()
        var customer = Job(id: "customer", title: "Customer Service Associate", company: "Example")
        customer.workMode = .remote
        customer.payHourly = 24
        customer.posted = now.addingTimeInterval(-86_400)
        customer.summary = "Supports customers by phone and email."
        var unrelated = customer
        unrelated.id = "sales"
        unrelated.title = "Customer Service Sales Associate"
        for example in SearchQueryGuide.examples {
            let query = JobQuery(example.query, now: now)
            let shouldMatch = example.query == SearchQueryGuide.examples[0].query
                ? customer
                : (example.query.contains("mode:") ? customer : customer)
            XCTAssertTrue(query.matches(shouldMatch) { shouldMatch.summary }, example.query)
        }
        XCTAssertFalse(JobQuery(SearchQueryGuide.examples[0].query, now: now).matches(unrelated) { unrelated.summary })
    }

    func testPresetsUseStructuredFiltersAndExcludeExpiredJobs() {
        let now = Date()
        var j = Job(id: "1", title: "Member Support, Claims and Email Support", company: "Example")
        j.posted = now.addingTimeInterval(-100)
        j.closes = now.addingTimeInterval(3600)
        j.workMode = .remote
        j.isNew = true
        j.payHourly = 20
        j.degree = "No degree required"
        j.location = "Atlanta, GA"
        j.applyMins = 10
        j.jobType = "Part-time"
        j.lastRetrieved = now.addingTimeInterval(-100)
        j.firstSeen = now.addingTimeInterval(-100)
        j.followUrl = "https://example.com/jobs/1"
        j.eligibleStateCodes = ["GA"]
        j.reqs.experience = ["Entry level"]
        j.reqs.setup = ["Equipment provided"]
        j.reqs.benefits = ["Health insurance", "Paid time off", "Paid training", "401(k)"]
        let items = ResultShortcut.examples
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
        var nationwide = j
        nationwide.eligibleStateCodes = nil
        nationwide.scope = "US-wide"
        for item in items {
            let query = JobQuery(item.query, now: now)
            var matching = item.query.contains("is:nationwide") ? nationwide : j
            if item.query.hasPrefix("mode:hybrid ") { matching.workMode = .hybrid }
            if item.query.hasPrefix("mode:in-office ") { matching.workMode = .office }
            XCTAssertTrue(query.matches(matching) { XCTFail("Unexpected text scan"); return "" }, item.query)
            var expired = matching
            expired.closes = now.addingTimeInterval(-10)
            XCTAssertFalse(query.matches(expired) { "" }, item.query)
            let unrelated = Job(id: "2", title: "Driver", company: "Other")
            XCTAssertFalse(query.matches(unrelated) { "" }, item.query)
        }

        for (mode, token) in [(WorkMode.hybrid, "hybrid"), (WorkMode.office, "in-office")] {
            let shortcut = ResultShortcut.examples.first { $0.query.hasPrefix("mode:\(token) ") }
            XCTAssertNotNil(shortcut)
            guard let shortcut else { continue }
            let query = JobQuery(shortcut.query, now: now)
            XCTAssertFalse(query.matches(j) { "" }, "A remote job must not match \(token)")
            var missing = j
            missing.workMode = mode
            missing.location = " "
            XCTAssertFalse(query.matches(missing) { "" })
            missing.location = j.location
            missing.payHourly = 0
            missing.pay = ""
            XCTAssertFalse(query.matches(missing) { "" })
        }

        let firstSeen = JobQuery("seen:24h -is:retained -is:expired", now: now)
        var older = j
        older.firstSeen = now.addingTimeInterval(-90_000)
        XCTAssertFalse(firstSeen.matches(older) { "" })

        let nationwideOnly = JobQuery("mode:remote is:nationwide -is:expired", now: now)
        XCTAssertFalse(nationwideOnly.matches(j) { "" })
        let closesSoon = JobQuery("closing:3d has:direct", now: now)
        var closesLater = j
        closesLater.closes = now.addingTimeInterval(4 * 86_400)
        XCTAssertFalse(closesSoon.matches(closesLater) { "" })
    }
}
