import XCTest
@testable import ScoutCore

final class SearchRankingTests: XCTestCase {
    private enum Stopped: Error { case superseded }

    func testOldQueryStopsBeforeScoringAllResults() {
        var checks = 0
        var scored = 0
        XCTAssertThrowsError(try rankSearchRows(Array(0..<400), checkCancellation: {
            checks += 1
            if checks == 2 { throw Stopped.superseded }
        }, score: { item in
            scored += 1
            return item
        })) { XCTAssertTrue($0 is Stopped) }
        XCTAssertEqual(scored, 32)
    }

    func testAlreadyCancelledQueryDoesNoScoring() {
        var scored = 0
        XCTAssertThrowsError(try rankSearchRows([1, 2], checkCancellation: { throw Stopped.superseded }, score: { item in
            scored += 1
            return item
        }))
        XCTAssertEqual(scored, 0)
    }

    func testCancellationBeforeSortAlsoDiscardsScoredRows() {
        var checks = 0
        var scored = 0
        XCTAssertThrowsError(try rankSearchRows([1, 2, 3], checkCancellation: {
            checks += 1
            if checks == 2 { throw Stopped.superseded }
        }, score: { item in
            scored += 1
            return item
        })) { XCTAssertTrue($0 is Stopped) }
        XCTAssertEqual(scored, 3)
    }

    func testCancellationAtPublicationDiscardsTheRankedList() {
        var checks = 0
        var scored = 0
        XCTAssertThrowsError(try rankSearchRows([1, 2, 3], checkCancellation: {
            checks += 1
            if checks == 4 { throw Stopped.superseded }
        }, score: { item in
            scored += 1
            return item
        })) { XCTAssertTrue($0 is Stopped) }
        XCTAssertEqual(scored, 3)
        XCTAssertEqual(checks, 4)
    }

    func testScoresEachRowOnceAndKeepsStableTies() throws {
        let jobs = ["A-ledger", "B-support", "C-ledger", "D-support"]
        var scored: [String] = []
        let ranked = try rankSearchRows(jobs) { row in
            scored.append(row)
            return row.hasSuffix("support") ? 2 : 1
        }
        XCTAssertEqual(scored, jobs)
        XCTAssertEqual(ranked, ["B-support", "D-support", "A-ledger", "C-ledger"])
    }
}
