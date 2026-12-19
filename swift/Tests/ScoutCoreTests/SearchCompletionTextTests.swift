import XCTest
@testable import ScoutCore

final class SearchCompletionTextTests: XCTestCase {
    func testCountsStayVisibleAndBreakdownIsPreserved() {
        let details = "11 possible scams, 21841 too old, 7657 outside selected location, 67 no link to the company’s site"
        let text = SearchCompletionText("Done in 1 min 53 sec — 303 jobs (5 new) · left out: " + details)
        XCTAssertEqual(text.headline, "Done in 1 min 53 sec — 303 jobs (5 new)")
        XCTAssertEqual(text.breakdown, details)
    }

    func testWarningsAndOtherStatusMessagesAreNotShortened() {
        for message in ["", "Stopped — 2 jobs so far", "Some sources could not be reached · Try again",
                        " · left out: only details"] {
            let text = SearchCompletionText(message)
            XCTAssertEqual(text.headline, message)
            XCTAssertNil(text.breakdown)
        }
    }

    func testAdditionalSeparatorsRemainInBreakdown() {
        let text = SearchCompletionText("Done · left out: 2 old · left out: 1 lacking location")
        XCTAssertEqual(text.breakdown, "2 old · left out: 1 lacking location")
    }

    func testIncompleteBoardCoverageAndNewCompaniesStayVisible() {
        let summary = "Done in 1 sec — 2 jobs (1 new)"
        let discovery = " · added 1 new company"
        let warning = " · board coverage incomplete: Example (offline)"
        let counts = "10 old jobs, 3 outside selected location"
        for (suffix, added, warningText) in [(discovery, discovery, nil),
                (warning, "", "Example (offline)"), (discovery + warning, discovery, "Example (offline)")] {
            let parsed = SearchCompletionText(summary + " · left out: " + counts + suffix)
            XCTAssertEqual(parsed.headline, summary + added)
            XCTAssertEqual(parsed.breakdown, counts)
            XCTAssertEqual(parsed.coverageWarning, warningText)
        }
        for text in [summary + warning, summary + " · left out:  " + warning] {
            let parsed = SearchCompletionText(text)
            XCTAssertEqual(parsed.headline, summary)
            XCTAssertNil(parsed.breakdown)
            XCTAssertEqual(parsed.coverageWarning, "Example (offline)")
        }
    }
}
