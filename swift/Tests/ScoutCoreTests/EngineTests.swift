import XCTest
@testable import ScoutCore

final class EngineTests: XCTestCase {
    func testBuiltInSourcesLoad() {
        let s = builtInSources()
        XCTAssertGreaterThanOrEqual(s.count, 11)
        XCTAssertTrue(s.contains { $0.name == "Remotive" })
    }

    func testSavedFilesFromEarlierVersion() throws {
        let state = #"{"seen":{"a":"2026-12-13T20:10:00.123456789-05:00"},"applied":{},"hidden":{},"settings":{"days":3,"categories":["Data entry & admin"],"useSaved":true,"useFeeds":true,"requirePay":true,"homeState":"TX","autoSearch":"daily","autoTime":"08:00"},"lastScan":"2026-12-13T20:10:00-05:00","seedVersion":4,"searches":12,"tracker":{"j1":{"job":{"id":"j1","title":"CSR","company":"Humana","posted":"0001-01-01T00:00:00Z","new":true,"stars":4.5},"status":"Applied","notes":"","applied":"2026-12-13T19:00:00Z","updated":"2026-12-13T19:00:00Z"}}}"#
        let s = try JSONDecoder().decode(AppState.self, from: Data(state.utf8))
        XCTAssertEqual(s.settings.homeState, "TX")
        XCTAssertEqual(s.settings.dailySearchTime, "08:00")
        XCTAssertTrue(s.settings.categories.contains(Cat.callCenter))
        XCTAssertEqual(s.searches, 12)
        XCTAssertNotNil(s.seen["a"])
        XCTAssertNil(s.tracker["j1"]?.job.posted)
        XCTAssertEqual(s.tracker["j1"]?.job.isNew, true)
        // Round trip
        let again = try JSONDecoder().decode(AppState.self, from: try JSONEncoder().encode(s))
        XCTAssertEqual(again.tracker.count, 1)
    }

    func testEvaluateAndRate() {
        Home.set("GA")
        var st = Settings(); st.categories = Categories.all
        let sc = ScanContext(settings: st)
        var r = Raw(id: "x1", title: "Customer Service Representative - Remote")
        r.location = "Remote - US"; r.remote = true
        r.desc = "Answer calls from members. Pay range $18 - $21 per hour. High school diploma required. This is a full-time role."
        r.posted = Date()
        let (j0, why) = evaluate(r, company: "Humana", saved: true, sc: sc, settings: st, isBoard: false)
        XCTAssertEqual(why, "")
        guard var j = j0 else { return XCTFail("no job") }
        XCTAssertEqual(j.pay, "$18–$21/hr")
        XCTAssertEqual(j.jobType, "Full-time")
        XCTAssertEqual(j.degree, "No degree required")
        rate(&j, direct: true)
        XCTAssertGreaterThanOrEqual(j.stars, 4)
        var bad = r; bad.location = "Remote - Texas"
        XCTAssertEqual(evaluate(bad, company: "Humana", saved: true, sc: sc, settings: st, isBoard: false).1, "not open to your state")
    }

    func testRSS() {
        let xml = #"<rss><channel><item><title>Acme: Support Rep</title><link>https://weworkremotely.com/x</link><pubDate>Mon, 08 Dec 2026 10:00:00 +0000</pubDate><description><![CDATA[<p>Hi</p>]]></description></item></channel></rss>"#
        let items = parseRSS(Data(xml.utf8))
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0]["title"].string, "Acme: Support Rep")
    }

    func testDirectLinks() {
        XCTAssertNotNil(followLink("https://boards.greenhouse.io/acme/jobs/123"))
        XCTAssertTrue(isJobBoard("https://remotive.com/remote-jobs/x"))
        XCTAssertFalse(isJobBoard("https://careers.acme.com/job/1"))
        XCTAssertEqual(companyBoardLink("https://humana.wd5.myworkdayjobs.com/en-US/Humana_External_Careers/job/Remote/CSR_R-1")?.url,
                       "https://humana.wd5.myworkdayjobs.com/en-US/Humana_External_Careers")
    }

    func testAchievements() {
        var s = AppState(); s.searches = 1
        let now = Date()
        for i in 0..<5 { s.tracker["t\(i)"] = Tracked(job: Job(id: "t\(i)", title: "CSR", company: "A"), applied: now.addingTimeInterval(Double(-i * 60))) }
        let r = achievements(&s, now: now)
        let ids = Set(r.fresh.map(\.id))
        XCTAssertTrue(ids.isSuperset(of: ["search1", "app1", "app5", "day5"]))
        XCTAssertTrue(achievements(&s, now: now).fresh.isEmpty)
    }
}
