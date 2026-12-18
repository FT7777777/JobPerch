import XCTest
@testable import ScoutCore

final class PerchNavigationTests: XCTestCase {
    func testAllTopLevelDestinationsAppearExactlyOnce() {
        let pages = PerchPage.groups.flatMap(\.items)
        XCTAssertEqual(Set(pages), Set(PerchPage.allCases.filter { $0 != .add }))
        XCTAssertEqual(pages.count, Set(pages).count)
        XCTAssertTrue(PerchPage.groups.first?.items.contains(.history) ?? false)
    }

    func testSearchHistoryIsAnIndependentRouteWithoutChangingItsSavedKey() {
        XCTAssertEqual(PerchPage.history.sidebarParent, .history)
        XCTAssertEqual(PerchPage.history.rawValue, "History")
        XCTAssertEqual(PerchPage.history.key, "history")
        XCTAssertEqual(PerchPage.history.navigationTitle, "Search History")
        XCTAssertEqual(PerchPage.add.sidebarParent, .companies)
    }

    func testQuickPagesContinueToUseFamiliarDestinations() {
        XCTAssertEqual(PerchPage.quickPages, [.today, .jobs, .saved, .applied])
        XCTAssertTrue(Set(PerchPage.quickPages).isSubset(of: Set(PerchPage.groups.flatMap(\.items))))
    }
}
