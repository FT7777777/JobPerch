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
