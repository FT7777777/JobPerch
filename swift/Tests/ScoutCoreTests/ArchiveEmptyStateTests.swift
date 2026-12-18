import XCTest
@testable import ScoutCore

final class ArchiveEmptyStateTests: XCTestCase {
    func testFilterResetIsOfferedWhenThereAreUnderlyingJobs() {
        XCTAssertEqual(archiveEmptyState(comparing: false, sourceHasJobs: true, hasFilters: true), .filteredOut)
        XCTAssertEqual(archiveEmptyState(comparing: true, sourceHasJobs: true, hasFilters: true), .filteredOut)
    }

    func testEmptyComparisonIsDistinguishedEvenWithActiveFilters() {
        XCTAssertEqual(archiveEmptyState(comparing: true, sourceHasJobs: false, hasFilters: true), .emptyComparison)
        XCTAssertEqual(archiveEmptyState(comparing: true, sourceHasJobs: false, hasFilters: false), .emptyComparison)
    }

    func testEmptyCategoryOffersCommonJobsButNeverOverridesFilterReset() {
        XCTAssertEqual(archiveEmptyState(comparing: true, sourceHasJobs: false, hasFilters: false,
                                         canShowCommonJobs: true), .commonJobsAvailable)
        XCTAssertEqual(archiveEmptyState(comparing: true, sourceHasJobs: true, hasFilters: true,
                                         canShowCommonJobs: true), .filteredOut)
        XCTAssertEqual(archiveEmptyState(comparing: false, sourceHasJobs: false, hasFilters: false,
                                         canShowCommonJobs: true), .emptySnapshot)
    }

    func testEmptySnapshotDoesNotOfferAnIneffectiveFilterReset() {
        XCTAssertEqual(archiveEmptyState(comparing: false, sourceHasJobs: false, hasFilters: true), .emptySnapshot)
        XCTAssertEqual(archiveEmptyState(comparing: false, sourceHasJobs: false, hasFilters: false), .emptySnapshot)
    }
}
