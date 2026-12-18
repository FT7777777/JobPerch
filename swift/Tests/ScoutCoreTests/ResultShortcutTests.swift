import XCTest
@testable import ScoutCore

final class ResultShortcutTests: XCTestCase {
    func testEveryPresetAppearsOnceInAPopulatedCategory() {
        let shortcuts = ResultShortcut.examples
        XCTAssertEqual(shortcuts.count, 22)
        XCTAssertEqual(Set(shortcuts.map(\.id)).count, shortcuts.count)
        for category in ResultShortcut.Category.allCases {
            XCTAssertFalse(shortcuts.filter { $0.category == category }.isEmpty)
        }
    }

    func testRepresentativeShortcutsKeepTheirQueries() {
        let shortcuts = ResultShortcut.examples
        XCTAssertTrue(shortcuts.contains { $0.category == .recency && $0.query == "closing:7d" })
        XCTAssertTrue(shortcuts.contains { $0.category == .pay && $0.query == "has:pay maxapply:10 -is:expired" })
        XCTAssertTrue(shortcuts.contains { $0.category == .work && $0.query == "mode:remote has:stateeligibility -is:expired" })
        XCTAssertTrue(shortcuts.contains { $0.category == .role && $0.query == "title:claims|billing -is:expired" })
    }
}
