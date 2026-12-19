import XCTest
@testable import ScoutCore

final class JobPerchMigrationTests: XCTestCase {
    func testLegacyBundleMigrationAndCollision() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        for name in ["WFHbook.app", "WFH Scout.app"] {
            let folder = root.appendingPathComponent(UUID().uuidString)
            let original = folder.appendingPathComponent(name)
            let executable = "Contents/MacOS/WFHScout"
            let marker = original.appendingPathComponent(executable)
            try fm.createDirectory(at: marker.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("previous".utf8).write(to: marker)
            let moved = try XCTUnwrap(AppInfo.migrateLegacyBundle(original))
            XCTAssertEqual(moved.lastPathComponent, "JobPerch.app")
            XCTAssertFalse(fm.fileExists(atPath: original.path))
            XCTAssertNil(try AppInfo.migrateLegacyBundle(moved))
            try fm.createDirectory(at: original, withIntermediateDirectories: true)
            XCTAssertNil(try AppInfo.migrateLegacyBundle(original))
            XCTAssertTrue(fm.fileExists(atPath: original.path))
            XCTAssertEqual(try Data(contentsOf: moved.appendingPathComponent(executable)), Data("previous".utf8))
        }
    }

    func testUpdateAndCatalogCompatibility() {
        XCTAssertEqual(AppInfo.bundleID, "com.fahad.wfhscout")
        XCTAssertEqual(AppInfo.repos, ["Fahad-Tharani/JobPerch", "Fahad-Tharani/WFHbook", "Fahad-Tharani/WFH-Scout", "FT7777777/JobPerch", "FT7777777/WFHbook", "FT7777777/WFH-Scout"])
        XCTAssertEqual(Catalog.remoteURLs.count, 6)
        XCTAssertEqual(AppInfo.dataFolder, "WFH Scout")
    }
}
