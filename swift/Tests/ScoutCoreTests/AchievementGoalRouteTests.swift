import XCTest
@testable import ScoutCore

final class AchievementGoalRouteTests: XCTestCase {
    func testStarterSearchAndShortlistGoalsLeadToJobs() {
        for id in ["starter-search2", "starter-search3", "starter-searchday1", "starter-searchday2", "searchshortlist-1", "searchshortlist-7"] {
            XCTAssertEqual(achievementGoalDestination(id: id, have: 0, goal: 1, earned: false), .jobs, id)
        }
    }

    func testExistingShortcutsKeepTheirDestinations() {
        XCTAssertEqual(achievementGoalDestination(id: "saved-5", have: 1, goal: 2, earned: false), .saved)
        XCTAssertEqual(achievementGoalDestination(id: "carefulresearch-10", have: 3, goal: 10, earned: false), .check)
        XCTAssertEqual(achievementGoalDestination(id: "interviewnotes-5", have: 1, goal: 5, earned: false), .applied)
    }

    func testStarterGoalsFavorFewerStepsThenProgressAndAvailableActions() {
        let goals = [
            (id: "another-one-step", have: 0, goal: 1),
            (id: "starter-search2", have: 0, goal: 2),
            (id: "starter-searchday1", have: 0, goal: 1),
            (id: "starter-search3", have: 2, goal: 3),
            (id: "custom-in-progress", have: 1, goal: 2)
        ]
        let sorted = goals.sorted {
            starterAchievementPriority(id: $0.id, have: $0.have, goal: $0.goal)
                < starterAchievementPriority(id: $1.id, have: $1.have, goal: $1.goal)
        }
        XCTAssertEqual(sorted.map(\.id), [
            "starter-search3", "custom-in-progress", "starter-searchday1", "another-one-step", "starter-search2"
        ])
    }

    func testFinishedAndUnrelatedGoalsHaveNoShortcut() {
        XCTAssertNil(achievementGoalDestination(id: "starter-search2", have: 0, goal: 2, earned: true))
        XCTAssertNil(achievementGoalDestination(id: "searchshortlist-1", have: 1, goal: 1, earned: false))
        XCTAssertNil(achievementGoalDestination(id: "searchshortlist-1", have: 0, goal: 0, earned: false))
        XCTAssertNil(achievementGoalDestination(id: "starter-goal2", have: 0, goal: 2, earned: false))
    }
}
