import XCTest
@testable import ScoutCore

final class ResultShortcutTests: XCTestCase {
    func testQuerySpacingPreservesQuotedPhrasesAndCase() {
        XCTAssertEqual(normalizedSearchQuerySpacing("  title:Billing\t  has:pay \n"), "title:Billing has:pay")
        XCTAssertEqual(normalizedSearchQuerySpacing(#" title:"member  support"   company:"Acme  Corp" "#),
                       #"title:"member  support" company:"Acme  Corp""#)
        XCTAssertNotEqual(normalizedSearchQuerySpacing(#"title:"member  support""#),
                          normalizedSearchQuerySpacing(#"title:"member support""#))
    }

    func testPinsTreatWhitespaceOutsideQuotesAsTheSameQuery() throws {
        let raw = try JSONEncoder().encode(["has:pay   -is:expired", "HAS:PAY -is:expired", "title:claims"])
        var pins = PinnedQueries(data: raw)
        XCTAssertEqual(pins.queries, ["has:pay   -is:expired", "title:claims"])
        XCTAssertTrue(pins.isFirst("HAS:PAY -is:expired"))
        pins.pin("HAS:PAY\t-is:expired")
        XCTAssertEqual(pins.queries.count, 2)
        XCTAssertFalse(pins.replace("title:claims", with: "has:pay -is:expired"))
        pins.moveToTop(" TITLE:claims ")
        XCTAssertTrue(pins.isFirst("title:claims"))
        pins.remove("HAS:PAY   -is:expired")
        XCTAssertEqual(pins.queries, ["title:claims"])
    }

    func testPinsDoNotCollapseSpacesInsideQuotedPhrases() {
        var pins = PinnedQueries()
        pins.pin("title:\"member support\"")
        pins.pin("title:\"member  support\"")
        XCTAssertEqual(pins.queries.count, 2)
        XCTAssertEqual(PinnedQueries(data: pins.data), pins)
    }

    func testShortcutCanRefineExistingQuotesAndOrTerms() throws {
        let shortcut = try XCTUnwrap(ResultShortcut.examples.first { $0.query == "closing:7d" })
        let current = #"title:"member support"|"claims analyst""#
        XCTAssertEqual(shortcut.appending(to: " " + current + " "), current + " closing:7d")
        XCTAssertNil(shortcut.appending(to: current + " CLOSING:7D"))
    }

    func testShortcutDoesNotJoinUnfinishedQuery() throws {
        let shortcut = try XCTUnwrap(ResultShortcut.examples.first { $0.query == "closing:7d" })
        for unfinished in ["", "  ", "title:", "claims|", "claims -", #"title:"member support"#] {
            XCTAssertFalse(ResultShortcut.canCombine(with: unfinished), unfinished)
            XCTAssertNil(shortcut.appending(to: unfinished), unfinished)
        }
    }

    func testCombineIgnoresDuplicateSeparatorsWithoutChangingTypedText() throws {
        let shortcut = try XCTUnwrap(ResultShortcut.examples.first { $0.query == "closing:3d has:direct" })
        XCTAssertTrue(ResultShortcut.canCombine(with: #"title:"member support""#))
        XCTAssertNil(shortcut.appending(to: "title:claims CLOSING:3D \t   HAS:DIRECT"))
        XCTAssertEqual(shortcut.appending(to: "title:claims   has:pay"), "title:claims   has:pay closing:3d has:direct")
    }

    func testEveryPresetAppearsOnceInAPopulatedCategory() {
        let shortcuts = ResultShortcut.examples
        XCTAssertEqual(Set(shortcuts.map(\.id)).count, shortcuts.count)
        for category in ResultShortcut.Category.allCases {
            XCTAssertFalse(shortcuts.filter { $0.category == category }.isEmpty)
        }
    }

    func testRepresentativeShortcutsKeepTheirQueries() {
        let shortcuts = ResultShortcut.examples
        XCTAssertTrue(shortcuts.contains { $0.category == .recency && $0.query == "closing:7d" })
        XCTAssertTrue(shortcuts.contains { $0.category == .recency && $0.query == "closing:3d has:direct" })
        XCTAssertTrue(shortcuts.contains { $0.category == .recency && $0.query == "seen:24h -is:retained -is:expired" })
        XCTAssertTrue(shortcuts.contains { $0.category == .work && $0.query == "mode:remote is:nationwide -is:expired" })
        XCTAssertTrue(shortcuts.contains { $0.category == .pay && $0.query == "has:pay maxapply:10 -is:expired" })
        XCTAssertTrue(shortcuts.contains { $0.category == .work && $0.query == "mode:remote has:stateeligibility -is:expired" })
        XCTAssertTrue(shortcuts.contains { $0.category == .work && $0.query == "mode:hybrid has:pay has:location -is:expired" })
        XCTAssertTrue(shortcuts.contains { $0.category == .work && $0.query == "mode:in-office has:pay has:location -is:expired" })
        XCTAssertTrue(shortcuts.contains { $0.category == .role && $0.query == "title:claims|billing -is:expired" })
    }
}
