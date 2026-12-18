import XCTest
@testable import ScoutCore

final class ListPerformanceTests: XCTestCase {
    func testBoundedRankingMatchesStableSort() {
        let jobs = (0..<3000).map { i -> Job in
            var job = Job(id: "\(i)", title: "Support", company: "Acme")
            job.stars = Double(i % 17)
            return job
        }
        for limit in [0, 1, 3, 5, 32, 33, 3001] {
            let expected = Array(jobs.filter { $0.stars > 2 }.sorted { $0.stars > $1.stars }.prefix(limit))
            XCTAssertEqual(bestJobs(jobs, limit: limit, include: { $0.stars > 2 }, score: { $0.stars }), expected)
        }
        var scored = 0
        XCTAssertTrue(bestJobs(jobs, limit: 0, score: { _ in scored += 1; return 0 }).isEmpty)
        XCTAssertEqual(scored, 0)
        XCTAssertTrue(bestJobs([], limit: 3, score: { $0.stars }).isEmpty)
    }

    func testRefinementOnlyReusesLiteralPositiveClauses() {
        XCTAssertTrue(canRefineJobQuery("title:billing", from: "title:bill"))
        XCTAssertTrue(canRefineJobQuery("company:acme analyst support", from: "company:acme analyst"))
        XCTAssertFalse(canRefineJobQuery("title:billing|claims", from: "title:billing"))
        XCTAssertFalse(canRefineJobQuery("-title:billing", from: "-title:bill"))
        XCTAssertFalse(canRefineJobQuery("mode:in office", from: "mode:in"))
        XCTAssertFalse(canRefineJobQuery("title:billing", from: "title:"))
        XCTAssertFalse(canRefineJobQuery("title:billing", from: "title:billing lead"))
    }

    func testScopedTypingNarrowsCandidatesWithoutLosingResultsOnOrEdit() async throws {
        let jobs = ["Billing", "Billboard", "Claims", "Sales"].map {
            Job(id: $0, title: $0, company: "Acme")
        }
        let index = JobResultIndex(jobs, profile: nil)
        let initial = try await index.results(query: "title:bill", bestFirst: false)
        XCTAssertEqual(initial.map(\.id), ["Billing", "Billboard"])
        let narrowed = try await index.results(query: "title:billing", bestFirst: false)
        XCTAssertEqual(narrowed.map(\.id), ["Billing"])
        let narrowExamined = await index.lastExamined
        XCTAssertEqual(narrowExamined, 2)
        let expanded = try await index.results(query: "title:billing|claims", bestFirst: false)
        XCTAssertEqual(expanded.map(\.id), ["Billing", "Claims"])
        let expandedExamined = await index.lastExamined
        XCTAssertEqual(expandedExamined, jobs.count)
    }

    func testExtraSpacesBetweenClausesDoNotRebuildSelection() async throws {
        let jobs = [
            Job(id: "billing", title: "Billing", company: "Acme"),
            Job(id: "other", title: "Billing", company: "Example")
        ]
        let index = JobResultIndex(jobs, profile: nil)
        let first = try await index.results(query: "title:billing company:acme", bestFirst: false)
        let initialPasses = await index.filterPasses
        let spaced = try await index.results(query: "  title:billing\t   company:acme  ", bestFirst: false)
        let finalPasses = await index.filterPasses
        XCTAssertEqual(first.map(\.id), ["billing"])
        XCTAssertEqual(spaced.map(\.id), first.map(\.id))
        XCTAssertEqual(finalPasses, initialPasses)
    }

    func testSearchSortingRetainsStableTies() throws {
        var rows = [(id: "first", score: 2), (id: "high", score: 3), (id: "second", score: 2)]
        try sortSearchRows(&rows, by: { $0.score > $1.score })
        XCTAssertEqual(rows.map(\.id), ["high", "first", "second"])
    }

    func testSearchSortingChecksCancellationBeforeFinishingComparisons() {
        var rows = Array((0..<2_048).reversed())
        var checks = 0
        var comparisons = 0
        XCTAssertThrowsError(try sortSearchRows(&rows, checkCancellation: {
            checks += 1
            if checks == 2 { throw CancellationError() }
        }, by: { a, b in
            comparisons += 1
            return a < b
        })) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(checks, 2)
        XCTAssertEqual(comparisons, 255)
    }

    func testSuggestionsPreferWordStartsOverMidwordMatches() {
        let jobs = [
            Job(id: "exact", title: "Support", company: "Café"),
            Job(id: "prefix", title: "Support Agent", company: "Café Group"),
            Job(id: "word", title: "Senior Support Rep", company: "Metro Café"),
            Job(id: "mid", title: "A-TechSupport", company: "A-Tecafé"),
            Job(id: "divider", title: "Vice-President/Support", company: "West-Café")
        ]
        let index = JobSuggestionIndex(jobs: jobs)
        XCTAssertEqual(index.matches(" support ", limit: 3).titles,
                       ["Support Agent", "Senior Support Rep", "Vice-President/Support"])
        XCTAssertEqual(index.matches("CAFE", limit: 4).companies,
                       ["Café Group", "Metro Café", "West-Café", "A-Tecafé"])
    }

    func testSuggestionsCollapseCaseAccentAndWhitespaceVariants() {
        let jobs = [
            Job(id: "1", title: "Support Agent", company: "Café Group"),
            Job(id: "2", title: " SUPPORT AGENT ", company: "CAFE GROUP"),
            Job(id: "3", title: "Support Lead", company: "Cafe Labs")
        ]
        let index = JobSuggestionIndex(jobs: jobs)
        XCTAssertEqual(index.matches("support").titles, ["Support Agent", "Support Lead"])
        XCTAssertEqual(index.matches("cafe").companies, ["Café Group", "Cafe Labs"])
    }

    func testSuggestionIndexMatchesOriginalOrdering() {
        let jobs = (0..<100).map { i in Job(id: "\(i)", title: "Support \(i % 17)", company: "Acme \(i % 9)") }
        let index = JobSuggestionIndex(jobs: jobs)
        for term in ["ac", "SUP", "1", "support 1", "no results", "  AC  "] {
            let lower = term.trimmingCharacters(in: .whitespaces).lowercased()
            func expected(_ values: [String]) -> [String] {
                Array(Set(values).filter { lower.count >= 2 && $0.lowercased().contains(lower) && $0.lowercased() != lower }.sorted().prefix(4))
            }
            let matches = index.matches(term)
            XCTAssertEqual(matches.companies, expected(jobs.map(\.company)))
            XCTAssertEqual(matches.titles, expected(jobs.map(\.title)))
        }
        XCTAssertTrue(index.matches("ac", limit: 0).companies.isEmpty)
    }
}
