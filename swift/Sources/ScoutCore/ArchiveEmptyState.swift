enum ArchiveEmptyState: Equatable {
    case emptySnapshot, emptyComparison, commonJobsAvailable, filteredOut
}

/// A filter reset is useful only if the unfiltered source has rows to show.
func archiveEmptyState(comparing: Bool, sourceHasJobs: Bool, hasFilters: Bool,
                       canShowCommonJobs: Bool = false) -> ArchiveEmptyState {
    if sourceHasJobs && hasFilters { return .filteredOut }
    if comparing && !sourceHasJobs && canShowCommonJobs { return .commonJobsAvailable }
    return comparing ? .emptyComparison : .emptySnapshot
}
