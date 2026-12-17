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

    func testPerformancePresetDoesNotChangeSearchCriteria() {
        var settings = Settings()
        settings.extraKeywords = ["custom"]
        settings.scamLevel = "strict"
        settings.recheckAll = true
        settings.openSearchHours = 4
        var expected = settings
        expected.searchSpeed = "gentle"
        expected.keepAwake = false
        expected.skipAutoOnLowPower = true
        SearchPerformancePreset.battery.apply(to: &settings)
        XCTAssertEqual(settings, expected)
        settings.resetSearchPerformance()
        XCTAssertEqual(settings.extraKeywords, ["custom"])
        XCTAssertEqual(settings.openSearchHours, 4)
        XCTAssertEqual(settings.scamLevel, "strict")
        XCTAssertEqual(settings.searchSpeed, Settings().searchSpeed)
        XCTAssertFalse(settings.recheckAll)
    }

    func testCardPresetsDoNotChangeSearchOrTheme() {
        var settings = Settings()
        settings.appearance = "light"
        settings.extraKeywords = ["custom"]
        let key = searchKey(settings)
        JobCardPreset.compact.apply(to: &settings)
        XCTAssertTrue(settings.compactRows)
        XCTAssertFalse(settings.showSummaries)
        XCTAssertTrue(settings.showPay)
        JobCardPreset.detailed.apply(to: &settings)
        XCTAssertFalse(settings.compactRows)
        XCTAssertTrue(settings.showSummaries)
        XCTAssertTrue(settings.showSkills)
        XCTAssertEqual(settings.appearance, "light")
        XCTAssertEqual(searchKey(settings), key)
    }

    func testEmploymentTypeCannotAccidentallyReenableAll() {
        var settings = Settings()
        settings.jobTypesShown = ["Internship"]
        settings.setListEmploymentType("Internship", enabled: false)
        XCTAssertEqual(settings.jobTypesShown, ["Internship"])
        for type in Settings.listEmploymentTypes { settings.setListEmploymentType(type, enabled: true) }
        XCTAssertTrue(settings.jobTypesShown.isEmpty)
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
