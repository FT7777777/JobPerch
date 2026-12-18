enum ArchiveEmptyState: Equatable {
    case emptySnapshot, emptyComparison, filteredOut
}

/// A filter reset is useful only if the unfiltered source has rows to show.
func archiveEmptyState(comparing: Bool, sourceHasJobs: Bool, hasFilters: Bool) -> ArchiveEmptyState {
    if sourceHasJobs && hasFilters { return .filteredOut }
    return comparing ? .emptyComparison : .emptySnapshot
}
