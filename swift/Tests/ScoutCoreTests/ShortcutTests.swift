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

    func testInvalidAndDuplicateStoredQueries() throws {
        XCTAssertTrue(PinnedQueries(data: Data([0xff])).queries.isEmpty)
        let data = try JSONEncoder().encode(["", " Café ", "café", "客服", "a|b"])
        XCTAssertEqual(PinnedQueries(data: data).queries, ["Café", "客服", "a|b"])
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
        j.reqs.benefits = ["Health insurance"]
        let items = ResultShortcut.examples
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
        var nationwide = j
        nationwide.eligibleStateCodes = nil
        nationwide.scope = "US-wide"
        for item in items {
            let query = JobQuery(item.query, now: now)
            let matching = item.query.contains("is:nationwide") ? nationwide : j
            XCTAssertTrue(query.matches(matching) { XCTFail("Unexpected text scan"); return "" }, item.query)
            var expired = matching
            expired.closes = now.addingTimeInterval(-10)
            XCTAssertFalse(query.matches(expired) { "" }, item.query)
            let unrelated = Job(id: "2", title: "Driver", company: "Other")
            XCTAssertFalse(query.matches(unrelated) { "" }, item.query)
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
