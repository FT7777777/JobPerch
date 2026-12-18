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

    func testResetKeepsUserAuthoredApplicationData() {
        var s = Settings()
        s.selectedStates = ["GA", "TX"]
        s.myDetails = ["name": "Example"]
        s.answers = ["question": "Example answer"]
        s.adzunaKey = "example"
        s.quickTopics = ["support"]
        s.myWPM = 80
        s.scamLevel = "strict"
        s.searchSpeed = "fast"
        let result = s.resetPreservingPersonalData()
        XCTAssertEqual(result.selectedStates, s.selectedStates)
        XCTAssertEqual(result.myDetails, s.myDetails)
        XCTAssertEqual(result.answers, s.answers)
        XCTAssertEqual(result.alerts, s.alerts)
        XCTAssertEqual(result.adzunaKey, s.adzunaKey)
        XCTAssertEqual(result.quickTopics, s.quickTopics)
        XCTAssertEqual(result.myWPM, s.myWPM)
        XCTAssertEqual(result.searchSpeed, Settings().searchSpeed)
    }

    func testTargetedResetsDoNotTouchOtherPreferences() {
        var s = Settings()
        s.extraKeywords = ["custom"]
        s.dailyGoal = 12
        s.openSearchHours = 8
        s.useApplicationBrowser = false
        s.notify = false
        s.resetBrowserPreferences()
        XCTAssertEqual(s.useApplicationBrowser, Settings().useApplicationBrowser)
        XCTAssertFalse(s.notify)
        s.resetNotificationPreferences()
        XCTAssertEqual(s.notify, Settings().notify)
        XCTAssertEqual(s.dailyGoal, 12)
        XCTAssertEqual(s.openSearchHours, 8)
        XCTAssertEqual(s.extraKeywords, ["custom"])
    }

    func testFlexibleSchedulesPreserveExistingTimes() {
        XCTAssertEqual(SearchSchedule.timeOptions(including: "08:00").count, 48)
        XCTAssertEqual(SearchSchedule.timeOptions(including: "08:17").count, 49)
        XCTAssertTrue(SearchSchedule.timeOptions(including: "08:17").contains("08:17"))
        XCTAssertEqual(SearchSchedule.components("23:30")?.hour, 23)
        XCTAssertEqual(SearchSchedule.components("23:30")?.minute, 30)
        XCTAssertNil(SearchSchedule.components("24:00"))
        XCTAssertNil(SearchSchedule.components("08:60"))
        XCTAssertNil(SearchSchedule.components("off"))
        XCTAssertTrue(SearchSchedule.intervalOptions(including: 5).contains(5))
    }

    func testNotificationThresholds() {
        var s = Settings()
        s.notify = true
        s.notifyMinStars = 4.5
        s.notifyMinNew = 2
        var high = Job(id: "1", title: "Support", company: "Example")
        high.isNew = true; high.stars = 5
        var low = Job(id: "2", title: "Support", company: "Example")
        low.isNew = true; low.stars = 4
        XCTAssertTrue(qualifyingNewJobs([high, low], settings: s).isEmpty)
        low.stars = 4.5
        XCTAssertEqual(qualifyingNewJobs([high, low], settings: s).count, 2)
        s.notify = false
        XCTAssertTrue(qualifyingNewJobs([high, low], settings: s).isEmpty)
    }

    func testAllCategoriesRemainReachable() {
        XCTAssertEqual(SettingsCategory.matching(""), SettingsCategory.allCases)
        XCTAssertEqual(SettingsCategory.matching("   "), SettingsCategory.allCases)
        XCTAssertEqual(Set(SettingsCategory.allCases.map(\.id)).count, 12)
        XCTAssertTrue(SettingsCategory.allCases.allSatisfy { !$0.title.isEmpty && !$0.icon.isEmpty && !$0.subtitle.isEmpty })
    }

    func testSettingsSearchFindsAliasesAndMultipleWords() {
        XCTAssertTrue(SettingsCategory.matching("Safari").contains(.browser))
        XCTAssertTrue(SettingsCategory.matching("LOW POWER").contains(.comfort))
        XCTAssertTrue(SettingsCategory.matching("hybrid state").contains(.jobs))
        XCTAssertTrue(SettingsCategory.matching("API key").contains(.sources))
        XCTAssertTrue(SettingsCategory.matching("auto update").contains(.updates))
        XCTAssertEqual(SettingsCategory.matching("what's new"), [.updates])
        XCTAssertEqual(SettingsCategory.matching("changelog"), [.updates])
        XCTAssertTrue(SettingsCategory.matching("scam").contains(.safety))
        XCTAssertTrue(SettingsCategory.matching("zzzzzz").isEmpty)
    }
}
