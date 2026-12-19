import XCTest
@testable import ScoutCore

final class UpdateReleasePolicyTests: XCTestCase {
    func testRestartPreservesSettingsResultsAndArchiveAfterVerifiedSave() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("jobperch-update-test-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = Store(dir: dir)
        let job = Job(id: "saved", title: "Customer Support", company: "Example")
        store.write { _, state, results in
            state.settings.dailyGoal = 17
            state.settings.viewQuery = "support"
            results = [job]
        }
        XCTAssertTrue(store.persist())
        let snapshot = SavedSearchSnapshot(name: "Keep this search", jobs: [job])
        try SavedSearchArchive.save(snapshot, in: dir)
        XCTAssertNotNil(store.autoBackup("Before update"))
        let restarted = Store(dir: dir)
        XCTAssertEqual(restarted.state.settings.dailyGoal, 17)
        XCTAssertEqual(restarted.state.settings.viewQuery, "support")
        XCTAssertEqual(restarted.results.map(\.id), [job.id])
        XCTAssertEqual(try SavedSearchArchive.read(dir, skipUnreadable: false).snapshots.map(\.id), [snapshot.id])
    }

    func testFailedStateWriteStopsBackup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("jobperch-update-test-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = Store(dir: dir)
        let state = dir.appendingPathComponent("state.json")
        try FileManager.default.removeItem(at: state)
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: false)
        XCTAssertFalse(store.persist())
        XCTAssertNil(store.autoBackup("Before update"))
    }

    func testStableVersionsAndDowngradeProtection() {
        XCTAssertTrue(UpdateReleasePolicy.newer("2.5.157", than: "2.5.99"))
        XCTAssertFalse(UpdateReleasePolicy.newer("2.5.157-beta", than: "2.5.156"))
        XCTAssertFalse(UpdateReleasePolicy.newer("2.5.9999999999999999999999999", than: "2.5.156"))
        XCTAssertTrue(UpdateReleasePolicy.shouldKeepInstalled("2.5.157", incoming: "2.5.156"))
        XCTAssertTrue(UpdateReleasePolicy.shouldKeepInstalled("2.5.157", incoming: "2.5.157"))
        XCTAssertFalse(UpdateReleasePolicy.shouldKeepInstalled("2.5.156", incoming: "2.5.157"))
        XCTAssertTrue(UpdateReleasePolicy.shouldKeepInstalled("unknown", incoming: "2.5.157"))
    }

    func testOnlyOfficialVersionMatchedDownloads() {
        let repos = AppInfo.repos
        let release = "https://github.com/Fahad-Tharani/JobPerch/releases/download/v2.5.157/WFHScout.zip"
        XCTAssertTrue(UpdateReleasePolicy.archiveAllowed(release, version: "2.5.157", repositories: repos))
        XCTAssertFalse(UpdateReleasePolicy.archiveAllowed(release, version: "2.5.156", repositories: repos))
        XCTAssertFalse(UpdateReleasePolicy.archiveAllowed(release + "?token=x", version: "2.5.157", repositories: repos))
        XCTAssertFalse(UpdateReleasePolicy.archiveAllowed(release.replacingOccurrences(of: "Fahad-Tharani", with: "SomeoneElse"), version: "2.5.157", repositories: repos))
        XCTAssertTrue(UpdateReleasePolicy.archiveAllowed("https://raw.githubusercontent.com/Fahad-Tharani/JobPerch/main/dist/WFHScout.zip", version: "2.5.157", repositories: repos))
        let previousOwner = "https://github.com/FT7777777/JobPerch/releases/download/v2.5.157/WFHScout.zip"
        XCTAssertTrue(UpdateReleasePolicy.archiveAllowed(previousOwner, version: "2.5.157", repositories: repos))
    }
}
