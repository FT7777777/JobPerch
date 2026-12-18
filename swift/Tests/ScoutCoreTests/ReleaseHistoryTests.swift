import XCTest
@testable import ScoutCore

final class ReleaseHistoryTests: XCTestCase {
    func testHistoryUsesAllInstalledVersionsInNumericOrder() {
        var changes = "## 2.6.0 — Plan\n- Not installed\n## Earlier\n- Background information\n"
        changes += (0...150).map { "## 2.5.\($0) — Sample date\n- Note \($0)" }.joined(separator: "\n")
        changes += "\n## 2.5.150 — Duplicate\n- Duplicate note"
        let history = releaseHistory(current: "2.5.150", in: parseChangelog(changes))
        XCTAssertEqual(history.count, 151)
        XCTAssertEqual(history.first?.version, "2.5.150")
        XCTAssertEqual(history.first?.lines, ["Note 150"])
        XCTAssertEqual(history.last?.version, "2.5.0")
        XCTAssertFalse(history.contains { $0.version == "Earlier" || $0.version == "2.6.0" })
    }

    func testHistorySearchFindsVersionsAndChangeNotes() {
        let notes = parseChangelog("## 2.5.10 — Later\n- Improved résumé matches\n## 2.5.9 — Prior\n- More job sites\n")
        let all = releaseHistory(current: "2.5.10", in: notes)
        XCTAssertEqual(searchReleaseHistory(all, query: "resume").map(\.version), ["2.5.10"])
        XCTAssertEqual(searchReleaseHistory(all, query: " 2.5.9 ").map(\.version), ["2.5.9"])
        XCTAssertEqual(searchReleaseHistory(all, query: "  ").count, 2)
        XCTAssertTrue(searchReleaseHistory(all, query: "never found").isEmpty)
    }

    func testInstalledHistoryUsesThePackagedChangelog() {
        let all = bundledReleaseNotes()
        XCTAssertFalse(all.isEmpty)
        let history = releaseHistory(current: "2.5.160", in: all)
        XCTAssertGreaterThan(history.count, 200)
        XCTAssertEqual(history.first?.version, "2.5.160")
    }
}
