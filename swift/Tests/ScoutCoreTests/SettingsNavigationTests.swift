import XCTest
@testable import ScoutCore

final class SettingsNavigationTests: XCTestCase {
    func testBoardCredentialReadiness() throws {
        let json = #"{"name":"Test","url":"https://example.com","fields":{},"requires":["adzunaId","adzunaKey"],"localOnly":true}"#
        let board = try JSONDecoder().decode(SourceSpec.self, from: Data(json.utf8))
        var settings = Settings()
        XCTAssertFalse(board.credentialsConfigured(settings))
        settings.adzunaId = "example"
        XCTAssertFalse(board.credentialsConfigured(settings))
        settings.adzunaKey = "example"
        XCTAssertTrue(board.credentialsConfigured(settings))
        XCTAssertFalse(board.supports([.remote]))
        XCTAssertTrue(board.supports([.hybrid]))
    }

    func testAllCategoriesRemainReachable() {
        XCTAssertEqual(SettingsCategory.matching(""), SettingsCategory.allCases)
        XCTAssertEqual(SettingsCategory.matching("   "), SettingsCategory.allCases)
        XCTAssertEqual(Set(SettingsCategory.allCases.map(\.id)).count, 11)
        XCTAssertTrue(SettingsCategory.allCases.allSatisfy { !$0.title.isEmpty && !$0.icon.isEmpty && !$0.subtitle.isEmpty })
    }

    func testSettingsSearchFindsAliasesAndMultipleWords() {
        XCTAssertTrue(SettingsCategory.matching("Safari").contains(.browser))
        XCTAssertTrue(SettingsCategory.matching("LOW POWER").contains(.comfort))
        XCTAssertTrue(SettingsCategory.matching("hybrid state").contains(.jobs))
        XCTAssertTrue(SettingsCategory.matching("API key").contains(.sources))
        XCTAssertTrue(SettingsCategory.matching("auto update").contains(.searching))
        XCTAssertTrue(SettingsCategory.matching("scam").contains(.safety))
        XCTAssertTrue(SettingsCategory.matching("zzzzzz").isEmpty)
    }
}
