import XCTest
@testable import ScoutCore

final class EngineTests: XCTestCase {
    func testBoardCandidatesPrioritizeFreshListingsWithoutDroppingAny() {
        var old = Job(id: "old", title: "Agent", company: "A")
        old.posted = Date(timeIntervalSince1970: 10)
        var fresh = Job(id: "fresh", title: "Agent", company: "B")
        fresh.posted = Date(timeIntervalSince1970: 20)
        var tie = fresh
        tie.id = "tie"
        let unknown = Job(id: "unknown", title: "Agent", company: "C")
        XCTAssertEqual(prioritizedBoardCandidates([old, unknown, fresh, tie]).map(\.id), ["fresh", "tie", "old", "unknown"])
    }


    func testKeywordSlidingWindowKeepsOriginalOrder() async throws {
        let completed = Locked([String]())
        let rows = try await employerKeywordPages(["probe", "slow", "fast", "next"], concurrency: 2,
                                                    deadline: Date().addingTimeInterval(5)) { query -> [String] in
            if query == "slow" { try await Task.sleep(nanoseconds: 180_000_000) }
            completed.with { $0.append(query) }
            return [query]
        }
        XCTAssertEqual(rows, ["probe", "slow", "fast", "next"])
        XCTAssertEqual(completed.get.first, "probe")
        XCTAssertTrue((completed.get.firstIndex(of: "next") ?? 4) < (completed.get.firstIndex(of: "slow") ?? 0))
    }


    func testBoardTermRotationPreservesBoundAndUniqueTerms() {
        var settings = Settings()
        settings.categories = Categories.all
        settings.extraKeywords = ["special custom title"]
        let context = ScanContext(settings: settings)
        for local in [true, false] {
            for count in [1, 4, 12, 25] {
                let terms = context.boardTerms(count, source: "example-board", local: local)
                XCTAssertEqual(terms.count, count)
                XCTAssertEqual(Set(terms.map { $0.lowercased() }).count, count)
                XCTAssertEqual(terms, context.boardTerms(count, source: "example-board", local: local))
            }
        }
    }


    func testArchiveRenameAndTextExport() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var job = Job(id: "1", title: "Agent", company: "Example")
        job.url = "https://example.com/apply"
        let snapshot = SavedSearchSnapshot(name: "Original", jobs: [job])
        try SavedSearchArchive.save(snapshot, in: directory)
        let renamed = try SavedSearchArchive.rename(snapshot, to: " Support ", in: directory)
        XCTAssertEqual(renamed.id, snapshot.id)
        XCTAssertEqual(renamed.savedAt, snapshot.savedAt)
        XCTAssertEqual(try SavedSearchArchive.load(in: directory).first?.name, "Support")
        let text = String(decoding: SearchResultExport.text([job]), as: UTF8.self)
        XCTAssertTrue(text.contains("1. Agent"))
        XCTAssertTrue(text.contains(job.url))
        XCTAssertFalse(SearchResultExport.filename("a/b:c").contains("/"))
    }


    func testSearchExportEscapesCSVAndNeutralizesFormulas() throws {
        var job = Job(id: "1", title: "Support, \"Agent\"", company: "=1+1")
        job.followUrl = "https://example.com/apply"
        job.lastRetrieved = Date(timeIntervalSince1970: 0)
        job.eligibleStateCodes = ["GA", "FL"]
        job.reqs.benefits = ["Health insurance"]
        job.skills = ["=unsafe formula"]
        let csv = String(decoding: SearchResultExport.csv([job]), as: UTF8.self)
        XCTAssertTrue(csv.contains("Last retrieved,Eligible states,Education,Experience,Benefits,Skills"))
        XCTAssertTrue(csv.contains("1970-01-01T00:00:00Z"))
        XCTAssertTrue(csv.contains("GA; FL"))
        XCTAssertTrue(csv.contains("Health insurance"))
        XCTAssertTrue(csv.contains("'=unsafe formula"))
        XCTAssertTrue(csv.contains("\"Support, \"\"Agent\"\"\""))
        XCTAssertTrue(csv.contains("\"'=1+1\""))
        XCTAssertTrue(csv.contains("https://example.com/apply"))
        let data = try SearchResultExport.json([job])
        XCTAssertEqual(try JSONDecoder().decode([Job].self, from: data).first?.id, job.id)
    }

    func testSavedSearchArchivePersistsSeparateSnapshots() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let job = Job(id: "1", title: "Agent", company: "Example")
        let first = SavedSearchSnapshot(name: "First search", jobs: [job])
        let second = SavedSearchSnapshot(name: "Second search", jobs: [job])
        try SavedSearchArchive.save(first, in: directory)
        try SavedSearchArchive.save(second, in: directory)
        let saved = try SavedSearchArchive.load(in: directory)
        XCTAssertEqual(Set(saved.map(\.id)), Set([first.id, second.id]))
        XCTAssertEqual(saved.first?.jobs.first?.id, job.id)
        try SavedSearchArchive.remove(first, in: directory)
        XCTAssertEqual(try SavedSearchArchive.load(in: directory).map(\.id), [second.id])
    }


    func testSearchLogoReflectsAtBothEdges() {
        XCTAssertEqual(SearchLogoBounce.axis(distance: 25, span: 100).position, 25)
        XCTAssertEqual(SearchLogoBounce.axis(distance: 100, span: 100).position, 100)
        XCTAssertEqual(SearchLogoBounce.axis(distance: 100, span: 100).hits, 1)
        XCTAssertEqual(SearchLogoBounce.axis(distance: 125, span: 100).position, 75)
        XCTAssertEqual(SearchLogoBounce.axis(distance: 200, span: 100).position, 0)
        XCTAssertEqual(SearchLogoBounce.axis(distance: 225, span: 100).position, 25)
        XCTAssertEqual(SearchLogoBounce.axis(distance: 225, span: 100).hits, 2)
        XCTAssertEqual(SearchLogoBounce.axis(distance: 500, span: 0).position, 0)
        XCTAssertEqual(SearchLogoBounce.axis(distance: 6025, span: 100).position, 25)
    }


    func testUnifiedContactCenterPresetAcrossChannelsAndIndustries() {
        var settings = Settings()
        settings.filterIndustries = ["Insurance"]
        settings.filterCategories = [Cat.insClaim]
        settings.setSearchStates(["GA", "TX"])
        let modes = settings.workModes
        JobSearchPreset.callCenter.apply(to: &settings)
        XCTAssertEqual(Set(settings.categories), Set([Cat.service, Cat.callCenter, Cat.chat]))
        XCTAssertTrue(settings.filterIndustries.isEmpty)
        XCTAssertTrue(settings.filterCategories.isEmpty)
        XCTAssertEqual(settings.searchStates, ["GA", "TX"])
        XCTAssertEqual(settings.workModes, modes)
        let context = ScanContext(settings: settings)
        for title in ["Patient Contact Center Agent", "Telephone Banking Representative", "Insurance Customer Service Representative", "Live Chat Agent", "Email Support Specialist", "Phone Customer Support Representative", "Member Contact Center Representative"] {
            XCTAssertTrue(context.wantTitle(title), title)
        }
        XCTAssertFalse(context.wantTitle("Software Engineer"))
        XCTAssertFalse(context.wantTitle("Senior Call Center Manager"))
        XCTAssertEqual(JobTypePreset.allCases.filter { $0 == .callCenter }.count, 1)
    }


    func testJobTypePresetsAreUniqueAndKeepOtherFilters() {
        XCTAssertEqual(Categories.searchGroups.flatMap(\.categories).filter { $0 == Cat.callCenter }.count, 1)
        for preset in JobTypePreset.allCases {
            XCTAssertFalse(preset.categories.isEmpty)
            XCTAssertEqual(Set(preset.categories).count, preset.categories.count)
            XCTAssertTrue(Set(preset.categories).isSubset(of: Set(Categories.all)))
        }
        var settings = Settings()
        settings.extraKeywords = ["custom"]
        settings.days = 14
        settings.filterIndustries = ["Healthcare"]
        settings.filterCategories = [Cat.health]
        var expected = settings
        expected.categories = [Cat.service, Cat.callCenter, Cat.chat]
        expected.filterIndustries = []
        expected.filterCategories = []
        JobTypePreset.callCenter.apply(to: &settings)
        XCTAssertEqual(settings, expected)
    }

    func testSearchPresetsChangeOnlyAdvertisedSettings() {
        var settings = Settings()
        settings.categories = [Cat.callCenter]
        settings.requireDirectLink = true
        settings.scamLevel = "strict"
        settings.setSearchStates(["GA", "TX"])
        var expected = settings
        expected.days = 1
        expected.searchSpeed = "fast"
        JobSearchPreset.fresh.apply(to: &settings)
        XCTAssertEqual(settings, expected)
        expected.workModes = Set(WorkMode.allCases)
        JobSearchPreset.allModes.apply(to: &settings)
        XCTAssertEqual(settings, expected)
    }


    func testKeywordPageStopSignalPreventsFurtherPagination() async throws {
        let halted = Locked(false)
        let calls = Locked([String]())
        let rows = try await employerKeywordPages(["first", "limited", "later"], concurrency: 1,
                                                    deadline: Date().addingTimeInterval(5),
                                                    onStop: { halted.with { $0 = true } }) { q -> [String] in
            calls.with { $0.append(q) }
            if q == "limited" { throw HTTPError(code: 429) }
            return [q]
        }
        XCTAssertEqual(rows, ["first"])
        XCTAssertTrue(halted.get)
        XCTAssertEqual(calls.get, ["first", "limited"])
    }


    func testEmployerKeywordPagesRetainOrderAndRecoverFromKeywordFailure() async throws {
        let rows = try await employerKeywordPages(["bad", "a", "b", "c"], concurrency: 3,
                                                   deadline: Date().addingTimeInterval(5)) { query -> [String] in
            if query == "bad" { throw ReplyError() }
            if query == "b" { try await Task.sleep(nanoseconds: 30_000_000) }
            return [query]
        }
        XCTAssertEqual(rows, ["a", "b", "c"])
    }

    func testEmployerKeywordPagesStopOnRateLimitedProbe() async {
        let calls = Locked(0)
        do {
            let _: [String] = try await employerKeywordPages(["a", "b", "c"], concurrency: 4,
                                                              deadline: Date().addingTimeInterval(5)) { _ in
                calls.with { $0 += 1 }
                throw HTTPError(code: 429)
            }
            XCTFail("Expected rate limit")
        } catch let error as HTTPError {
            XCTAssertEqual(error.code, 429)
        } catch {
            XCTFail("Unexpected error")
        }
        XCTAssertEqual(calls.get, 1)
    }

    func testEmployerKeywordConcurrencyRespectsSpeed() {
        var settings = Settings()
        for (mode, expected) in [("gentle", 1), ("normal", 3), ("fast", 4)] {
            settings.searchSpeed = mode
            XCTAssertEqual(ScanContext(settings: settings).keywordQueryConcurrency, expected)
        }
    }


    func testConcurrentDirectLinkRequestsShareResolution() async {
        let calls = Locked(0)
        let memo = DirectLinkMemo(resolver: { url in
            calls.with { $0 += 1 }
            try? await Task.sleep(nanoseconds: 50_000_000)
            return ("", url)
        })
        let url = "https://example.com/jobs?id=1"
        async let first = memo.resolve(url)
        async let second = memo.resolve(url)
        let results = await (first, second)
        XCTAssertEqual(results.0?.url, url)
        XCTAssertEqual(results.1?.url, url)
        XCTAssertEqual(calls.get, 1)
        let other = await memo.resolve("https://example.com/jobs?id=2")
        XCTAssertEqual(other?.url, "https://example.com/jobs?id=2")
        XCTAssertEqual(calls.get, 2)
    }

    func testFailedDirectLinkResolutionCanRetry() async {
        let calls = Locked(0)
        let memo = DirectLinkMemo(resolver: { url in
            let n = calls.with { count in count += 1; return count }
            return n == 1 ? nil : ("", url)
        })
        let url = "https://example.com/jobs?id=1"
        let first = await memo.resolve(url)
        let second = await memo.resolve(url)
        XCTAssertNil(first)
        XCTAssertEqual(second?.url, url)
        XCTAssertEqual(calls.get, 2)
    }

    func testJobBoardDomainClassification() {
        XCTAssertTrue(isJobBoard("https://indeed.com/viewjob"))
        XCTAssertTrue(isJobBoard("https://uk.indeed.com/viewjob"))
        XCTAssertTrue(isJobBoard("https://www.jobs.indeed.com/viewjob"))
        XCTAssertFalse(isJobBoard("https://notindeed.com/viewjob"))
        XCTAssertFalse(isJobBoard("https://indeed.com.example.org/viewjob"))
    }


    func testWorkdayQueryConcurrencyFollowsSearchSpeed() {
        var settings = Settings()
        for (mode, expected) in [("gentle", 4), ("normal", 6), ("fast", 8)] {
            settings.searchSpeed = mode
            XCTAssertEqual(ScanContext(settings: settings).workdayQueryConcurrency, expected)
        }
    }

    func testBatchedRejectionsUseExistingReportGroups() {
        XCTAssertEqual(scanRejectionGroup("possible scam: suspicious link"), "possible scams")
        XCTAssertEqual(scanRejectionGroup("closed: expired"), "closed or expired")
        XCTAssertEqual(scanRejectionGroup("advanced filter: schedule"), "excluded by advanced filters")
        XCTAssertEqual(scanRejectionGroup("not one of your job types"), "outside selected job types")
        XCTAssertNil(scanRejectionGroup("unknown"))
    }


    func testBoardLinkConcurrencyRespectsSearchSpeed() {
        var settings = Settings()
        settings.searchSpeed = "gentle"
        XCTAssertEqual(ScanContext(settings: settings).boardLinkConcurrency, 16)
        settings.searchSpeed = "fast"
        XCTAssertEqual(ScanContext(settings: settings).boardLinkConcurrency, 24)
        settings.searchSpeed = "normal"
        XCTAssertEqual(ScanContext(settings: settings).boardLinkConcurrency, 16)
    }

    func testParallelEmptyAndNonpositiveLimits() async {
        let count = Locked(0)
        await parallel(0, 10) { _ in count.with { $0 += 1 } }
        await parallel(4, 0) { _ in count.with { $0 += 1 } }
        XCTAssertEqual(count.get, 0)
        await parallel(4, 10) { _ in count.with { $0 += 1 } }
        XCTAssertEqual(count.get, 10)
    }


    func testSearchTitleNormalizationAndWholeRegexMatches() {
        let context = ScanContext(settings: Settings())
        for title in ["Remote - Customer Service", "Job Posting Title: Analyst", "  Support   Agent  ", "Équipe – Support", ""] {
            XCTAssertEqual(context.cleanedTitle(title), cleanTitle(title))
            XCTAssertEqual(context.cleanedTitle(title), cleanTitle(title))
        }
        let expression = Rx(#"(a)(b)?"#)
        let input = "ab a ab"
        XCTAssertEqual(expression.all(input), expression.allGroups(input).map { $0[0] })
    }

    func testCompiledBoardFieldsPreservePathsAndFallbacks() {
        let item = J(["title": "Support", "locations": [["name": "Georgia"], ["name": "Texas"]],
                      "company": ["name": "Example"], "pay": ["amount": 18]] as [String: Any])
        let fields = BoardFieldReader(["title": "missing|title", "locations": "locations.*.name",
                                      "company": "company.name", "first": "locations.0.name",
                                      "pay": "pay.amount", "constant": "=Remote", "empty": "missing"])
        XCTAssertEqual(fields.value(item, "title").string, "Support")
        XCTAssertEqual(fields.value(item, "locations").string, "Georgia; Texas")
        XCTAssertEqual(fields.value(item, "company").string, "Example")
        XCTAssertEqual(fields.value(item, "first").string, "Georgia")
        XCTAssertEqual(fields.value(item, "pay").double, 18)
        XCTAssertEqual(fields.value(item, "constant").string, "Remote")
        XCTAssertFalse(fields.value(item, "empty").exists)
        XCTAssertFalse(fields.value(item, "unknown").exists)
    }

    func testDirectLinkMemoIsBoundedAndKeepsExactURLs() {
        let memo = DirectLinkMemo(capacity: 1)
        let first = "https://example.com/jobs?id=1"
        let second = "https://example.com/jobs?id=2"
        XCTAssertNil(memo.lookup(first))
        memo.remember(("Greenhouse", first), for: first)
        XCTAssertEqual(memo.lookup(first)?.url, first)
        XCTAssertNil(memo.lookup(second))
        memo.remember(("", second), for: second)
        XCTAssertNil(memo.lookup(second))
        XCTAssertEqual(memo.lookup(first)?.ats, "Greenhouse")
    }

    func testCachedDateCodingPreservesLegacyFormats() throws {
        let base = try XCTUnwrap(GoDate.parse("2026-12-16T12:00:00Z"))
        XCTAssertEqual(GoDate.parse("2026-12-16T07:00:00-05:00"), base)
        let fractional = try XCTUnwrap(GoDate.parse("2026-12-16T12:00:00.123456789Z"))
        XCTAssertEqual(fractional.timeIntervalSince(base), 0.123, accuracy: 0.001)
        XCTAssertEqual(GoDate.format(fractional), "2026-12-16T12:00:00.123Z")
        XCTAssertNil(GoDate.parse("0001-01-01T00:00:00Z"))
        let dates = onAllCores(200) { _ in GoDate.parse(GoDate.format(fractional)) }
        XCTAssertTrue(dates.allSatisfy { $0 == fractional })
    }

    func testFailedResultsWriteIsRetriedWithoutAnotherMutation() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: dir) }
        let store = Store(dir: dir)
        let target = dir.appendingPathComponent("results.json")
        try fm.removeItem(at: target)
        try fm.createDirectory(at: target, withIntermediateDirectories: false)
        // A nonempty directory cannot be replaced by an atomic file write.
        try Data("block".utf8).write(to: target.appendingPathComponent("block"))
        store.write { _, _, jobs in jobs = [Job(id: "retry", title: "Support Specialist", company: "Example")] }
        store.persist()
        try fm.removeItem(at: target)
        store.persist()
        let jobs = try JSONDecoder().decode([Job].self, from: Data(contentsOf: target))
        XCTAssertEqual(jobs.map(\.id), ["retry"])
    }

    func testProgressSnapshotOmitsUnchangedLiveResults() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let scanner = Scanner(store: Store(dir: directory))
        let initial = scanner.snapshot(since: nil)
        XCTAssertEqual(initial.progress, ScanProgress())
        XCTAssertEqual(initial.jobs?.count, 0)
        let unchanged = scanner.snapshot(since: initial.revision)
        XCTAssertNil(unchanged.jobs)
        XCTAssertEqual(unchanged.revision, initial.revision)
        XCTAssertEqual(unchanged.progress, initial.progress)
    }

    func testCachePruningPreservesFreshFilesAndDirectories() throws {
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: directory) }
        let now = Date()
        let old = directory.appendingPathComponent("old")
        let fresh = directory.appendingPathComponent("fresh")
        let subdirectory = directory.appendingPathComponent("folder")
        try Data("old".utf8).write(to: old)
        try Data("fresh".utf8).write(to: fresh)
        try fm.createDirectory(at: subdirectory, withIntermediateDirectories: true)
        try fm.setAttributes([.modificationDate: now.addingTimeInterval(-4 * 86400)], ofItemAtPath: old.path)
        try fm.setAttributes([.modificationDate: now.addingTimeInterval(-4 * 86400)], ofItemAtPath: subdirectory.path)
        Net.pruneCache(in: directory, now: now)
        XCTAssertFalse(fm.fileExists(atPath: old.path))
        XCTAssertTrue(fm.fileExists(atPath: fresh.path))
        XCTAssertTrue(fm.fileExists(atPath: subdirectory.path))
    }

    func testCachePruningEnforcesBudgetOldestFirst() throws {
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: directory) }
        let now = Date()
        let files = (0..<3).map { directory.appendingPathComponent("entry-\($0)") }
        for (index, file) in files.enumerated() {
            try Data(repeating: 42, count: 100).write(to: file)
            try fm.setAttributes([.modificationDate: now.addingTimeInterval(Double(index - 3) * 60)], ofItemAtPath: file.path)
        }
        Net.pruneCache(in: directory, now: now, maxBytes: 200)
        XCTAssertFalse(fm.fileExists(atPath: files[0].path))
        XCTAssertTrue(fm.fileExists(atPath: files[1].path))
        XCTAssertTrue(fm.fileExists(atPath: files[2].path))
    }

    func testBrowserSuggestionsRankExactBookmarksWithinPinGroups() {
        let bookmarks = [
            BrowserBookmark(url: "https://example.com/acme", name: "Jobs"),
            BrowserBookmark(url: "https://acme.example.com/jobs", name: "Acme"),
            BrowserBookmark(url: "https://another.example.com/acme", name: "Other", pinned: true)
        ]
        XCTAssertEqual(browserAddressSuggestions(query: "acme", bookmarks: bookmarks, history: []).map(\.url),
                       [bookmarks[2].url, bookmarks[1].url, bookmarks[0].url])
    }

    func testValidatedFeedCacheKeepsOriginalTimestamp() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let former = Net.cacheDir
        Net.cacheDir = root
        defer { Net.cacheDir = former; try? FileManager.default.removeItem(at: root) }
        let url = "https://example.invalid/full-feed"
        let file = root.appendingPathComponent(Net.cacheDigest(url))
        let bytes = Data("valid feed".utf8)
        try bytes.write(to: file)
        let old = Date().addingTimeInterval(-3600)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: file.path)
        let (loaded, retrieved) = try await Net.validatedCachedData(url, headers: [:], ttl: 21600) { $0 == bytes }
        XCTAssertEqual(loaded, bytes)
        XCTAssertEqual(retrieved.timeIntervalSince1970, old.timeIntervalSince1970, accuracy: 1)
    }

    func testCacheDigestPreservesExistingFileNames() {
        XCTAssertEqual(Net.cacheDigest(""), "da39a3ee5e6b4b0d3255bfef95601890afd80709")
        XCTAssertEqual(Net.cacheDigest("abc"), "a9993e364706816aba3e25717850c26c9cd0d89d")
        XCTAssertEqual(Net.cacheDigest("abc").count, 40)
    }

    func testBoardFailureReasonsDoNotExposeCredentials() {
        XCTAssertEqual(boardFailureReason(SkipError()), "API credentials not configured")
        XCTAssertEqual(boardFailureReason(TimeoutError()), "timed out")
        XCTAssertEqual(boardFailureReason(HTTPError(code: 429)), "rate limited")
        XCTAssertEqual(boardFailureReason(HTTPError(code: 403)), "access denied")
        XCTAssertEqual(boardFailureReason(HTTPError(code: 503)), "server unavailable")
        XCTAssertEqual(boardFailureReason(ReplyError()), "unexpected response")
        XCTAssertEqual(boardFailureReason(NSError(domain: "https://example.com?key=secret", code: 1)), "connection or response error")
    }

    func testUKGPaginationStopsAtRepeatedOrShortPages() {
        XCTAssertTrue(ukgHasMorePostings(received: 100, uniqueAdded: 100, pageSize: 100))
        XCTAssertTrue(ukgHasMorePostings(received: 100, uniqueAdded: 20, pageSize: 100))
        XCTAssertFalse(ukgHasMorePostings(received: 100, uniqueAdded: 0, pageSize: 100))
        XCTAssertFalse(ukgHasMorePostings(received: 25, uniqueAdded: 25, pageSize: 100))
        XCTAssertFalse(ukgHasMorePostings(received: 0, uniqueAdded: 0, pageSize: 100))
    }

    func testEmployerDescriptionFallback() {
        XCTAssertEqual(preferredPostingDescription("Customer support", html: "<p>Other text</p>"), "Customer support")
        XCTAssertTrue(preferredPostingDescription("  ", html: "<p>Customer support</p>").contains("Customer support"))
        XCTAssertTrue(preferredPostingDescription("", html: "").isEmpty)
    }

    func testEmployerNegativeCacheRespectsSearchCoverage() {
        let now = Date(timeIntervalSince1970: 86400 + 1800)
        var company = Company(id: "acme", name: "Acme", group: "Test", url: "https://example.com", enabled: true, origin: "manual")
        company.lastStatus = "nomatch"
        company.ats = "Workday"
        company.lastCheck = now.addingTimeInterval(-600)
        XCTAssertTrue(canReuseEmployerNoMatch(company, now: now))
        company.lastCheck = now.addingTimeInterval(-1900)
        XCTAssertFalse(canReuseEmployerNoMatch(company, now: now))
        company.ats = "Greenhouse"
        XCTAssertTrue(canReuseEmployerNoMatch(company, now: now))
        company.lastCheck = now.addingTimeInterval(-21600)
        XCTAssertFalse(canReuseEmployerNoMatch(company, now: now))
        company.lastCheck = now.addingTimeInterval(60)
        XCTAssertFalse(canReuseEmployerNoMatch(company, now: now))
        company.lastStatus = "error"
        company.lastCheck = now
        XCTAssertFalse(canReuseEmployerNoMatch(company, now: now))
    }

    func testEmployerQueryFailurePolicy() {
        for code in [401, 403, 429] {
            XCTAssertTrue(shouldStopEmployerQueries(HTTPError(code: code)))
        }
        for code in [400, 404, 500, 503] {
            XCTAssertFalse(shouldStopEmployerQueries(HTTPError(code: code)))
        }
        XCTAssertFalse(shouldStopEmployerQueries(ReplyError()))
    }

    func testWorkdayPaginationKeepsFullQueriesInPriorityOrder() {
        XCTAssertEqual(workdayNextQueries(["remote", "hybrid", "claims", "support"],
                                         full: ["support", "claims"]), ["claims", "support"])
        XCTAssertTrue(workdayNextQueries(["remote"], full: []).isEmpty)
        XCTAssertTrue(workdayNextQueries([], full: ["remote"]).isEmpty)
    }

    func testChunkedPostingProcessingPreservesOrderAndOptionalValues() {
        for count in [0, 1, 23, 24, 25, 101, 3000] {
            let expected = (0..<count).map { $0 * 2 }
            XCTAssertEqual(onAllCores(count) { $0 * 2 }, expected)
            let optional: [Int?] = onAllCores(count) { $0.isMultiple(of: 3) ? nil : $0 }
            XCTAssertEqual(optional, (0..<count).map { $0.isMultiple(of: 3) ? nil : $0 })
        }
    }

    func testRankedSearchResultsPreferCurrentResultsAndStableTies() {
        var a = Job(id: "a", title: "Support Specialist", company: "Acme")
        a.stars = 3
        a.firstSeen = Date(timeIntervalSince1970: 100)
        var b = a
        b.id = "b"
        var recent = a
        recent.id = "recent"
        recent.firstSeen = Date(timeIntervalSince1970: 200)
        var cached = a
        cached.id = "cached"
        cached.stars = 5
        cached.note = cachedBoardNote
        XCTAssertEqual(rankedSearchResults([cached, b, a, recent]).map(\.id), ["recent", "a", "b", "cached"])
        XCTAssertEqual(rankedSearchResults([recent, a, cached, b]).map(\.id), ["recent", "a", "b", "cached"])
    }

    func testSeparateBoardRequisitionsWithSameTitle() {
        var first = Job(id: "board:1", title: "Support Specialist", company: "Acme")
        first.source = "Board"
        first.url = "https://example.com/jobs/123?utm_source=feed"
        var second = first
        second.id = "board:2"
        second.url = "https://example.com/jobs/456"
        XCTAssertNotEqual(first.searchIdentityKey, second.searchIdentityKey)
        second.url = "https://example.com/jobs/123?utm_source=other"
        XCTAssertEqual(first.searchIdentityKey, second.searchIdentityKey)
        second.source = "Other Board"
        XCTAssertNotEqual(first.searchIdentityKey, second.searchIdentityKey)
        first.followUrl = "https://employer.example.com/jobs/123"
        second.followUrl = first.followUrl
        XCTAssertEqual(first.searchIdentityKey, second.searchIdentityKey)
    }

    func testBoardDuplicateLocationAndDetails() {
        var raw = Raw(id: "board:123", title: "Support Specialist")
        raw.location = "Atlanta, GA"
        raw.workplace = "hybrid"
        raw.url = "https://example.com/jobs/123"
        raw.desc = "Answer customer questions."
        let first = BoardJob(raw: raw, company: "Acme", source: "Board")
        raw.desc = "Answer customer questions and maintain customer records."
        raw.pay = "$25/hour"
        raw.posted = Date(timeIntervalSince1970: 100)
        let richer = BoardJob(raw: raw, company: "Acme", source: "Board")
        XCTAssertTrue(sameBoardPosting(first, richer))
        let best = preferredBoardPosting(first, richer)
        XCTAssertEqual(best.raw.id, first.raw.id)
        XCTAssertEqual(best.raw.desc, richer.raw.desc)
        XCTAssertEqual(best.raw.pay, richer.raw.pay)
        XCTAssertEqual(best.raw.posted, richer.raw.posted)
        raw.location = "Austin, TX"
        XCTAssertFalse(sameBoardPosting(first, BoardJob(raw: raw, company: "Acme", source: "Board")))
        var ga = Job(id: "ga", title: "Support Specialist", company: "Acme")
        ga.workMode = .hybrid
        ga.location = "Atlanta, GA"
        ga.followUrl = raw.url
        var tx = ga
        tx.id = "tx"
        tx.location = "Austin, TX"
        XCTAssertNotEqual(ga.searchIdentityKey, tx.searchIdentityKey)
    }

    func testFreeTextBoardsHonorCustomKeywords() throws {
        var s = Settings()
        s.categories = [Cat.data]
        s.extraKeywords = ["payroll assistant", "C++ support"]
        let sc = ScanContext(settings: s)
        let boards = builtInSources()
        for name in ["Himalayas", "USAJOBS", "USAJOBS (local)"] {
            let board = try XCTUnwrap(boards.first { $0.name == name })
            let queries = sourceSearchQueries(board, sc)
            XCTAssertEqual(queries.first, "payroll assistant")
            XCTAssertTrue(queries.contains("C++ support"))
            XCTAssertTrue(queries.contains("data entry"))
        }
        let remotive = try XCTUnwrap(boards.first { $0.name == "Remotive" })
        XCTAssertEqual(sourceSearchQueries(remotive, sc), [""])
        XCTAssertEqual(remotive.url, "https://remotive.com/api/remote-jobs")
        var old = remotive
        old.url = "https://remotive.com/api/remote-jobs?{q}"
        old.rawQueries = true
        old.queries = ["category=customer-support"]
        XCTAssertEqual(fullFeedSource(old).url, remotive.url)
        XCTAssertEqual(sourceSearchQueries(old, sc), [""])
        let wwr = try XCTUnwrap(boards.first { $0.name == "We Work Remotely" })
        XCTAssertEqual(wwr.url, "https://weworkremotely.com/remote-jobs.rss")
        XCTAssertEqual(sourceSearchQueries(wwr, sc), [""])
        let jobicy = try XCTUnwrap(boards.first { $0.name == "Jobicy" })
        XCTAssertEqual(sourceSearchQueries(jobicy, sc), jobicy.queries ?? [""])
    }

    func testNestedBoardResponsePreservesPostingObjects() throws {
        let response = J(["groups": [["jobs": [["id": "a"], ["id": "b"]]], ["jobs": [["id": "c"]]]]])
        let items = try boardResponseItems(response, items: "groups.*.jobs")
        XCTAssertEqual(items.map { $0["id"].string }, ["a", "b", "c"])
        XCTAssertTrue(try boardResponseItems(J(["groups": []]), items: "groups.*.jobs").isEmpty)
        XCTAssertThrowsError(try boardResponseItems(J(["groups": [["jobs": "invalid"]]]), items: "groups.*.jobs"))
        XCTAssertThrowsError(try boardResponseItems(response, items: "groups.9.jobs"))
    }

    func testBoardResponseDistinguishesEmptyFromMalformed() throws {
        let empty = J(["jobs": [Any]()])
        XCTAssertTrue(try boardResponseItems(empty, items: "jobs").isEmpty)
        XCTAssertThrowsError(try boardResponseItems(J(["error": "unavailable"]), items: "jobs"))
        XCTAssertThrowsError(try boardResponseItems(J(["jobs": "temporarily unavailable"]), items: "jobs"))
        XCTAssertEqual(try boardResponseItems(J([["id": "one"]]), items: "").count, 1)
    }

    func testUndatedRepostsRespectOriginalListingAge() {
        let cutoff = Date(timeIntervalSince1970: 10000)
        let older = cutoff.addingTimeInterval(-3600)
        let newer = cutoff.addingTimeInterval(3600)
        var job = Job(id: "new-feed-id", title: "Customer Service Representative", company: "Acme")
        job.followUrl = "https://example.com/careers/jobs/123"
        XCTAssertTrue(undatedPostingOutsideWindow(job, previouslySeen: nil, previouslyListed: older, cutoff: cutoff))
        XCTAssertFalse(undatedPostingOutsideWindow(job, previouslySeen: nil, previouslyListed: newer, cutoff: cutoff))
        XCTAssertFalse(undatedPostingOutsideWindow(job, previouslySeen: nil, previouslyListed: older, cutoff: nil))
        job.posted = newer
        XCTAssertFalse(undatedPostingOutsideWindow(job, previouslySeen: older, previouslyListed: older, cutoff: cutoff))
        job.posted = nil
        job.followUrl = ""
        XCTAssertFalse(undatedPostingOutsideWindow(job, previouslySeen: nil, previouslyListed: older, cutoff: cutoff))
        XCTAssertTrue(undatedPostingOutsideWindow(job, previouslySeen: older, previouslyListed: nil, cutoff: cutoff))
    }

    func testSearchCacheRespectsSourceAndFilterChanges() {
        var settings = Settings()
        settings.categories = [Cat.service]
        settings.requirePay = false
        settings.requireDirectLink = false
        let original = searchKey(settings)
        settings.disabledBoards = ["Board"]
        XCTAssertNotEqual(searchKey(settings), original)
        settings.disabledBoards = []
        settings.useFeeds = false
        XCTAssertNotEqual(searchKey(settings), original)
        settings.useFeeds = true
        settings.joobleKey = "secret-test-value"
        XCTAssertNotEqual(searchKey(settings), original)
        XCTAssertFalse(searchKey(settings).contains("secret-test-value"))
        var job = Job(id: "board:1", title: "Customer Service Representative", company: "Acme")
        job.source = "Board"
        job.scope = "US-wide"
        job.location = "United States"
        job.eligibleStateCodes = ["GA"]
        XCTAssertTrue(cachedJobMatchesSearch(job, sc: ScanContext(settings: settings), settings: settings))
        settings.disabledBoards = ["Board"]
        XCTAssertFalse(cachedJobMatchesSearch(job, sc: ScanContext(settings: settings), settings: settings))
        settings.disabledBoards = []
        settings.requirePay = true
        XCTAssertFalse(cachedJobMatchesSearch(job, sc: ScanContext(settings: settings), settings: settings))
    }

    func testTemporaryBoardRecoveryIsBounded() throws {
        let now = Date(timeIntervalSince1970: 200000)
        var job = Job(id: "board:1", title: "Support Specialist", company: "Acme")
        job.source = "Board"
        job.url = "https://example.com/jobs/1"
        job.lastRetrieved = now.addingTimeInterval(-3600)
        let restored = try JSONDecoder().decode(Job.self, from: JSONEncoder().encode(job))
        XCTAssertEqual(restored.lastRetrieved, job.lastRetrieved)
        let issues = ["Board": "partial: search time limit reached [2/3 requests answered; 1/2 states answered]"]
        XCTAssertTrue(canRecoverBoardJob(job, issues: issues, observed: [], now: now, cutoff: nil))
        XCTAssertFalse(canRecoverBoardJob(job, issues: issues, observed: [job.id], now: now, cutoff: nil))
        XCTAssertFalse(canRecoverBoardJob(job, issues: ["Board": "access denied"], observed: [], now: now, cutoff: nil))
        XCTAssertFalse(canRecoverBoardJob(job, issues: [:], observed: [], now: now, cutoff: nil))
        XCTAssertFalse(canRecoverBoardJob(job, issues: issues, observed: [], now: now.addingTimeInterval(86400), cutoff: nil))
        job.closes = now.addingTimeInterval(-1)
        XCTAssertFalse(canRecoverBoardJob(job, issues: issues, observed: [], now: now, cutoff: nil))
    }

    func testSmartRecruitersPagination() {
        XCTAssertEqual(smartRecruitersNextOffset(offset: 0, count: 100, total: 250, pageSize: 100), 100)
        XCTAssertEqual(smartRecruitersNextOffset(offset: 100, count: 100, total: 250, pageSize: 100), 200)
        XCTAssertNil(smartRecruitersNextOffset(offset: 200, count: 50, total: 250, pageSize: 100))
        XCTAssertNil(smartRecruitersNextOffset(offset: 0, count: 100, total: 100, pageSize: 100))
        XCTAssertEqual(smartRecruitersNextOffset(offset: 0, count: 100, total: 0, pageSize: 100), 100)
        XCTAssertNil(smartRecruitersNextOffset(offset: 0, count: 0, total: 0, pageSize: 100))
        XCTAssertNil(smartRecruitersNextOffset(offset: Int.max, count: 100, total: 0, pageSize: 100))
    }

    func testBoardSearchPlanPrioritizesCoverage() {
        let plan = boardSearchPlan(queries: ["support", "claims", "support"], pages: [0, 1, 1, 2])
        XCTAssertEqual(plan.map { "\($0.0):\($0.1)" },
                       ["support:0", "claims:0", "support:1", "claims:1", "support:2", "claims:2"])
        XCTAssertTrue(boardSearchPlan(queries: [], pages: [1]).isEmpty)
        XCTAssertTrue(boardSearchPlan(queries: ["support"], pages: []).isEmpty)
    }

    func testBuiltInSourcesLoad() {
        let s = builtInSources()
        XCTAssertGreaterThanOrEqual(s.count, 11)
        XCTAssertTrue(s.contains { $0.name == "Remotive" })
    }

    func testBoardJSONBodyEscapesSearchTerms() throws {
        let query = "customer \"care\" \\ support\n{page}"
        let data = try boardBody(#"{"keywords":"{q}","page":"{page}"}"#,
                                 q: query, page: 2, settings: Settings(), days: 7)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
        XCTAssertEqual(object["keywords"], query)
        XCTAssertEqual(object["page"], "2")
        XCTAssertThrowsError(try boardBody("not JSON", q: query, page: 1, settings: Settings(), days: 7))
    }

    func testSharedSearchState() throws {
        var settings = Settings()
        settings.homeState = "TX"
        settings.workModes = [.hybrid, .office]
        XCTAssertEqual(settings.searchStateName, "Texas")
        let body = try boardBody(#"{"location":"{state}"}"#, q: "support", page: 1, settings: settings, days: 7)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
        XCTAssertEqual(object["location"], "Texas")
        settings.workModes = [.hybrid]
        XCTAssertEqual(settings.searchStateName, "Texas")
        settings.workModes = [.office]
        XCTAssertEqual(settings.searchStateName, "Texas")
        settings.homeState = "GA"
        XCTAssertEqual(settings.searchStateName, "Georgia")
    }

    func testRegionalBoardSourcesRespectWorkModes() throws {
        let sources = builtInSources()
        for name in ["Adzuna", "Jooble"] {
            let remote = try XCTUnwrap(sources.first { $0.name == name })
            let local = try XCTUnwrap(sources.first { $0.name == name + " (local)" })
            XCTAssertTrue(remote.supports([.remote]))
            XCTAssertFalse(remote.supports([.hybrid, .office]))
            XCTAssertFalse(local.supports([.remote]))
            XCTAssertTrue(local.supports([.hybrid]))
            XCTAssertTrue(local.supports([.office]))
            XCTAssertTrue(local.supports([.remote, .hybrid, .office]))
            XCTAssertEqual(local.pages, [1, 2])
            XCTAssertEqual(local.requires, remote.requires)
            XCTAssertTrue((local.url + (local.body ?? "")).contains("{state}"))
        }
    }

    func testSavedFilesFromEarlierVersion() throws {
        let state = #"{"seen":{"a":"2026-12-13T20:10:00.123456789-05:00"},"applied":{},"hidden":{},"settings":{"days":3,"categories":["Data entry & admin"],"useSaved":true,"useFeeds":true,"requirePay":true,"homeState":"TX","autoSearch":"daily","autoTime":"08:00"},"lastScan":"2026-12-13T20:10:00-05:00","seedVersion":4,"searches":12,"tracker":{"j1":{"job":{"id":"j1","title":"CSR","company":"Humana","posted":"0001-01-01T00:00:00Z","new":true,"stars":4.5},"status":"Applied","notes":"","applied":"2026-12-13T19:00:00Z","updated":"2026-12-13T19:00:00Z"}}}"#
        let s = try JSONDecoder().decode(AppState.self, from: Data(state.utf8))
        XCTAssertEqual(s.settings.homeState, "TX")
        XCTAssertEqual(s.settings.dailySearchTime, "08:00")
        XCTAssertTrue(s.settings.categories.contains(Cat.callCenter))
        XCTAssertEqual(s.searches, 12)
        XCTAssertNotNil(s.seen["a"])
        XCTAssertNil(s.tracker["j1"]?.job.posted)
        XCTAssertEqual(s.tracker["j1"]?.job.isNew, true)
        // Round trip
        let again = try JSONDecoder().decode(AppState.self, from: try JSONEncoder().encode(s))
        XCTAssertEqual(again.tracker.count, 1)
    }

    func testEvaluateAndRate() {
        Home.set("GA")
        var st = Settings(); st.categories = Categories.all
        let sc = ScanContext(settings: st)
        var r = Raw(id: "x1", title: "Customer Service Representative - Remote")
        r.location = "Remote - US"; r.remote = true
        r.desc = "Answer calls from members. Pay range $18 - $21 per hour. High school diploma required. This is a full-time role."
        r.posted = Date()
        r.url = "https://careers.humana.com/jobs/x1"
        let (j0, why) = evaluate(r, company: "Humana", saved: true, sc: sc, settings: st, isBoard: false)
        XCTAssertEqual(why, "")
        guard var j = j0 else { return XCTFail("no job") }
        XCTAssertEqual(j.pay, "$18–$21/hr")
        XCTAssertEqual(j.jobType, "Full-time")
        XCTAssertEqual(j.degree, "No degree required")
        rate(&j, direct: true)
        XCTAssertGreaterThanOrEqual(j.stars, 4)
        var bad = r; bad.location = "Remote - Texas"
        XCTAssertEqual(evaluate(bad, company: "Humana", saved: true, sc: sc, settings: st, isBoard: false).1, "not open to your state")
    }

    func testRSSResponseCompleteness() {
        let empty = parseRSSReport(Data("<rss><channel></channel></rss>".utf8))
        XCTAssertTrue(empty.complete)
        XCTAssertTrue(empty.items.isEmpty)
        let html = parseRSSReport(Data("<html><body>Service unavailable</body></html>".utf8))
        XCTAssertFalse(html.complete)
        XCTAssertTrue(html.items.isEmpty)
        let broken = parseRSSReport(Data("<rss><channel><item><title>First job</title></item><item>".utf8))
        XCTAssertFalse(broken.complete)
        XCTAssertEqual(broken.items.first?["title"].string, "First job")
        let atom = parseRSSReport(Data("<feed></feed>".utf8))
        XCTAssertTrue(atom.complete)
    }

    func testAtomFeedPreservesContentAndApplicationLink() {
        let xml = #"<feed xmlns="http://www.w3.org/2005/Atom" xmlns:job="https://example.com/job"><entry><id>123</id><title>Support Specialist</title><job:company>Acme</job:company><link rel="alternate" href="https://example.com/jobs/123"/><link rel="self" href="https://example.com/feed/123"/><content type="xhtml"><div xmlns="http://www.w3.org/1999/xhtml"><p>Answer <b>customer</b> questions.</p><p>Paid training.</p><title>Nested heading</title></div></content></entry></feed>"#
        let items = parseRSS(Data(xml.utf8))
        XCTAssertEqual(items.count, 1)
        guard let item = items.first else { return }
        XCTAssertEqual(item["title"].string, "Support Specialist")
        XCTAssertEqual(item["guid"].string, "123")
        XCTAssertEqual(item["description"].string, item["content"].string)
        XCTAssertEqual(item["company"].string, "Acme")
        XCTAssertEqual(item["job:company"].string, "Acme")
        XCTAssertEqual(item["link"].string, "https://example.com/jobs/123")
        XCTAssertTrue(item["content"].string.contains("customer"))
        XCTAssertTrue(item["content"].string.contains("Paid training."))
    }

    func testRSSNestedDescriptionAndMultipleItems() {
        let xml = #"<rss><channel><item><title>First job</title><link>https://example.com/1</link><description>Start <b>here</b> and finish.</description></item><item><title>Second job</title><link>https://example.com/2</link><description><![CDATA[<p>Benefits included</p>]]></description></item></channel></rss>"#
        let items = parseRSS(Data(xml.utf8))
        XCTAssertEqual(items.count, 2)
        guard items.count == 2 else { return }
        XCTAssertTrue(items[0]["description"].string.contains("Start"))
        XCTAssertTrue(items[0]["description"].string.contains("here"))
        XCTAssertTrue(items[0]["description"].string.contains("finish."))
        XCTAssertEqual(items[1]["description"].string, "<p>Benefits included</p>")
        XCTAssertEqual(items[1]["link"].string, "https://example.com/2")
    }

    func testRSS() {
        let xml = #"<rss><channel><item><title>Acme: Support Rep</title><link>https://weworkremotely.com/x</link><pubDate>Mon, 08 Dec 2026 10:00:00 +0000</pubDate><description><![CDATA[<p>Hi</p>]]></description></item></channel></rss>"#
        let items = parseRSS(Data(xml.utf8))
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0]["title"].string, "Acme: Support Rep")
    }

    func testDirectLinks() {
        XCTAssertNotNil(followLink("https://boards.greenhouse.io/acme/jobs/123"))
        XCTAssertTrue(isJobBoard("https://remotive.com/remote-jobs/x"))
        XCTAssertFalse(isJobBoard("https://careers.acme.com/job/1"))
        XCTAssertEqual(companyBoardLink("https://humana.wd5.myworkdayjobs.com/en-US/Humana_External_Careers/job/Remote/CSR_R-1")?.url,
                       "https://humana.wd5.myworkdayjobs.com/en-US/Humana_External_Careers")
    }

    func testAchievements() {
        var s = AppState(); s.searches = 1
        let now = Date()
        for i in 0..<5 { s.tracker["t\(i)"] = Tracked(job: Job(id: "t\(i)", title: "CSR", company: "A"), applied: now.addingTimeInterval(Double(-i * 60))) }
        let r = achievements(&s, now: now)
        let ids = Set(r.fresh.map(\.id))
        XCTAssertTrue(ids.isSuperset(of: ["search1", "app1", "app5", "day5"]))
        XCTAssertTrue(achievements(&s, now: now).fresh.isEmpty)
    }

    func testManyAchievements() {
        var s = AppState()
        let r = achievements(&s)
        XCTAssertGreaterThan(r.all.count, 300)
        XCTAssertEqual(Set(r.all.map(\.id)).count, r.all.count, "badge ids must be unique")
        for g in Set(r.all.map(\.group)) { XCTAssertTrue(achievementGroups.contains(g), g) }
        XCTAssertTrue(r.fresh.isEmpty)
    }

    func testStreaksAndCounters() {
        var s = AppState()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        // Applied on 10 days in a row ending 20 days ago (so the current streak is 0 but the longest is 10).
        for d in 0..<10 {
            let when = cal.date(byAdding: .day, value: -(20 + d), to: today)!
            var j = Job(id: "j\(d)", title: "Call Center Rep", company: "C\(d)"); j.category = Cat.callCenter; j.payHourly = 21; j.stars = 6
            s.tracker[j.id] = Tracked(job: j, applied: when)
        }
        s.bump(Counter.jobsFound, by: 120)
        let st = computeStats(s)
        XCTAssertEqual(st.streak, 0)
        XCTAssertEqual(st.longestStreak, 10)
        XCTAssertEqual(st.companies, 10)
        XCTAssertEqual(st.payAtLeast[20], 10)
        XCTAssertEqual(st.perfect, 10)
        let ids = Set(achievements(&s).fresh.map(\.id))
        XCTAssertTrue(ids.isSuperset(of: ["streak7", "streak-10", "found-100", "type-call-center-10", "pay20-10", "perfect-10", "contact-10"]), "\(ids.sorted())")
    }

    func testOldSettingsGetNewDefaults() throws {
        let old = #"{"days": 7, "homeState": "TX", "sortBy": "pay"}"#
        let st = try JSONDecoder().decode(Settings.self, from: Data(old.utf8))
        XCTAssertEqual(st.days, 7); XCTAssertEqual(st.homeState, "TX")
        XCTAssertEqual(st.searchSpeed, "normal"); XCTAssertEqual(st.notifyMinNew, 1); XCTAssertTrue(st.showStars)
        XCTAssertTrue(st.useApplicationBrowser)
        XCTAssertEqual(st.openLinksWith, "safari"); XCTAssertTrue(st.jobTypesShown.isEmpty)
        let again = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(st))
        XCTAssertEqual(again, st)
    }

    func testCompetition() {
        var j = Job(id: "c1", title: "Call Center Agent", company: "A")
        j.category = Cat.callCenter; j.scope = "US-wide"; j.degree = "No degree required"; j.payHourly = 24
        j.posted = Date().addingTimeInterval(-10 * 86400); j.source = "Remotive"
        XCTAssertEqual(competition(j).level, "High")
        var k = Job(id: "c2", title: "Claims Examiner", company: "B")
        k.category = Cat.insClaim; k.scope = "Georgia"; k.degree = "Degree required"; k.posted = Date(); k.source = "Workday"; k.applyMins = 25
        XCTAssertEqual(competition(k).level, "Low")
    }

    func testResetView() {
        var st = Settings()
        XCTAssertFalse(st.viewIsCustom)
        st.sortBy = "pay"; st.groupBy = "industry"; st.filterIndustries = ["Insurance"]; st.viewOnlyNew = true; st.viewQuery = "chat"; st.days = 7
        XCTAssertTrue(st.viewIsCustom)
        st.resetView()
        XCTAssertFalse(st.viewIsCustom)
        XCTAssertEqual(st.days, 7, "other settings are kept")
    }

    func testCompletionBadges() {
        var s = AppState()
        let r = achievements(&s)
        XCTAssertEqual(r.all.first?.id, overallBadgeID)
        XCTAssertNil(r.all.first?.unlocked)
        let completions = r.all.filter { $0.group == completionGroup && $0.id != overallBadgeID }
        XCTAssertEqual(completions.count, achievementGroups.count - 1, "one per category")
        XCTAssertEqual(r.all.first?.goal, completions.count)
        // Each category can be completed with three badges, or fewer in small groups.
        for c in completions {
            let g = achievementGroups.first { "complete-" + slug($0) == c.id }
            XCTAssertNotNil(g)
            XCTAssertEqual(c.goal, min(3, r.all.filter { $0.group == g }.count))
        }
        let timing = r.all.filter { $0.group == "Timing" }
        for a in timing.prefix(2) { s.unlocked[a.id] = Date() }
        XCTAssertNil(achievements(&s).all.first { $0.id == "complete-" + slug("Timing") }?.unlocked)
        for a in timing.prefix(3) { s.unlocked[a.id] = Date() }
        let r2 = achievements(&s)
        XCTAssertNotNil(r2.all.first { $0.id == "complete-" + slug("Timing") }?.unlocked)
        XCTAssertNil(r2.all.first?.unlocked)
        XCTAssertFalse(r.all.contains { $0.id == "platinum" })
    }

    func testWeekReport() {
        let now = ISO8601DateFormatter().date(from: "2026-12-13T20:00:00Z")!   // a Sunday
        var st = AppState()
        st.settings.dailyGoal = 2
        func add(_ id: String, daysAgo: Double, cat: String, status: String = "Applied", company: String = "Acme") {
            var j = Job(id: id, title: "Agent", company: company); j.category = cat
            let when = now.addingTimeInterval(-daysAgo * 86400)
            var t = Tracked(job: j, status: status, applied: when); t.updated = when
            st.tracker[id] = t
        }
        add("a", daysAgo: 1, cat: Cat.chat); add("b", daysAgo: 1.1, cat: Cat.chat, company: "Beta"); add("c", daysAgo: 3, cat: Cat.data, status: "Interview")
        add("old", daysAgo: 10, cat: Cat.data)
        let h = HistoryEntry(id: "h1", started: now.addingTimeInterval(-86400), finished: now.addingTimeInterval(-86000), companies: 10, boards: 2, found: 50, new: 12,
                             filtered: ["possible scams": 4], days: 7, types: 3, stopped: false, jobs: [],
                             leftOut: [LeftOut(title: "Data Entry", company: "Amazon", url: "https://x.example", source: "Board", reason: "possible scam: claims to be Amazon but doesn't link to its hiring site")])
        let r = weekReport(st, history: [h], now: now)
        XCTAssertEqual(r.applied, 3)
        XCTAssertEqual(r.appliedBefore, 1)
        XCTAssertEqual(r.interviews, 1)
        XCTAssertEqual(r.goalDays, 1)
        XCTAssertEqual(r.companies, 2)
        XCTAssertEqual(r.topTypes.first?.name, Cat.chat)
        XCTAssertEqual(r.newJobs, 12); XCTAssertEqual(r.searches, 1); XCTAssertEqual(r.scamsBlocked, 4)
        XCTAssertEqual(r.impersonated.first?.name, "Amazon")
        XCTAssertTrue(r.headline.contains("3 applications"))
        // Time spent and energy check-ins.
        st.tracker["a"]?.minutes = 12; st.tracker["b"]?.minutes = 20
        st.energyLog[dayKey(now)] = 5; st.energyLog[dayKey(now.addingTimeInterval(-86400))] = 4; st.energyLog[dayKey(now.addingTimeInterval(-2 * 86400))] = 1
        st.energyLog[dayKey(now.addingTimeInterval(-9 * 86400))] = 3   // too long ago
        let r2 = weekReport(st, history: [h], now: now)
        XCTAssertEqual(r2.minutesSpent, 32); XCTAssertEqual(r2.timedApps, 2); XCTAssertEqual(r2.averageMinutes, 16)
        XCTAssertEqual(r2.energy.count, 3); XCTAssertEqual(r2.drainedDays, 2)
        XCTAssertEqual(r2.energy.last?.level, 5)
        XCTAssertTrue(r2.headline.contains("32 min applying"))
    }

    func testInterviewCalendar() {
        var j = Job(id: "i1", title: "Claims Processor", company: "Acme, Inc."); j.url = "https://acme.example/jobs/1"
        var t = Tracked(job: j, status: "Interview")
        XCTAssertNil(interviewICS(t))
        t.interviewAt = ISO8601DateFormatter().date(from: "2026-12-16T15:00:00Z")!
        t.interviewMinutes = 45; t.interviewLink = "https://zoom.us/j/123"
        let ics = interviewICS(t)!
        XCTAssertTrue(ics.hasPrefix("BEGIN:VCALENDAR\r\n"))
        XCTAssertTrue(ics.contains("DTSTART:20261216T150000Z"))
        XCTAssertTrue(ics.contains("DTEND:20261216T154500Z"))
        XCTAssertTrue(ics.contains("SUMMARY:Interview: Acme\\, Inc. (Claims Processor)"))
        XCTAssertTrue(ics.contains("TRIGGER:-PT60M"))
        XCTAssertTrue(ics.contains("URL:https://zoom.us/j/123"))
        // Saved and read back.
        let back = try! JSONDecoder().decode(Tracked.self, from: JSONEncoder().encode(t))
        XCTAssertEqual(back.interviewAt, t.interviewAt); XCTAssertEqual(back.interviewMinutes, 45); XCTAssertEqual(back.interviewLink, t.interviewLink)
        XCTAssertEqual(companyResearchLinks("Acme").count, 6)
    }

    func testInsights() {
        func job(_ id: String, _ cat: String, _ pay: Double, _ company: String, health: Bool = false, degree: String = "No degree required") -> Job {
            var j = Job(id: id, title: "Agent", company: company); j.category = cat; j.payHourly = pay; j.degree = degree
            if health { j.reqs.benefits = ["Health insurance"] }
            return j
        }
        let jobs = [job("1", Cat.chat, 16, "A", health: true), job("2", Cat.chat, 18, "B"), job("3", Cat.chat, 20, "C", health: true), job("4", Cat.chat, 0, "D"),
                    job("5", Cat.health, 22, "E", degree: "Degree required"), job("6", Cat.health, 24, "E")]
        let m = marketInsights(jobs)
        XCTAssertEqual(m.total, 6)
        XCTAssertEqual(m.types.first?.category, Cat.chat)
        let chat = m.types.first { $0.category == Cat.chat }!
        XCTAssertEqual(chat.jobs, 4); XCTAssertEqual(chat.withPay, 3)
        XCTAssertEqual(chat.medianPay, 18); XCTAssertEqual(chat.lowPay, 17); XCTAssertEqual(chat.highPay, 19)
        XCTAssertEqual(chat.share(chat.healthInsurance), 50)
        XCTAssertEqual(m.topPayers.first?.company, "E"); XCTAssertEqual(m.topPayers.first?.medianPay, 23)
        XCTAssertEqual(m.noDegreeShare, 83)
        XCTAssertEqual(hourlyText(18), "$18/hr"); XCTAssertEqual(hourlyText(18.5, yearly: true), "$18.50/hr (~$38k/yr)")
        XCTAssertEqual(marketInsights([]).total, 0)
    }

    func testOffers() {
        var a = Job(id: "a", title: "Chat Agent", company: "Alpha"); a.pay = "$17/hr"; a.payHourly = 17
        a.reqs.benefits = ["Health insurance", "Dental", "401(k)"]; a.reqs.setup = ["Equipment provided"]
        var b = Job(id: "b", title: "Data Entry", company: "Beta"); b.pay = "$20/hr"; b.payHourly = 20; b.reqs.other = ["Independent contractor (1099)"]
        var ta = Tracked(job: a, status: "Offer"); ta.offerPay = "$18.50/hr"
        let tb = Tracked(job: b, status: "Offer")
        XCTAssertEqual(offerHourly(ta), 18.5)
        XCTAssertEqual(offerHourly(tb), 20)
        var tc = tb; tc.offerPay = "42000"; XCTAssertEqual(offerHourly(tc), 42000.0 / 2080, accuracy: 0.01)
        let rows = compareOffers([ta, tb])
        let pay = rows.first { $0.label == "Pay" }!
        XCTAssertEqual(pay.values, ["$18.50/hr", "$20/hr"]); XCTAssertEqual(pay.best, [1])
        XCTAssertEqual(rows.first { $0.label == "Benefits" }!.best, [0])
        XCTAssertEqual(rows.first { $0.label == "Employee or contractor" }!.values, ["Employee", "Contractor (1099)"])
        XCTAssertEqual(rows.first { $0.label == "Equipment" }!.best, [0])
        XCTAssertTrue(offerNotes(tb).contains { $0.contains("15.3%") })
        // Saved and read back.
        var td = ta; td.offerDeadline = ISO8601DateFormatter().date(from: "2026-12-20T15:00:00Z")
        let back = try! JSONDecoder().decode(Tracked.self, from: JSONEncoder().encode(td))
        XCTAssertEqual(back.offerPay, "$18.50/hr"); XCTAssertEqual(back.offerDeadline, td.offerDeadline)
    }

    func testSearchKey() {
        var a = Settings(), b = Settings()
        XCTAssertEqual(searchKey(a), searchKey(b))
        b.categories = [Cat.chat]; XCTAssertNotEqual(searchKey(a), searchKey(b), "new job types mean checking every company again")
        b = a; b.days = 30; XCTAssertNotEqual(searchKey(a), searchKey(b))
        b = a; b.homeState = "TX"; XCTAssertNotEqual(searchKey(a), searchKey(b))
        b = a; b.textSize = "large"; XCTAssertEqual(searchKey(a), searchKey(b), "looks don't affect which jobs are found")
        a.categories = [Cat.data, Cat.chat]; b = a; b.categories = [Cat.chat, Cat.data]; XCTAssertEqual(searchKey(a), searchKey(b))
    }

    func testWhatsNew() {
        let log = """
        # WFHbook releases

        ## 2.3.10 — Dec 15, 2026
        - **Achievement popups.** Every new badge slides in.
        - Icons:
          - for job types
        Faster searches:

        ## 2.3.9 — Dec 15, 2026
        - Today's plan.

        ## 2.3.8 — Dec 14, 2026
        - Midnight black.
        """
        let all = parseChangelog(log)
        XCTAssertEqual(all.map(\.version), ["2.3.10", "2.3.9", "2.3.8"])
        XCTAssertEqual(all[0].date, "Dec 15, 2026")
        XCTAssertEqual(all[0].lines, ["Achievement popups. Every new badge slides in.", "Icons:", "  • for job types", "Faster searches:"])
        XCTAssertEqual(releasesSince("2.3.8", current: "2.3.10", in: all).map(\.version), ["2.3.10", "2.3.9"])
        XCTAssertEqual(releasesSince("2.3.8", current: "2.3.9", in: all).map(\.version), ["2.3.9"])
        XCTAssertTrue(versionIsNewer("2.3.10", than: "2.3.9")); XCTAssertFalse(versionIsNewer("2.3.9", than: "2.3.10"))
        XCTAssertFalse(bundledReleaseNotes().isEmpty, "the release notes ship with the app")
    }

    func testWhatsWorking() {
        let now = Date()
        func t(_ id: String, _ cat: String, _ status: String, mins: Int = 0, daysAfterPost: Double = 0.5) -> Tracked {
            var j = Job(id: id, title: "Agent", company: "C\(id)"); j.category = cat; j.applyMins = mins
            j.posted = now.addingTimeInterval(-(daysAfterPost + 1) * 86400)
            return Tracked(job: j, status: status, applied: now.addingTimeInterval(-86400))
        }
        let list = [t("1", Cat.chat, "Interview", mins: 5), t("2", Cat.chat, "Rejected", mins: 5), t("3", Cat.chat, "Applied", mins: 5),
                    t("4", Cat.data, "Applied", mins: 30, daysAfterPost: 6), t("5", Cat.data, "No response", mins: 30, daysAfterPost: 6), t("6", Cat.data, "Withdrew")]
        let w = whatsWorking(list)
        XCTAssertEqual(w.total, 5); XCTAssertEqual(w.interviews, 1); XCTAssertEqual(w.responses, 2); XCTAssertEqual(w.noResponse, 1)
        XCTAssertTrue(w.enough)
        let types = w.sections.first { $0.title == "Job type" }!
        XCTAssertEqual(types.groups.first { $0.name == Cat.chat }?.interviewRate, 33)
        XCTAssertEqual(types.best?.name, Cat.chat)
        XCTAssertEqual(w.sections.first { $0.title == "Effort" }?.groups.map(\.name), ["Quick apply", "Medium effort"])
        XCTAssertNotNil(w.sections.first { $0.title == "How soon you applied" })
        var old = Tracked(job: Job(id: "o", title: "A", company: "B"), applied: now.addingTimeInterval(-40 * 86400)); old.updated = old.applied
        XCTAssertEqual(silentApplications([old, t("x", Cat.chat, "Applied")], now: now).count, 1)
    }

    func testAppliedBefore() {
        let now = Date()
        let a = Job(id: "a", title: "Chat Support Agent (Remote)", company: "Acme"), b = Job(id: "b", title: "Chat Support Agent", company: "acme ")
        let c = Job(id: "c", title: "Data Entry Clerk", company: "Acme")
        let t = Tracked(job: a, applied: now.addingTimeInterval(-5 * 86400))
        XCTAssertEqual(sameJobApplied(b, in: [t], now: now)?.job.id, "a", "same title at the same company, remote or not")
        XCTAssertNil(sameJobApplied(c, in: [t], now: now))
        XCTAssertEqual(lastApplicationAt(company: "ACME", in: [t])?.job.id, "a")
        XCTAssertNil(sameJobApplied(b, in: [Tracked(job: a, applied: now.addingTimeInterval(-40 * 86400))], now: now), "only the last 30 days")
    }

    func testEffort() {
        var quick = Job(id: "q", title: "Chat Agent", company: "A"); quick.applyMins = 6; quick.applyVia = "Lever"
        XCTAssertEqual(effortOf(quick).level, 1)
        XCTAssertEqual(effortOf(quick).label, "Quick apply")
        var hard = Job(id: "h", title: "Claims Processor", company: "B"); hard.applyMins = 25; hard.applyVia = "Workday"
        hard.reqs = jobRequirements("Please attach a cover letter. Candidates complete a HireVue video interview and must pass a typing test.")
        XCTAssertTrue(hard.reqs.other.contains("Cover letter"))
        XCTAssertTrue(hard.reqs.other.contains("Recorded video interview"))
        XCTAssertEqual(effortOf(hard).level, 3)
        XCTAssertGreaterThan(effortOf(hard).minutes, 60)
        var mid = Job(id: "m", title: "Data Entry", company: "C"); mid.applyMins = 20
        XCTAssertEqual(effortOf(mid).level, 1)
        mid.reqs.other = ["Skills test"]
        XCTAssertEqual(effortOf(mid).level, 2)
        XCTAssertEqual(durationText(200), "3 h 20 min"); XCTAssertEqual(durationText(45), "45 min"); XCTAssertEqual(durationText(120), "2 h")
    }

    func testAlerts() {
        var j = Job(id: "a1", title: "Live Chat Support Agent", company: "Acme"); j.category = Cat.chat; j.stars = 4.5; j.payHourly = 19
        XCTAssertTrue(JobAlert(name: "Chat", words: ["chat"], minStars: 4).matches(j))
        XCTAssertFalse(JobAlert(name: "Pay", minPayHourly: 20).matches(j))
        XCTAssertFalse(JobAlert(name: "Data", categories: [Cat.data]).matches(j))
        XCTAssertTrue(JobAlert(name: "Any").matches(j))
        XCTAssertEqual(JobAlert(name: "x", words: ["chat"], minStars: 4, minPayHourly: 18).summary, "“chat” · 4+ stars · $18+/hr")
        let st = try! JSONDecoder().decode(Settings.self, from: Data("{}".utf8))
        XCTAssertEqual(st.alerts.count, 3)
    }

    func testFollowUps() {
        let j = Job(id: "f1", title: "Agent", company: "A")
        var t = Tracked(job: j, applied: Date().addingTimeInterval(-8 * 86400))
        XCTAssertTrue(t.needsFollowUp())
        t.followedUp = true
        XCTAssertFalse(t.needsFollowUp())
        var u = Tracked(job: j, applied: Date().addingTimeInterval(-8 * 86400)); u.status = "Interview"
        XCTAssertFalse(u.needsFollowUp())
        let fresh = Tracked(job: j, applied: Date())
        XCTAssertFalse(fresh.needsFollowUp())
        let back = try! JSONDecoder().decode(Tracked.self, from: JSONEncoder().encode(t))
        XCTAssertTrue(back.followedUp)
    }

    func testBackupRestore() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wfh-backup-\(UUID().uuidString)")
        let store = Store(dir: dir)
        store.write { _, s, _ in s.settings.dailyGoal = 9; s.settings.viewQuery = "chat" }
        store.persist()
        let data = try XCTUnwrap(store.backup())
        store.write { _, s, _ in s.settings.dailyGoal = 1 }
        store.persist()
        try store.restore(data)
        XCTAssertEqual(store.state.settings.dailyGoal, 9)
        XCTAssertEqual(store.state.settings.viewQuery, "chat")
        XCTAssertThrowsError(try store.restore(Data("{}".utf8)))
        XCTAssertNotNil(store.autoBackup("Test"))
    }
}
