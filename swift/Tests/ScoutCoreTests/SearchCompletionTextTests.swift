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
                        "Done — 0 jobs · left out: ", " · left out: only details"] {
            let text = SearchCompletionText(message)
            XCTAssertEqual(text.headline, message)
            XCTAssertNil(text.breakdown)
        }
    }

    func testAdditionalSeparatorsRemainInBreakdown() {
        let text = SearchCompletionText("Done · left out: 2 old · left out: 1 lacking location")
        XCTAssertEqual(text.breakdown, "2 old · left out: 1 lacking location")
    }
}
