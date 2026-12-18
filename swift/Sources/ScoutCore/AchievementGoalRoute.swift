private let starterSearchGoals: Set<String> = [
    "starter-search2", "starter-search3", "starter-searchday1", "starter-searchday2"
]

private let goalRoutes: [(page: PerchPage, prefixes: [String])] = [
    (.jobs, ["searches-", "found-", "newjobs-", "bigsearch-", "fast-", "searchdays-",
             "searcharchive-", "comparisonexport-", "quickarchivereview-", "archiveinsight-", "searchshortlist-"]),
    (.saved, ["saved-", "routine-shortlist-", "path-plan-"]),
    (.check, ["checks-", "caught-", "routine-check-", "carefulresearch-"]),
    (.applied, ["interviews-", "offers-", "scheduled-", "interviewnotes-", "interviewtrail-"])
]

/// Shortcuts help with unfinished goals only. This never changes badge progress.
func achievementGoalDestination(id: String, have: Int, goal: Int, earned: Bool) -> PerchPage? {
    guard !earned, goal > 0, have < goal else { return nil }
    if starterSearchGoals.contains(id) { return .jobs }
    return goalRoutes.first { $0.prefixes.contains { id.hasPrefix($0) } }?.page
}
