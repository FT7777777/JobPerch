import XCTest
@testable import ScoutCore

final class FilterTests: XCTestCase {
    override func setUp() { Home.set("GA") }

    func testFocusedSecondarySourceQueriesVaryAcrossBoards() {
        var settings = Settings()
        settings.categories = [Cat.callCenter]
        settings.workModes = [.remote]
        let scan = ScanContext(settings: settings)
        let lists = (0..<30).map { scan.boardTerms(6, source: "Board \($0)", local: false) }
        XCTAssertTrue(lists.allSatisfy { Array($0.prefix(2)) == ["call center", "contact center"] })
        XCTAssertGreaterThan(Set(lists.map { $0.joined(separator: "|") }).count, 1)
    }

    func testFocusedSourceQueriesAndContactCenterPrecision() {
        var settings = Settings()
        settings.categories = [Cat.callCenter]
        settings.workModes = [.remote, .hybrid, .office]
        let scan = ScanContext(settings: settings)
        XCTAssertEqual(scan.boardTerms(2, source: "Example", local: false), ["call center", "contact center"])
        XCTAssertEqual(scan.employerTerms(2), ["call center", "contact center"])
        XCTAssertEqual(scan.category("Inbound Call Representative"), Cat.callCenter)
        XCTAssertNil(scan.category("Inbound Warehouse Associate"))
        XCTAssertNil(scan.category("Outbound Logistics Coordinator"))
    }

    func testGroupedPresetsPreserveUnrelatedSettings() {
        XCTAssertEqual(JobSearchPreset.allCases.count, 50)
        XCTAssertEqual(Set(JobSearchPreset.allCases.map(\.group)), Set(JobSearchPreset.groups))
        var settings = Settings()
        settings.setSearchStates(["GA", "TX"])
        settings.extraKeywords = ["custom role"]
        settings.onlyUSWide = true
        JobSearchPreset.hybrid.apply(to: &settings)
        XCTAssertEqual(settings.workModes, [.hybrid])
        XCTAssertFalse(settings.onlyUSWide)
        JobSearchPreset.chatEmail.apply(to: &settings)
        XCTAssertEqual(settings.categories, [Cat.chat])
        JobSearchPreset.partTime.apply(to: &settings)
        JobSearchPreset.paidTraining.apply(to: &settings)
        JobSearchPreset.weekday.apply(to: &settings)
        JobSearchPreset.ninetyDays.apply(to: &settings)
        XCTAssertEqual(settings.searchEmploymentTypes, ["Part-time"])
        XCTAssertEqual(settings.searchRequiredBenefits, ["Paid training"])
        XCTAssertEqual(settings.searchSchedules, ["Monday–Friday"])
        XCTAssertEqual(settings.days, 90)
        XCTAssertEqual(settings.searchStates, ["GA", "TX"])
        XCTAssertEqual(settings.extraKeywords, ["custom role"])
    }

    func testLogoActiveTimeContinuesAcrossSearchesWithoutIdleTime() {
        let schedule = SearchLogoBounce.CornerSchedule(seed: 1920)
        let target = schedule.durations[0]
        let first = SearchLogoBounce.activeElapsed(saved: 0, startedAt: 100, now: 100 + target - 10)
        XCTAssertEqual(first, target - 10)
        XCTAssertEqual(SearchLogoBounce.activeElapsed(saved: first, startedAt: nil, now: 500), first)
        let next = SearchLogoBounce.activeElapsed(saved: first, startedAt: 500, now: 510)
        XCTAssertEqual(next, target)
        XCTAssertTrue(schedule.frame(at: next).hasHit)
        XCTAssertEqual(schedule.frame(at: next).sinceCorner, 0)
        XCTAssertEqual(SearchLogoBounce.activeElapsed(saved: target, startedAt: 600, now: 599), target)
    }

    func testLogoCornerIntervalsAreRandomAndBounded() {
        let schedule = SearchLogoBounce.CornerSchedule(seed: 12345)
        XCTAssertEqual(schedule.durations, SearchLogoBounce.CornerSchedule(seed: 12345).durations)
        XCTAssertNotEqual(schedule.durations, SearchLogoBounce.CornerSchedule(seed: 12346).durations)
        XCTAssertTrue(schedule.durations.allSatisfy { (60...300).contains($0) })
        XCTAssertGreaterThan(Set(schedule.durations).count, 40)
        XCTAssertFalse(schedule.frame(at: 59).hasHit)
        for time in schedule.ends {
            XCTAssertTrue(schedule.frame(at: time).hasHit)
            XCTAssertEqual(schedule.frame(at: time).sinceCorner, 0)
            XCTAssertGreaterThanOrEqual(schedule.frame(at: time + 2.5).sinceCorner, 2)
        }
    }

    func testLogoScheduledCornersAcrossScreenSizes() {
        let schedule = SearchLogoBounce.CornerSchedule(seed: 99)
        for (width, height) in [(45.0, 220.0), (310.0, 170.0), (900.0, 650.0)] {
            let xPlan = SearchLogoBounce.CornerAxisPlan(schedule: schedule, span: width,
                phase: 0.23, preferredSpeed: 120, wobble: 0.08, oddWallCount: true)
            let yPlan = SearchLogoBounce.CornerAxisPlan(schedule: schedule, span: height,
                phase: 0.76, preferredSpeed: 90, wobble: -0.08)
            for time in schedule.ends + schedule.ends.map({ $0 + schedule.total }) {
                let frame = schedule.frame(at: time)
                let x = xPlan.position(at: frame)
                let y = yPlan.position(at: frame)
                XCTAssertTrue(SearchLogoBounce.isCorner(x: x.position, y: y.position, spanX: width, spanY: height))
                let prior = xPlan.position(at: schedule.frame(at: time - 0.001))
                XCTAssertEqual(prior.position, x.position, accuracy: 1)
            }
            for step in 0...600 {
                let x = xPlan.position(at: schedule.frame(at: Double(step) / 30))
                XCTAssertTrue(x.position >= 0 && x.position <= width)
            }
        }
    }

    func testLogoCornerDetection() {
        XCTAssertTrue(SearchLogoBounce.isCorner(x: 2, y: 199, spanX: 300, spanY: 200))
        XCTAssertTrue(SearchLogoBounce.isCorner(x: 298, y: 3, spanX: 300, spanY: 200))
        XCTAssertFalse(SearchLogoBounce.isCorner(x: 2, y: 100, spanX: 300, spanY: 200))
        XCTAssertFalse(SearchLogoBounce.isCorner(x: 0, y: 0, spanX: 0, spanY: 200))
    }

    func testPreparedSearchTermsAndTrustNames() {
        var settings = Settings()
        settings.extraKeywords = ["Remote", "customer service", "REMOTE", "work from home"]
        settings.workModes = [.remote, .hybrid]
        settings.trustCompanies = ["  Example Employer  ", "EXAMPLE EMPLOYER"]
        let context = ScanContext(settings: settings)
        var seen = Set<String>()
        let expected = (["remote", "hybrid"] + context.words + ["work from home"])
            .filter { seen.insert($0.lowercased()).inserted }
        let excluded = Set(["remote", "hybrid", "on-site", "onsite", "work from home"])
        for limit in [0, 1, 4, 16, 1000] {
            XCTAssertEqual(context.terms(limit), Array(expected.prefix(limit)))
            XCTAssertEqual(context.localBoardTerms(limit), Array(context.words.filter { !excluded.contains($0.lowercased()) }.prefix(limit)))
            XCTAssertLessThanOrEqual(context.employerTerms(limit).count, limit)
        }
        XCTAssertEqual(context.trustedEmployerNames, Set(["example employer"]))
    }

    func testLiteralKeywordPunctuationAndFlexibleSeparators() {
        let skills = wordsRegex(["C++", "C#", ".NET", "customer service", "claims-processing"])
        XCTAssertTrue(skills?.matches("C++ Developer") == true)
        XCTAssertTrue(skills?.matches("C# Developer") == true)
        XCTAssertTrue(skills?.matches(".NET Engineer") == true)
        XCTAssertTrue(skills?.matches("Customer-Service Representative") == true)
        XCTAssertTrue(skills?.matches("Claims Processing Specialist") == true)
        XCTAssertFalse(skills?.matches("Customer Services Manager") == true)
        XCTAssertFalse(skills?.matches("C Developer") == true)
        XCTAssertFalse(skills?.matches("ASPNET Engineer") == true)
        XCTAssertFalse(wordsRegex(["claims"])?.matches("reclaims") == true)
        XCTAssertNil(wordsRegex(["", " "]))
    }

    func testLocalResultFiltersAreIndependentAndPersistent() throws {
        var settings = Settings()
        let original = searchKey(settings)
        let now = Date(timeIntervalSince1970: 1000000)
        var job = Job(id: "result", title: "Contact Center Agent", company: "Acme")
        job.jobType = "Full-time"
        job.payHourly = 25
        job.posted = now.addingTimeInterval(-86400)
        job.closes = now.addingTimeInterval(86400)
        job.source = "Test Board"
        job.reqs.benefits = ["Paid training", "Health insurance"]
        job.reqs.schedule = ["Day shift"]
        job.followUrl = "https://example.com/jobs/123"
        settings.resultFilters.employmentTypes = ["Full-time", "Part-time"]
        settings.resultFilters.benefits = ["Paid training", "Health insurance"]
        settings.resultFilters.schedules = ["Day shift"]
        settings.resultFilters.sources = ["Test Board"]
        settings.resultFilters.minHourlyPay = 20
        settings.resultFilters.maxHourlyPay = 30
        settings.resultFilters.postedWithinDays = 3
        settings.resultFilters.closingWithinDays = 3
        settings.resultFilters.directLinkOnly = true
        XCTAssertTrue(settings.resultFilters.matches(job, isSaved: false, now: now))
        XCTAssertEqual(searchKey(settings), original)
        settings.resultFilters.savedOnly = true
        XCTAssertFalse(settings.resultFilters.matches(job, isSaved: false, now: now))
        XCTAssertTrue(settings.resultFilters.matches(job, isSaved: true, now: now))
        job.payHourly = 0
        XCTAssertFalse(settings.resultFilters.matches(job, isSaved: true, now: now))
        job.payHourly = 25
        job.posted = nil
        XCTAssertFalse(settings.resultFilters.matches(job, isSaved: true, now: now))
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded.resultFilters, settings.resultFilters)
        let legacy = try JSONDecoder().decode(Settings.self, from: Data("{}".utf8))
        XCTAssertEqual(legacy.resultFilters, ResultFilters())
        settings.searchEmploymentTypes = ["Full-time"]
        settings.resetView()
        XCTAssertEqual(settings.resultFilters, ResultFilters())
        XCTAssertEqual(settings.searchEmploymentTypes, ["Full-time"])
    }

    func testAdditionalResultRefinementsAndLegacyDecoding() throws {
        let now = Date(timeIntervalSince1970: 1000000)
        var job = Job(id: "a", title: "Support", company: "Acme Services")
        job.workMode = .hybrid
        job.degree = "Degree required"
        job.skills = ["Zendesk"]
        job.reqs.experience = ["Entry level"]
        job.reqs.setup = ["Equipment provided"]
        job.applyMins = 10
        job.stars = 4
        job.posted = now
        job.lastRetrieved = now.addingTimeInterval(-3600)
        var s = Settings()
        let original = searchKey(s)
        let old = try JSONEncoder().encode(s.resultFilters)
        s.resultFilters.detail.company = "acme"
        s.resultFilters.detail.skill = "zendesk"
        s.resultFilters.detail.workModes = ["Hybrid"]
        s.resultFilters.detail.degrees = ["Degree required"]
        s.resultFilters.detail.experience = ["Entry level"]
        s.resultFilters.detail.setup = ["Equipment provided"]
        s.resultFilters.detail.minRating = 4
        s.resultFilters.detail.maxApplyMinutes = 10
        s.resultFilters.detail.retrievedWithinDays = 1
        s.resultFilters.detail.knownPostedOnly = true
        XCTAssertTrue(s.resultFilters.matches(job, isSaved: false, now: now))
        for key in [false, true] {
            var other = job
            if key { other.lastRetrieved = nil } else { other.applyMins = 0 }
            XCTAssertFalse(s.resultFilters.matches(other, isSaved: false, now: now))
        }
        var other = job
        other.workMode = .remote
        XCTAssertFalse(s.resultFilters.matches(other, isSaved: false, now: now))
        other = job; other.skills = []
        XCTAssertFalse(s.resultFilters.matches(other, isSaved: false, now: now))
        XCTAssertEqual(searchKey(s), original)
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(restored.resultFilters, s.resultFilters)
        XCTAssertEqual(try JSONDecoder().decode(ResultFilters.self, from: old), ResultFilters())
        s.resetView()
        XCTAssertEqual(s.resultFilters, ResultFilters())
    }

    func testSearchableJobTypePicker() {
        let grouped = Categories.searchGroups.flatMap { $0.categories }
        XCTAssertEqual(grouped.count, Categories.all.count)
        XCTAssertEqual(Set(grouped), Set(Categories.all))
        XCTAssertEqual(Categories.matchingSearchCategories(""), Categories.all)
        XCTAssertTrue(Categories.matchingSearchCategories("call center").contains(Cat.callCenter))
        XCTAssertTrue(Categories.matchingSearchCategories("payroll").contains(Cat.accounting))
        XCTAssertTrue(Categories.matchingSearchCategories("forklift").contains(Cat.warehouse))
        XCTAssertTrue(Categories.matchingSearchCategories("impossible-unmatched-type").isEmpty)
        let initial = [Cat.callCenter, Cat.data]
        let expanded = Categories.updatingSelection(initial, categories: [Cat.callCenter, Cat.chat], enabled: true)
        XCTAssertEqual(Set(expanded), Set([Cat.callCenter, Cat.chat, Cat.data]))
        XCTAssertEqual(expanded.count, 3)
        XCTAssertEqual(Set(Categories.updatingSelection(expanded, categories: [Cat.callCenter, Cat.chat], enabled: false)), Set([Cat.data]))
        XCTAssertTrue(Categories.updatingSelection(expanded, categories: Categories.all, enabled: false).isEmpty)
        var settings = Settings()
        settings.categories = Categories.updatingSelection([], categories: [Cat.callCenter], enabled: true)
        XCTAssertEqual(ScanContext(settings: settings).category("Contact Center Agent"), Cat.callCenter)
        XCTAssertNil(ScanContext(settings: settings).category("Warehouse Associate"))
    }

    func testPreparedAdvancedFiltersPreserveReasonOrder() {
        var settings = Settings()
        settings.searchEmploymentTypes = ["Full-time"]
        settings.searchRequiredBenefits = ["Health insurance", "Paid training"]
        settings.searchSchedules = ["Day shift"]
        let filters = AdvancedSearchFilters(settings)
        var job = Job(id: "prepared", title: "Support", company: "Acme")
        XCTAssertEqual(filters.reason(job), "advanced filter: employment type")
        job.jobType = "Full-time"
        XCTAssertEqual(filters.reason(job), "advanced filter: required benefits not stated")
        job.reqs.benefits = ["Paid training", "Health insurance"]
        XCTAssertEqual(filters.reason(job), "advanced filter: selected schedule not stated")
        job.reqs.schedule = ["Day shift"]
        XCTAssertNil(filters.reason(job))
        XCTAssertNil(AdvancedSearchFilters(Settings()).reason(Job(id: "empty", title: "Support", company: "Acme")))
    }

    func testStructuredAdvancedSearchFilters() throws {
        var settings = Settings()
        let original = searchKey(settings)
        var job = Job(id: "a", title: "Contact Center Agent", company: "Acme")
        job.workMode = .remote
        job.jobType = "Full-time"
        job.reqs.benefits = ["Health insurance", "Paid training"]
        job.reqs.schedule = ["Day shift", "Monday–Friday"]
        job.reqs.experience = ["No experience needed"]
        job.reqs.setup = ["Equipment provided"]
        XCTAssertNil(additionalSearchFilterReason(job, settings: settings))
        settings.searchEmploymentTypes = ["Full-time", "Part-time"]
        settings.searchRequiredBenefits = ["Health insurance", "Paid training"]
        settings.searchSchedules = ["Day shift", "Evening shift"]
        settings.searchEntryLevelOnly = true
        settings.searchEquipmentProvided = true
        settings.searchNoInPerson = true
        XCTAssertNil(additionalSearchFilterReason(job, settings: settings))
        XCTAssertNotEqual(searchKey(settings), original)
        job.reqs.benefits = ["Health insurance"]
        XCTAssertNotNil(additionalSearchFilterReason(job, settings: settings))
        job.reqs.benefits.append("Paid training")
        job.reqs.schedule = ["Night shift"]
        XCTAssertNotNil(additionalSearchFilterReason(job, settings: settings))
        job.reqs.schedule = ["Day shift"]
        job.note = "Some in-person time (training or office visits): check the location before applying"
        XCTAssertNotNil(additionalSearchFilterReason(job, settings: settings))
        job.note = ""
        job.jobType = ""
        XCTAssertNotNil(additionalSearchFilterReason(job, settings: settings))
        settings.searchEmploymentTypes.append("Not stated")
        XCTAssertNil(additionalSearchFilterReason(job, settings: settings))
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded.searchEmploymentTypes, settings.searchEmploymentTypes)
        XCTAssertEqual(decoded.searchRequiredBenefits, settings.searchRequiredBenefits)
        XCTAssertEqual(decoded.searchSchedules, settings.searchSchedules)
        XCTAssertTrue(decoded.searchEntryLevelOnly && decoded.searchEquipmentProvided && decoded.searchNoInPerson)
        let legacy = try JSONDecoder().decode(Settings.self, from: Data("{}".utf8))
        XCTAssertTrue(legacy.searchEmploymentTypes.isEmpty && legacy.searchRequiredBenefits.isEmpty && legacy.searchSchedules.isEmpty)
        XCTAssertFalse(legacy.searchEntryLevelOnly || legacy.searchEquipmentProvided || legacy.searchNoInPerson)
    }

    func testAdvancedPostingSearchParameters() throws {
        var settings = Settings()
        let original = searchKey(settings)
        settings.requiredPostingPhrases = "paid training; health insurance"
        settings.excludedPostingPhrases = "commission only"
        settings.requirePostingDate = true
        let now = Date()
        let scan = ScanContext(settings: settings, now: now)
        XCTAssertNil(scan.postingFilterReason(title: "Support", description: "Paid training and health insurance", posted: now))
        XCTAssertNotNil(scan.postingFilterReason(title: "Support", description: "Paid training", posted: now))
        XCTAssertNotNil(scan.postingFilterReason(title: "Support", description: "Paid training and health insurance; commission-only", posted: now))
        XCTAssertNotNil(scan.postingFilterReason(title: "Support", description: "Paid training and health insurance", posted: nil))
        settings.matchAllPostingPhrases = false
        XCTAssertNil(ScanContext(settings: settings).postingFilterReason(title: "Support", description: "Paid training", posted: now))
        XCTAssertNotEqual(searchKey(settings), original)
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded.requiredPostingPhrases, settings.requiredPostingPhrases)
        XCTAssertEqual(decoded.excludedPostingPhrases, settings.excludedPostingPhrases)
        XCTAssertTrue(decoded.requirePostingDate)
        XCTAssertFalse(decoded.matchAllPostingPhrases)
        let legacy = try JSONDecoder().decode(Settings.self, from: Data("{}".utf8))
        XCTAssertFalse(legacy.requirePostingDate)
        XCTAssertTrue(legacy.requiredPostingPhrases.isEmpty)
    }

    func testBroadCategorySearchRotation() {
        let all = Set(Categories.all)
        let first = prioritizedCategoryNames(all, now: Date(timeIntervalSince1970: 0))
        let next = prioritizedCategoryNames(all, now: Date(timeIntervalSince1970: 86400))
        XCTAssertEqual(Set(first), all)
        XCTAssertEqual(Set(next), all)
        XCTAssertEqual(Array(first.prefix(4)), Array(next.prefix(4)))
        XCTAssertNotEqual(Array(first.dropFirst(4)), Array(next.dropFirst(4)))
        let small = Set([Cat.data, Cat.service])
        XCTAssertEqual(prioritizedCategoryNames(small, now: Date(timeIntervalSince1970: 86400)), [Cat.data, Cat.service])
        var covered = Set<String>()
        for day in 0..<Categories.all.count {
            covered.formUnion(prioritizedCategoryNames(all, now: Date(timeIntervalSince1970: Double(day) * 86400)).prefix(8))
        }
        XCTAssertEqual(covered, all)
        // Four secondary slots should explore the entire selection in roughly
        // one pass, rather than advancing a single category each day.
        var fastCoverage = Set<String>()
        for day in 0..<((Categories.all.count - 4 + 3) / 4) {
            fastCoverage.formUnion(prioritizedCategoryNames(all, now: Date(timeIntervalSince1970: Double(day) * 86400)).prefix(8))
        }
        XCTAssertEqual(fastCoverage, all)
        var settings = Settings()
        settings.categories = Categories.all
        settings.extraKeywords = ["custom role"]
        XCTAssertEqual(ScanContext(settings: settings, now: Date(timeIntervalSince1970: 86400)).localBoardTerms(1), ["custom role"])
    }

    func testBroadBoardCoverageVariesBySourceAndKeepsCustomTerms() {
        var settings = Settings()
        settings.categories = Categories.all
        settings.extraKeywords = ["my custom role"]
        let sc = ScanContext(settings: settings, now: Date(timeIntervalSince1970: 0))
        let lists = (0..<24).map { sc.boardTerms(8, source: "Board \($0)", local: true) }
        for list in lists {
            XCTAssertEqual(list.count, 8)
            XCTAssertEqual(Array(list.prefix(3)), Array(sc.localBoardTerms(3)))
            XCTAssertEqual(Set(list.map { $0.lowercased() }).count, list.count)
        }
        XCTAssertGreaterThan(Set(lists.flatMap { $0 }).count, 8)
        XCTAssertEqual(lists[0], sc.boardTerms(8, source: "Board 0", local: true))
        XCTAssertTrue(sc.boardTerms(0, source: "Board", local: true).isEmpty)
        settings.categories = [Cat.data, Cat.service]
        let narrow = ScanContext(settings: settings)
        XCTAssertEqual(narrow.boardTerms(6, source: "Board", local: true), narrow.localBoardTerms(6))
    }

    func testPrimaryStatePriorityInvalidatesSearchCache() {
        var settings = Settings()
        settings.selectedStates = ["GA", "TX"]
        settings.homeState = "GA"
        let key = searchKey(settings)
        settings.homeState = "TX"
        XCTAssertNotEqual(searchKey(settings), key)
    }

    func testBroadSearchRotatesAliasesAndCacheKeysAreUnambiguous() {
        var settings = Settings()
        settings.categories = Categories.all
        let first = ScanContext(settings: settings, now: Date(timeIntervalSince1970: 0)).localBoardTerms(12)
        let second = ScanContext(settings: settings, now: Date(timeIntervalSince1970: 86400)).localBoardTerms(12)
        XCTAssertEqual(Array(first.prefix(4)), Array(second.prefix(4)))
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(Set(second.map { $0.lowercased() }).count, second.count)
        settings.extraKeywords = ["claims,payroll"]
        let original = searchKey(settings)
        settings.extraKeywords = ["claims", "payroll"]
        XCTAssertNotEqual(searchKey(settings), original)
        settings.excludeWords = ["support|admin"]
        let exclusion = searchKey(settings)
        settings.excludeWords = ["support", "admin"]
        XCTAssertNotEqual(searchKey(settings), exclusion)
    }

    func testCustomSearchTermsAndCategoryCoverage() {
        var settings = Settings()
        settings.workModes = [.remote, .hybrid, .office]
        settings.categories = [Cat.service, Cat.data, Cat.health]
        settings.extraKeywords = ["  payroll  ", "PAYROLL", "", "claims"]
        let scan = ScanContext(settings: settings)
        XCTAssertEqual(scan.terms(5), ["remote", "hybrid", "on-site", "payroll", "claims"])
        XCTAssertTrue(scan.terms(8).contains("data entry"))
        XCTAssertTrue(scan.terms(8).contains("customer service"))
        XCTAssertTrue(scan.terms(8).contains("billing"))
        XCTAssertEqual(scan.category("Payroll Specialist"), Cat.extra)
        XCTAssertEqual(scan.category("Customer Service Representative"), Cat.service)
        XCTAssertNil(scan.category("Payroll Director"))
        XCTAssertNil(scan.category("Payroll Intern"))
        XCTAssertTrue(scan.terms(0).isEmpty)
        XCTAssertTrue(scan.terms(-1).isEmpty)
        settings.includeSenior = true
        XCTAssertEqual(ScanContext(settings: settings).category("Payroll Director"), Cat.extra)
        settings.excludeWords = ["payroll"]
        XCTAssertNil(ScanContext(settings: settings).category("Payroll Specialist"))
    }

    func testNormalizedTitlesAndExpandedRoleAliases() {
        XCTAssertEqual(categorize("Call‑Center Agent"), Cat.callCenter)
        XCTAssertEqual(categorize("Data–Entry Specialist"), Cat.data)
        XCTAssertEqual(categorize("Customer   Service Representative"), Cat.service)
        XCTAssertEqual(categorize("Customer Happiness Specialist"), Cat.service)
        XCTAssertEqual(categorize("Client Experience Associate"), Cat.service)
        XCTAssertEqual(categorize("Records Management Associate"), Cat.data)
        XCTAssertEqual(categorize("Account‑Manager"), Cat.sales)
        XCTAssertNil(categorize("Customer Service Co-op"))
        XCTAssertNil(categorize("Senior Customer-Service Representative"))
        var settings = Settings()
        settings.categories = [Cat.service, Cat.sales, Cat.data, Cat.callCenter]
        settings.extraKeywords = ["customer service"]
        let scan = ScanContext(settings: settings)
        XCTAssertEqual(scan.category("Customer‑Service Representative"), Cat.service)
        XCTAssertEqual(scan.category("Account‑Manager"), Cat.sales)
        XCTAssertNil(scan.category("Customer Service Co‑op"))
    }

    func testExplicitOverlappingRolesRespectSelectedCategories() {
        var settings = Settings()
        settings.categories = [Cat.service]
        XCTAssertEqual(ScanContext(settings: settings).category("Patient Access / Customer Service Representative"), Cat.service)
        XCTAssertNil(ScanContext(settings: settings).category("Registered Nurse / Customer Service Representative"))
        XCTAssertNil(ScanContext(settings: settings).category("Warehouse Associate"))
        settings.categories = [Cat.chat]
        XCTAssertEqual(ScanContext(settings: settings).category("Technical Support / Live Chat Agent"), Cat.chat)
        settings.categories = [Cat.data]
        XCTAssertEqual(ScanContext(settings: settings).category("Claims Processor"), Cat.data)
        XCTAssertNil(ScanContext(settings: settings).category("Legal Assistant"))
        settings.categories = [Cat.insClaim, Cat.data]
        XCTAssertEqual(ScanContext(settings: settings).category("Claims Processor"), Cat.insClaim)
        settings.categories = [Cat.service]
        XCTAssertNil(ScanContext(settings: settings).category("Senior Patient Access / Customer Service Representative"))
        settings.excludeWords = ["customer service"]
        XCTAssertNil(ScanContext(settings: settings).category("Patient Access / Customer‑Service Representative"))
    }

    func testTitleCategoryMemoCachesMatchesAndRejections() {
        let memo = TitleCategoryMemo(capacity: 2)
        var calls = 0
        for _ in 0..<10 {
            XCTAssertEqual(memo.value(for: "Support Agent") { calls += 1; return Cat.service }, Cat.service)
            XCTAssertNil(memo.value(for: "Unmatched Role") { calls += 1; return nil })
        }
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(memo.value(for: "Another Role") { calls += 1; return Cat.data }, Cat.data)
        XCTAssertEqual(memo.value(for: "Another Role") { calls += 1; return Cat.data }, Cat.data)
        XCTAssertEqual(calls, 4)
    }

    func testTitleCacheRemainsSpecificToSearchSettings() {
        var settings = Settings()
        settings.categories = [Cat.service]
        let first = ScanContext(settings: settings)
        XCTAssertEqual(first.category("Customer Service Representative"), Cat.service)
        settings.excludeWords = ["customer service"]
        let second = ScanContext(settings: settings)
        XCTAssertNil(second.category("Customer Service Representative"))
        XCTAssertEqual(first.category("Customer Service Representative"), Cat.service)
    }

    func testAdditionalCommonTitleAliases() {
        XCTAssertEqual(categorize("Switchboard Operator"), Cat.callCenter)
        XCTAssertEqual(categorize("Customer Resolutions Specialist"), Cat.service)
        XCTAssertEqual(categorize("Document Imaging Clerk"), Cat.data)
        XCTAssertEqual(categorize("Records Technician"), Cat.data)
    }

    func testExplicitCallAndContactCenterSearch() {
        var settings = Settings()
        settings.categories = [Cat.callCenter]
        let scan = ScanContext(settings: settings)
        for title in ["Call Center Agent", "Contact Centre Representative", "Callcenter Associate", "Customer Service Center Specialist", "Telephone Banking Representative", "Contact Center Sales Associate", "Call Taker"] {
            XCTAssertEqual(scan.category(title), Cat.callCenter, title)
        }
        XCTAssertNil(scan.category("Senior Call Center Manager"))
        XCTAssertNil(scan.category("Warehouse Associate"))
        XCTAssertTrue(scan.localBoardTerms(4).contains("contact center"))
        XCTAssertTrue(scan.localBoardTerms(4).contains("contact center representative"))
        XCTAssertTrue(Categories.defaults.contains(Cat.callCenter))
    }

    func testSpecializedOccupationalCategories() {
        let examples: [(String, String)] = [
            ("Cybersecurity Analyst", Cat.cybersecurity), ("Data Analyst", Cat.dataAnalytics),
            ("Software Tester", Cat.qualityTesting), ("UX Researcher", Cat.productUX),
            ("Marketplace Specialist", Cat.ecommerce), ("Customer Success Specialist", Cat.customerSuccess),
            ("Technical Writer", Cat.technicalWriting), ("Audio Engineer", Cat.mediaProduction),
            ("Game Tester", Cat.gaming), ("Fiber Technician", Cat.telecom),
            ("Solar Installer", Cat.energy), ("Environmental Technician", Cat.environment),
            ("CAD Drafter", Cat.architecture), ("Flight Attendant", Cat.aviation),
            ("Dental Assistant", Cat.dental), ("Veterinary Technician", Cat.veterinary),
            ("Pharmacy Technician", Cat.pharma), ("Market Research Analyst", Cat.researchMarket),
            ("Permit Technician", Cat.government), ("Recreation Specialist", Cat.sports)
        ]
        for (title, category) in examples {
            XCTAssertEqual(categorize(title), category, title)
            XCTAssertTrue(Categories.all.contains(category))
            XCTAssertFalse(Categories.defaults.contains(category))
            XCTAssertFalse(Categories.terms([category]).isEmpty)
        }
        var settings = Settings()
        settings.categories = [Cat.tech]
        XCTAssertEqual(ScanContext(settings: settings).category("Data Analyst"), Cat.tech)
        settings.categories = [Cat.dataAnalytics]
        XCTAssertEqual(ScanContext(settings: settings).category("Data Analyst"), Cat.dataAnalytics)
        XCTAssertNil(ScanContext(settings: settings).category("Senior Data Analyst"))
    }

    func testExpandedOccupationalCategories() {
        let examples: [(String, String)] = [
            ("Retail Sales Associate", Cat.retail), ("Barista", Cat.food),
            ("Warehouse Associate", Cat.warehouse), ("Machine Operator", Cat.manufacturing),
            ("HVAC Technician", Cat.trades), ("Maintenance Technician", Cat.facilities),
            ("Security Officer", Cat.security), ("Delivery Driver", Cat.driving),
            ("Hotel Front Desk Agent", Cat.hospitality), ("Massage Therapist", Cat.personalCare),
            ("Home Health Aide", Cat.caregiving), ("Laboratory Technician", Cat.labScience),
            ("Preschool Teacher", Cat.childcare), ("Automotive Technician", Cat.automotive),
            ("Paramedic", Cat.publicSafety), ("Farm Worker", Cat.agriculture),
            ("Library Assistant", Cat.library), ("Fundraising Coordinator", Cat.nonprofit)
        ]
        for (title, category) in examples {
            XCTAssertEqual(categorize(title), category, title)
            XCTAssertTrue(Categories.all.contains(category))
            XCTAssertFalse(Categories.defaults.contains(category))
            XCTAssertFalse(Categories.terms([category]).isEmpty)
        }
        var settings = Settings()
        settings.categories = [Cat.sales]
        XCTAssertEqual(ScanContext(settings: settings).category("Retail Sales Associate"), Cat.sales)
        settings.categories = [Cat.retail]
        XCTAssertEqual(ScanContext(settings: settings).category("Retail Sales Associate"), Cat.retail)
        XCTAssertNil(ScanContext(settings: settings).category("Senior Retail Sales Associate"))
    }

    func testCategories() {
        XCTAssertEqual(categorize("Call Center Agent (Work From Home)"), Cat.callCenter)
        XCTAssertEqual(categorize("Customer Service Representative"), Cat.service)
        XCTAssertEqual(categorize("Work From Home Agent"), Cat.callCenter)
        XCTAssertEqual(categorize("Reservations Agent - Remote"), Cat.callCenter)
        XCTAssertEqual(categorize("Chat Agent"), Cat.chat)
        XCTAssertEqual(categorize("Live Chat Support Specialist"), Cat.chat)
        XCTAssertEqual(categorize("Email Support Representative (Non-Phone)"), Cat.chat)
        XCTAssertEqual(categorize("Order Entry Specialist"), Cat.data)
        XCTAssertEqual(categorize("Claims Processor"), Cat.insClaim)
        XCTAssertEqual(categorize("Data Verification Specialist"), Cat.data)
        XCTAssertEqual(categorize("Virtual Advisor"), Cat.callCenter)
        XCTAssertEqual(categorize("Medical Billing Specialist"), Cat.health)
        XCTAssertEqual(categorize("Data Entry Clerk"), Cat.data)
        XCTAssertNil(categorize("Senior Customer Service Manager"))
        XCTAssertEqual(categorize("Account Manager"), Cat.sales)
        XCTAssertNil(categorize("Customer Service Intern"))
        XCTAssertEqual(Categories.all.count, 61)
        XCTAssertFalse(Categories.defaults.contains(Cat.clinical))
    }

    func testTaskScams() {
        XCTAssertFalse(scamCheck(title: "Remote Online Assistant", desc: "Complete 40 tasks a day rating apps to unlock your commission.", company: "Optimize Co", pay: "", category: Cat.data).isEmpty)
        XCTAssertFalse(scamCheck(title: "Data Specialist", desc: "Product optimization tasks. If your balance goes negative, a top-up deposit in USDT is required.", company: "X Co", pay: "", category: Cat.data).isEmpty)
        // Real crypto and sales jobs aren't scams.
        XCTAssertTrue(scamCheck(title: "Customer Support Associate", desc: "Help customers with their crypto wallets and USDT transfers. $20/hr.", company: "Coinbase", pay: "$20/hr", category: Cat.service).isEmpty)
        XCTAssertTrue(scamCheck(title: "Inside Sales Representative", desc: "Base pay plus commission. Complete onboarding training in your first week.", company: "Paychex", pay: "$45,000/yr", category: Cat.sales).isEmpty)
    }

    func testCheckJob() {
        XCTAssertEqual(checkJob(text: "").verdict, .empty)
        // A classic recruiter text.
        let text = checkJob(text: "Hi, I'm Jessica, a recruiter from Concentrix. Your resume was recommended to us. Part-time remote work, 1-2 hours a day, $300-$800 per day. Reply on WhatsApp +1 555 0100.")
        XCTAssertEqual(text.verdict, .danger)
        XCTAssertEqual(text.claimedEmployer, "Concentrix")
        XCTAssertGreaterThanOrEqual(text.redFlags.count, 3)
        // A lookalike website.
        let look = checkJob(text: "Apply now at https://concentrix-careers-hiring.com/apply", company: "Concentrix")
        XCTAssertEqual(look.verdict, .danger)
        XCTAssertTrue(look.redFlags.joined().contains("concentrix.com"))
        let look2 = checkJob(text: "Remote data entry. Apply at amazon-hiring-team.com/start")
        XCTAssertEqual(look2.verdict, .danger)
        // The real thing.
        let real = checkJob(text: "Customer Service Representative\nAnswer calls from home. $18-$21 per hour.", link: "https://jobs.concentrix.com/job/12345", company: "Concentrix")
        XCTAssertEqual(real.verdict, .clear)
        XCTAssertFalse(real.goodSigns.isEmpty)
        XCTAssertFalse(real.pay.isEmpty)
        XCTAssertEqual(checkJob(text: "Claims Processor. Full time, 8 hours per day. $19/hr.", link: "https://careers.acmehealth.com/j/2", company: "Acme Health").verdict, .clear)
        // Email from the wrong domain.
        XCTAssertEqual(checkJob(text: "Congrats from the TTEC hiring team! Email hr@ttec-onboarding.net to start.").verdict, .danger)
        // Product mentions aren't claims to be that employer.
        let office = checkJob(text: "Data Entry Clerk\nExperience with Microsoft Office required. $17/hr.", link: "https://careers.acmehealth.com/jobs/88", company: "Acme Health")
        XCTAssertNil(office.claimedEmployer)
        XCTAssertEqual(office.verdict, .clear)
        // Common words aren't lookalikes.
        XCTAssertEqual(checkJob(text: "Claims Processor at Delta Dental. $19/hr.", link: "https://careers.deltadental.com/job/1", company: "Delta Dental").verdict, .clear)
        XCTAssertNil(checkJob(text: "Help us target the right audience at the target price.").claimedEmployer)
    }

    func testDatedOccupationExperienceMergesOverlappingRoles() throws {
        let now = try XCTUnwrap(GoDate.parse("2026-12-16T12:00:00Z"))
        let resume = """
        WORK EXPERIENCE
        Customer Service Representative | Acme | 2020 - 2023
        Customer Service Representative | Example | 2022 - 2024
        Medical Billing Specialist | Clinic | 2024 - Present
        EDUCATION
        Bachelor of Arts | 2010 - 2014
        """
        let p = resumeProfile(resume, now: now)
        XCTAssertEqual(p.years, 6)
        XCTAssertEqual(p.datedRoleYears?[Cat.service], 4)
        XCTAssertEqual(p.datedRoleYears?[Cat.health], 2)
        var job = Job(id: "role", title: "Medical Billing Specialist", company: "Example")
        job.category = Cat.health
        job.reqs.experience = ["4+ years of experience"]
        let short = matchJob(job, p)
        XCTAssertTrue(short.gaps.contains { $0.contains("Dated roles in this occupation show less") })
        var more = p
        more.datedRoleYears?[Cat.health] = 4
        let strong = matchJob(job, more)
        XCTAssertGreaterThan(strong.percent, short.percent)
        XCTAssertTrue(strong.good.contains { $0.contains("Dated roles in this occupation cover") })
        let separate = resumeProfile("EXPERIENCE\nCustomer Service Representative\n2020 - 2023", now: now)
        XCTAssertEqual(separate.datedRoleYears?[Cat.service], 3)
        let old = try JSONDecoder().decode(ResumeProfile.self, from: Data(#"{"categories":[],"titleWords":[],"skills":[],"years":5,"education":""}"#.utf8))
        XCTAssertNil(old.datedRoleYears)
        XCTAssertEqual(try JSONDecoder().decode(ResumeProfile.self, from: JSONEncoder().encode(p)), p)
    }

    func testExplicitSkillRequirementsAffectMatchRanking() {
        var p = ResumeProfile()
        p.categories = [Cat.service]
        p.skills = ["Salesforce"]
        var job = Job(id: "fit", title: "Customer Service Representative", company: "Example")
        job.category = Cat.service
        job.skills = ["Salesforce", "Excel"]
        job.asks = ["Salesforce required", "Excel preferred"]
        let strong = matchJob(job, p)
        XCTAssertEqual(qualificationSkillWeights(job)["salesforce"], 2)
        XCTAssertEqual(qualificationSkillWeights(job)["excel"], 0.5)
        job.asks = ["Salesforce preferred", "Excel required"]
        let weak = matchJob(job, p)
        XCTAssertGreaterThan(strong.percent, weak.percent)
        XCTAssertTrue(weak.gaps.contains { $0.contains("required skills") && $0.contains("Excel") })
        job.asks = ["Salesforce or Excel required", "Excel preferred but Salesforce required"]
        XCTAssertTrue(qualificationSkillWeights(job).isEmpty)
        job.asks = ["Excel not required"]
        XCTAssertEqual(qualificationSkillWeights(job)["excel"], 0.5)
        job.skills = [" ", ""]
        XCTAssertTrue((0...100).contains(matchJob(job, p).percent))
    }

    func testResumeSectionsAndMeaningfulTitleOverlap() {
        let resume = """
        PROFESSIONAL SUMMARY
        Software Developer
        EXPERIENCE
        Customer Service Representative | Acme | 2021 - Present
        - Supported technical support and software teams
        KEY SKILLS
        Python
        Data Analyst
        EDUCATION
        Associate degree in business
        """
        let profile = resumeProfile(resume)
        XCTAssertEqual(profile.categories, [Cat.service])
        XCTAssertEqual(profile.education, "associate")
        XCTAssertTrue(profile.skills.contains("Python"))
        var job = Job(id: "a", title: "Customer Service Representative", company: "Acme")
        job.category = Cat.service
        job.degree = "No degree required"
        let good = matchJob(job, profile)
        job.title = "Warehouse Representative"
        let generic = matchJob(job, profile)
        XCTAssertGreaterThan(good.percent, generic.percent)
        XCTAssertFalse(generic.good.contains { $0.contains("Relevant past title") })
    }

    func testSpecificDegreeLevelsAndUnstatedEducation() {
        var p = ResumeProfile()
        p.education = "associate"
        var job = Job(id: "a", title: "Support Specialist", company: "Acme")
        job.degree = "Degree required"
        job.snippet = "Associate degree required."
        let associate = matchJob(job, p)
        XCTAssertFalse(associate.gaps.contains { $0.contains("degree level") })
        job.snippet = "Bachelor's degree required."
        let bachelor = matchJob(job, p)
        XCTAssertLessThan(bachelor.percent, associate.percent)
        XCTAssertTrue(bachelor.gaps.contains { $0.contains("degree level") })
        p.education = "master"
        XCTAssertGreaterThan(matchJob(job, p).percent, bachelor.percent)
        XCTAssertEqual(resumeProfile("EDUCATION\nMaster of Science").education, "master")
        XCTAssertEqual(resumeProfile("EDUCATION\nPh.D. in History").education, "doctorate")
        job.degree = "Degree not stated"
        XCTAssertTrue(matchJob(job, p).gaps.contains { $0.contains("Degree requirements not established") })
    }

    func testTransferableResumeMatchingAndDirectionalSkills() {
        var profile = ResumeProfile()
        profile.categories = [Cat.callCenter]
        profile.skills = [" Salesforce ", "Zendesk", "MS Office"]
        profile.years = 2
        var job = Job(id: "fit", title: "Customer Service Representative", company: "Example")
        job.category = Cat.service
        job.skills = ["CRM software", "Ticketing systems", "Microsoft Office", "Excel"]
        let related = matchJob(job, profile)
        XCTAssertTrue(related.good.contains { $0.contains("Transferable experience") })
        XCTAssertTrue(related.good.contains { $0.contains("Related tools") })
        XCTAssertTrue(related.gaps.contains { $0.contains("Excel") })
        var unrelated = job
        unrelated.category = Cat.clinical
        XCTAssertLessThan(matchJob(unrelated, profile).percent, related.percent)
        job.reqs.experience = ["5+ years of experience"]
        let short = matchJob(job, profile)
        XCTAssertLessThan(short.percent, related.percent)
        XCTAssertTrue(short.gaps.contains { $0.contains("estimated career span") })
        profile.years = 6
        XCTAssertGreaterThan(matchJob(job, profile).percent, short.percent)
        let skills = findSkills("Customer service, order processing, SQL, Power BI, Microsoft Teams")
        for name in ["Customer service", "Order processing", "SQL", "Power BI", "Microsoft Teams"] {
            XCTAssertTrue(skills.contains(name), name)
        }
    }

    func testResumeMatch() {
        let resume = """
        Jordan Smith
        Atlanta, GA · jordan@example.com

        EXPERIENCE
        Medical Billing Specialist | Peach Health | Jan 2021 – Present
        • Submitted insurance claims and posted payments in Epic system
        Customer Service Representative | Acme Bank | 2018 - 2020
        • Answered 60+ calls a day using Salesforce and Microsoft Office

        EDUCATION
        High School Diploma, 2017
        """
        let p = resumeProfile(resume, now: ISO8601DateFormatter().date(from: "2026-12-14T12:00:00Z")!)
        XCTAssertEqual(p.categories.first, Cat.health)
        XCTAssertTrue(p.categories.contains(Cat.service))
        XCTAssertTrue(p.titleWords.contains("billing"))
        XCTAssertEqual(p.years, 8)
        XCTAssertEqual(p.education, "high school")
        XCTAssertTrue(p.skills.contains("Salesforce"))

        var billing = Job(id: "1", title: "Medical Billing Specialist", company: "X"); billing.category = Cat.health; billing.skills = ["Epic", "Microsoft Office"]; billing.degree = "No degree required"
        var dev = Job(id: "2", title: "Senior Software Engineer", company: "Y"); dev.category = Cat.tech; dev.skills = ["Python", "SQL"]; dev.degree = "Degree required"
        let good = matchJob(billing, p), bad = matchJob(dev, p)
        XCTAssertGreaterThanOrEqual(good.percent, 80)
        XCTAssertLessThan(bad.percent, 40)
        XCTAssertFalse(good.good.isEmpty)
        XCTAssertTrue(bad.gaps.contains { $0.contains("degree") })
        // Alerts can ask for a minimum match, and ignore it without a resume.
        var alert = JobAlert(name: "Strong"); alert.minMatch = 80
        XCTAssertTrue(alert.matches(billing, profile: p))
        XCTAssertFalse(alert.matches(dev, profile: p))
        XCTAssertTrue(alert.matches(dev))
        XCTAssertTrue(alert.summary.contains("80%+ match"))
        // No resume dates or titles: still a sensible middle score.
        XCTAssertGreaterThan(matchJob(billing, ResumeProfile()).percent, 30)
    }

    func testRequirements() {
        let posting = """
        Customer Care Representative (Remote). Schedule: Monday through Friday, 10:00 AM - 6:30 PM Eastern, with some weekends required. \
        Requirements: 1 year of call center experience. Must type 35 WPM. Bilingual English/Spanish a plus. Must pass a background check. \
        You'll need a quiet, distraction-free workspace and a hard-wired internet connection of at least 25 Mbps. Company-provided laptop and headset. \
        Mac computers are not supported. Benefits: medical, dental and vision insurance, 401(k) with match, paid time off and paid training from day one.
        """
        let r = jobRequirements(posting)
        XCTAssertEqual(r.experience, ["1+ year of experience (call center)"])
        XCTAssertTrue(r.schedule.contains("Monday–Friday"))
        XCTAssertTrue(r.schedule.contains("10 AM–6:30 PM ET"))
        XCTAssertTrue(r.schedule.contains("Weekends"))
        XCTAssertTrue(r.setup.contains("Won't work on a Mac"))
        XCTAssertTrue(r.setup.contains("Equipment provided"))
        XCTAssertTrue(r.setup.contains("Wired internet"))
        XCTAssertTrue(r.setup.contains("25+ Mbps internet"))
        XCTAssertTrue(r.setup.contains("Quiet workspace"))
        XCTAssertTrue(r.other.contains("Typing 35+ WPM"))
        XCTAssertTrue(r.other.contains("Speaks Spanish"))
        XCTAssertTrue(r.other.contains("Background check"))
        for b in ["Health insurance", "Dental", "Vision", "401(k)", "Paid time off", "Paid training"] { XCTAssertTrue(r.benefits.contains(b), b) }
        XCTAssertEqual(r.highlights.first, "Won't work on a Mac")
        XCTAssertTrue(r.windowsOnly); XCTAssertTrue(r.weekends); XCTAssertTrue(r.healthInsurance)
        XCTAssertFalse(r.nights); XCTAssertFalse(r.contractor)
        XCTAssertTrue(jobRequirements("Overnight shifts available.").nights)
        XCTAssertTrue(jobRequirements("Requires a Windows 10 or higher computer.").windowsOnly)

        // A dental office job isn't dental insurance; "18 years of age" isn't experience.
        let dental = jobRequirements("Dental billing specialist for our dental office. Must be at least 18 years of age. No experience required. Independent contractor.")
        XCTAssertFalse(dental.benefits.contains("Dental"))
        XCTAssertEqual(dental.experience, ["No experience needed"])
        XCTAssertTrue(dental.other.contains("18 or older"))
        XCTAssertTrue(dental.other.contains("Independent contractor (1099)"))
        XCTAssertTrue(dental.contractor)
        XCTAssertTrue(jobRequirements("2 years experience in customer service required. Work 30-40 hours per week.").experience == ["2+ years of experience (customer service)"])
        XCTAssertTrue(jobRequirements("Work 30-40 hours per week.").schedule.contains("30–40 hrs/week"))
        XCTAssertTrue(jobRequirements("Hello").isEmpty)
        // Ghost jobs: up a long time (reposts included), or a talent pool.
        let now = Date()
        var j = Job(id: "g", title: "Data Entry Clerk", company: "Acme")
        j.listedSince = now.addingTimeInterval(-60 * 86400)
        XCTAssertEqual(daysListed(j, now: now), 60)
        XCTAssertNotNil(ghostHint(j, now: now))
        j.listedSince = now.addingTimeInterval(-10 * 86400)
        XCTAssertNil(ghostHint(j, now: now))
        j.reqs = jobRequirements("Join our talent community! This is an evergreen posting for future opportunities.")
        XCTAssertTrue(ghostHint(j, now: now)?.contains("talent pool") ?? false)
        XCTAssertFalse(jobRequirements("We are hiring 20 agents to start on January 5.").other.contains { $0.hasPrefix("Talent pool") })
    }

    func testAnswers() {
        var p = ResumeProfile(); p.years = 6; p.categories = [Cat.health, Cat.service]; p.skills = ["Epic", "Excel", "Salesforce"]
        var j = Job(id: "1", title: "Medical Billing Specialist", company: "Peach Health"); j.pay = "$18–$22/hr"; j.skills = ["Epic", "Excel"]
        j.reqs.schedule = ["Monday–Friday", "Day shift", "40 hrs/week"]
        let c = AnswerContext(job: j, profile: p, details: ["name": "Jordan Smith"])
        let q = { (k: String) in applicationQuestions.first { $0.key == k }! }
        let tell = fillAnswer(q("tell"), saved: nil, c)
        XCTAssertTrue(tell.contains("I'm Jordan Smith"))
        XCTAssertTrue(tell.contains("6 years of experience in healthcare admin & billing and customer service & support"))
        XCTAssertTrue(tell.contains("Medical Billing Specialist position at Peach Health"))
        XCTAssertFalse(tell.contains("{"))
        XCTAssertTrue(fillAnswer(q("experience"), saved: nil, c).contains("Epic and Excel"))
        XCTAssertTrue(fillAnswer(q("availability"), saved: nil, c).contains("Monday through Friday and Day shift"))
        let salary = fillAnswer(q("salary"), saved: nil, c)
        XCTAssertTrue(salary.contains("$18–$22 an hour"))
        XCTAssertTrue(salary.contains("$21 an hour"))
        // Your own words win, still filled in.
        XCTAssertEqual(fillAnswer(q("why_company"), saved: "I love {company}.", c), "I love Peach Health.")
        // No resume: still reads naturally.
        let bare = fillAnswer(q("tell"), saved: nil, AnswerContext(job: j, profile: nil, details: [:]))
        XCTAssertTrue(bare.contains("hands-on experience"))
        XCTAssertFalse(bare.contains("{"))
        XCTAssertTrue(salaryAsk(pay: "", typicalHourly: 18.4).contains("$18.50 an hour"))
        XCTAssertTrue(salaryAsk(pay: "$45,000–$55,000/yr", typicalHourly: 0).contains("$53,000 a year"))
    }

    func testJobSearchBox() {
        var j = Job(id: "1", title: "Customer Care Representative", company: "Acme Health"); j.pay = "$18/hr"; j.skills = ["Epic"]
        j.reqs = jobRequirements("Bilingual Spanish preferred. No experience required. Health insurance and 401(k). Weekends required.")
        XCTAssertTrue(jobMatchesQuery(j, "acme"))
        XCTAssertTrue(jobMatchesQuery(j, "Spanish"))
        XCTAssertTrue(jobMatchesQuery(j, "401k"))
        XCTAssertTrue(jobMatchesQuery(j, "no experience"))
        XCTAssertTrue(jobMatchesQuery(j, "care weekends"))
        XCTAssertTrue(jobMatchesQuery(j, "epic"))
        XCTAssertFalse(jobMatchesQuery(j, "french"))
        XCTAssertFalse(jobMatchesQuery(j, "acme french"), "every word has to match")
        XCTAssertTrue(jobMatchesQuery(j, "  "))
    }

    func testPatternHints() {
        XCTAssertEqual(Rx.deriveHints(#"(?i)\b(five9)(\b|\W|$)"#), ["five9"])
        XCTAssertEqual(Rx.deriveHints(#"(?i)\b(athena(health|one)?)(\b|\W|$)"#), ["athena"])
        XCTAssertEqual(Rx.deriveHints(#"(?i)(send (you )?a check|cashier'?s check|mobile deposit)"#), ["send ", "cashier", "mobile deposit"])
        // Not safe to skip: an optional group, a second top-level choice, a short or pattern-like start, or case-sensitive.
        XCTAssertNil(Rx.deriveHints(#"(?i)\b(ms |microsoft )?excel"#))
        XCTAssertNil(Rx.deriveHints(#"(?i)(telegram)\b|\b(whatsapp)"#))
        XCTAssertNil(Rx.deriveHints(#"(?i)\b(us|usa)\b"#))
        XCTAssertNil(Rx.deriveHints(#"(?i)\b[\w.+-]+@gmail\.com"#))
        XCTAssertNil(Rx.deriveHints(#"\b(Remote)\b"#))
        // Hints never change the answer.
        let re = Rx(#"(?i)\b(quickbooks|five9)(\b|\W|$)"#)
        for t in ["Uses QuickBooks daily", "FIVE9 dialer", "no tools here", "quick books"] {
            XCTAssertEqual(re.matches(t, lower: LowerText(t)), re.matches(t), t)
        }
        XCTAssertTrue(LowerText("Hello WORLD").contains("world"))
        XCTAssertFalse(LowerText("Hello").contains("hello world"))
    }

    func testRequirementItems() {
        let html = "<p>You'll help members and meet the requirements of our clients.</p><h3>Responsibilities</h3><ul><li>Answer calls</li><li>Explain benefits to members</li></ul>"
            + "<h3>Requirements:</h3><ul><li>High school diploma or GED</li><li>1 - 2 years of customer service experience</li><li>Comfortable with Zendesk and Salesforce</li><li>A quiet, dedicated workspace</li></ul><h3>Benefits</h3><ul><li>Health insurance</li></ul>"
        let items = requirementItems(stripHTML(html))
        XCTAssertEqual(items, ["High school diploma or GED", "1 - 2 years of customer service experience", "Comfortable with Zendesk and Salesforce", "A quiet, dedicated workspace"])
        // Plain sentences work too.
        XCTAssertEqual(requirementItems("We are hiring! Qualifications: Must have a high school diploma. At least one year in a call center. Strong typing skills. What we offer: great pay."),
                       ["Must have a high school diploma", "At least one year in a call center", "Strong typing skills"])
        // No requirements heading: nothing.
        XCTAssertEqual(requirementItems("Answer calls and help customers. Great team."), [])
        XCTAssertEqual(asksOnResume(items, skills: ["Salesforce", "Excel"]), ["Comfortable with Zendesk and Salesforce"])
    }

    func testJobSourceText() {
        var a = Job(id: "a", title: "CSR", company: "Acme"); a.source = "Greenhouse"
        XCTAssertEqual(jobSourceText(a), "Hiring page listed for Acme (Greenhouse)")
        var b = Job(id: "b", title: "CSR", company: "Acme"); b.source = "Remotive"; b.url = "https://remotive.com/1"
        XCTAssertEqual(jobSourceText(b), "Found on Remotive")
        b.followUrl = "https://boards.greenhouse.io/acme/jobs/1"; b.applyVia = "Greenhouse"
        XCTAssertEqual(jobSourceText(b), "Found on Remotive → application page (Greenhouse)")
    }

    func testWorkModeTitleTags() {
        var r = Raw(id: "mode", title: "Hybrid Cloud Support Specialist")
        r.remote = true
        XCTAssertEqual(postingMode(r), .remote)
        r.title = "Customer Service Representative (Hybrid)"
        XCTAssertEqual(postingMode(r), .hybrid)
        r.title = "Customer Service Representative - On-site"
        XCTAssertEqual(postingMode(r), .office)
        r.title = "On-site Support Specialist"
        XCTAssertEqual(postingMode(r), .remote)
    }

    func testSearchNormalizationAndWorkModeAliases() {
        var j = Job(id: "search", title: "Customer Care Representative", company: "Café Health")
        j.scope = "US-wide"
        j.note = "Paid orientation"
        XCTAssertTrue(jobMatchesQuery(j, "cafe"))
        XCTAssertTrue(jobMatchesQuery(j, "customer\tcare\nrepresentative"))
        XCTAssertTrue(jobMatchesQuery(j, "CUSTOMER"))
        XCTAssertTrue(jobMatchesQuery(j, "work from home"))
        XCTAssertTrue(jobMatchesQuery(j, "telecommute"))
        XCTAssertTrue(jobMatchesQuery(j, "orientation"))
        XCTAssertTrue(jobMatchesQuery(j, "us-wide"))
        j.workMode = .office
        XCTAssertTrue(jobMatchesQuery(j, "on-site"))
        XCTAssertTrue(jobMatchesQuery(j, "in person"))
        XCTAssertFalse(jobMatchesQuery(j, "telecommute"))
        j.workMode = .hybrid
        XCTAssertTrue(jobMatchesQuery(j, "blended schedule"))
        XCTAssertFalse(jobMatchesQuery(j, "telecommute"))
    }

    func testSearchFindsDegreeAndType() {
        var j = Job(id: "s", title: "Support Agent", company: "Acme"); j.degree = "No degree required"; j.jobType = "Part-time"
        XCTAssertTrue(jobMatchesQuery(j, "no degree"))
        XCTAssertTrue(jobMatchesQuery(j, "part-time"))
        XCTAssertFalse(jobMatchesQuery(j, "full-time"))
    }

    func testStarParts() {
        let et = TimeZone(identifier: "America/New_York")!
        let now = Date(timeIntervalSince1970: 1_765_800_000)
        // A strong job: good pay, benefits, from the employer, no degree, daytime hours, open everywhere.
        var good = Job(id: "g", title: "Claims Specialist", company: "Acme"); good.pay = "$24/hr"; good.payHourly = 24
        good.degree = "No degree required"; good.scope = "US-wide"; good.jobType = "Full-time"; good.listedSince = now
        good.reqs = jobRequirements("Hours 9am-5pm Eastern. Health insurance, 401(k) and paid time off. 1 year of experience.")
        rate(&good, direct: true, tz: et, now: now)
        XCTAssertEqual(good.stars, 5.5)
        // No listed pay is average, not zero.
        var noPay = good; noPay.pay = ""; noPay.payHourly = 0
        let pay = starParts(noPay, direct: true, tz: et, now: now).first { $0.name == "Pay & benefits" }
        XCTAssertEqual(pay?.points, 1.25)
        XCTAssertEqual(pay?.bad, ["Pay not listed"])
        // A weak one: board-only, 1099, degree and 3 years needed, Windows only, late hours, listed for 60 days.
        var weak = Job(id: "w", title: "Support Agent", company: "B"); weak.pay = "$14/hr"; weak.payHourly = 14
        weak.degree = "Bachelor's degree required"; weak.scope = "3 states"; weak.listedSince = now.addingTimeInterval(-60 * 86400)
        weak.reqs = jobRequirements("Independent contractor (1099). Hours 11am-7pm Pacific. Windows PC required, Mac computers are not supported. 3+ years of experience.")
        let parts = starParts(weak, direct: false, tz: et, now: now)
        func part(_ n: String) -> StarPart? { parts.first { $0.name == n } }
        XCTAssertEqual(part("Requirements")?.points, 0)
        XCTAssertTrue(part("Requirements")?.bad.contains("Needs a Windows PC") == true)
        XCTAssertTrue(part("Real job")?.bad.contains("Listed for 60 days") == true)
        XCTAssertTrue(part("Fits your life")?.bad.contains("Independent contractor (1099)") == true)
        XCTAssertTrue(part("Fits your life")?.bad.contains("Hours: 2–10 PM your time") == true)
        rate(&weak, direct: false, tz: et, now: now)
        XCTAssertLessThanOrEqual(weak.stars, 1.5)
        XCTAssertTrue(weak.starWhy.first?.hasPrefix("Pay & benefits: ") == true)
    }

    func testRetiredCatalogCompanies() {
        func co(_ id: String, _ name: String, _ url: String, _ origin: String = "catalog") -> Company {
            Company(id: id, name: name, group: "Shared list", url: url, enabled: true, origin: origin)
        }
        // A healthy list: 300 filler companies plus the ones this test is about.
        var listed = (0..<300).map { CatalogCompany(name: "Filler \($0)", url: "https://jobs.lever.co/filler\($0)") }
        listed.append(CatalogCompany(name: "AbbVie", url: "https://jobs.smartrecruiters.com/AbbVie"))
        listed.append(CatalogCompany(name: "Acme", url: "https://jobs.lever.co/acme"))
        let mine = [
            co("a1", "AbbVie", "https://jobs.smartrecruiters.com/abbvie"),     // listed (case doesn't matter)
            co("a2", "AbbVie", "https://jobs.smartrecruiters.com/AbbVie2"),    // a second copy: goes
            co("d1", "desjardins", "https://desjardins.wd10.myworkdayjobs.com/desjardins2"),   // dropped from the list: goes
            co("f1", "Favco", "https://jobs.lever.co/favco"),                  // dropped, but you use it: stays
            co("m1", "My Own", "https://example.com/careers", "manual"),      // yours: never touched
            co("x1", "Acme", "https://jobs.lever.co/acme"),                    // listed: stays
        ]
        XCTAssertEqual(retiredCatalogCompanies(mine, listed: listed, keep: ["favco"]), ["a2", "d1"])
        // A broken or tiny list changes nothing.
        XCTAssertEqual(retiredCatalogCompanies(mine, listed: Array(listed.prefix(10)), keep: []), [])
    }

    func testTenKey() {
        XCTAssertEqual(tenKeyNeeded(jobRequirements("10-key speed of 8,000 KPH required.")), 8000)
        XCTAssertEqual(tenKeyNeeded(jobRequirements("Ten key at 9500 keystrokes per hour")), 9500)
        XCTAssertEqual(jobRequirements("10-key speed of 8,000 KPH required.").other.first { $0.hasPrefix("10-key") }, "10-key 8,000+ KPH")
        XCTAssertNil(tenKeyNeeded(jobRequirements("Typing 40 WPM")))
        // 100 correct keystrokes in 36 seconds is 10,000 per hour.
        let p = tenKeyPassage(seed: 42)
        XCTAssertEqual(p.split(separator: "\n").count, 60)
        XCTAssertEqual(tenKeyPassage(seed: 42), p)
        XCTAssertEqual(tenKeyScore(target: p, typed: String(p.prefix(100)), seconds: 36).wpm, 10000)
        XCTAssertEqual(kphText(12500), "12,500")
    }

    func testCompareJobs() {
        let et = TimeZone(identifier: "America/New_York")!
        let now = Date(timeIntervalSince1970: 1_765_800_000)
        var a = Job(id: "a", title: "CSR", company: "A"); a.pay = "$18/hr"; a.payHourly = 18
        a.reqs = jobRequirements("Hours 9am-5pm Eastern. Health insurance and 401(k). Typing 40 WPM.")
        a.listedSince = now.addingTimeInterval(-2 * 86400)
        var b = Job(id: "b", title: "CSR", company: "B"); b.pay = "$22/hr"; b.payHourly = 22
        b.reqs = jobRequirements("Hours 11am-7pm Eastern. Paid time off. Typing 60 WPM.")
        b.listedSince = now.addingTimeInterval(-40 * 86400)
        let rows = compareJobs([a, b], matches: [80, 55], myWPM: 45, tz: et, now: now)
        func row(_ l: String) -> CompareRow? { rows.first { $0.label == l } }
        XCTAssertEqual(row("Pay")?.best, [1])
        XCTAssertEqual(row("Resume match")?.values, ["80%", "55%"])
        XCTAssertEqual(row("Resume match")?.best, [0])
        XCTAssertEqual(row("Benefits")?.best, [0])
        XCTAssertEqual(row("Listed for")?.values, ["2 days", "40 days"])
        XCTAssertEqual(row("Listed for")?.best, [0])
        XCTAssertEqual(row("Typing speed")?.values, ["Needs 40 WPM ✓", "Needs 60 WPM (you: 45)"])
        // A tie has no winner, and rows with nothing to show are left out.
        XCTAssertEqual(winners([3, 3]), [])
        XCTAssertEqual(winners([nil, 5]), [])
        XCTAssertNil(compareJobs([a, b], now: now).first { $0.label == "Resume match" })
    }

    func testTypingSpeed() {
        // Read from a posting.
        XCTAssertEqual(typingNeeded(jobRequirements("Must type at least 45 WPM with high accuracy.")), 45)
        XCTAssertEqual(typingNeeded(jobRequirements("Typing speed of 50+ words per minute required.")), 50)
        XCTAssertNil(typingNeeded(jobRequirements("Answer calls and update records.")))
        // Scoring: 60 correct characters in 30 seconds is 12 words in half a minute, so 24 WPM.
        let target = String(repeating: "abcde ", count: 20)
        let typed = String(target.prefix(60))
        XCTAssertEqual(typingScore(target: target, typed: typed, seconds: 30), TypingResult(wpm: 24, accuracy: 100))
        // Mistakes count against speed and accuracy.
        let sloppy = String(repeating: "x", count: 10) + String(target.dropFirst(10).prefix(50))
        let r = typingScore(target: target, typed: sloppy, seconds: 30)
        XCTAssertEqual(r.wpm, 20)
        XCTAssertEqual(r.accuracy, 83)
        XCTAssertEqual(typingScore(target: target, typed: "", seconds: 30).wpm, 0)
        XCTAssertFalse(typingPassages.isEmpty)
    }

    func testYourHours() {
        let et = TimeZone(identifier: "America/New_York")!, pt = TimeZone(identifier: "America/Los_Angeles")!
        let winter = Date(timeIntervalSince1970: 1_765_800_000)   // mid-December
        // Read from a posting, then converted.
        let r = jobRequirements("Hours are 9am - 5pm Pacific, Monday through Friday.")
        XCTAssertTrue(r.schedule.contains("9 AM–5 PM PT"))
        let y = yourHours(r.schedule, in: et, on: winter)
        XCTAssertEqual(y?.text, "12–8 PM your time")
        XCTAssertEqual(y?.late, true)
        XCTAssertEqual(y?.early, false)
        // East Coast hours for someone on the West Coast start very early.
        let w = yourHours(["8 AM–5 PM ET"], in: pt, on: winter)
        XCTAssertEqual(w?.text, "5 AM–2 PM your time")
        XCTAssertEqual(w?.early, true)
        // Overnight shifts wrap past midnight.
        XCTAssertEqual(yourHours(["10 PM–6 AM CT"], in: et, on: winter)?.text, "11 PM–7 AM your time")
        // Same zone, or no zone: nothing to convert.
        XCTAssertNil(yourHours(["9 AM–5 PM ET"], in: et, on: winter))
        XCTAssertNil(yourHours(["9 AM–5 PM"], in: et, on: winter))
        XCTAssertNil(yourHours(["Monday–Friday"], in: et, on: winter))
    }

    func testClosingDate() {
        let cal = Calendar.current
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!
        func day(_ d: Date?) -> DateComponents? { d.map { cal.dateComponents([.year, .month, .day], from: $0) } }
        XCTAssertEqual(day(closingDate("Great team. Applications close on December 20, 2026. Apply today!", now: now)), DateComponents(year: 2026, month: 12, day: 20))
        XCTAssertEqual(day(closingDate("Deadline to apply: January 5", now: now)), DateComponents(year: 2027, month: 1, day: 5), "no year means the next one")
        XCTAssertNil(closingDate("Founded in 1999, we serve customers on December 20 every year.", now: now), "a date without a deadline word")
        XCTAssertNil(closingDate("Apply now!", now: now))
        var j = Job(id: "x", title: "A", company: "B")
        j.closes = closingDate("Applications close on December 17, 2026.", now: now)
        XCTAssertEqual(daysUntilClose(j, now: now), 2)
    }

    func testLocation() {
        XCTAssertEqual(locationCheck("Remote - US", remoteFlag: false), "US-wide")
        XCTAssertEqual(locationCheck("Remote - Georgia", remoteFlag: false), "Georgia")
        XCTAssertNil(locationCheck("Remote - Texas", remoteFlag: false))
        XCTAssertNil(locationCheck("Hybrid - Atlanta, GA", remoteFlag: true))
        XCTAssertNil(locationCheck("Remote - Canada", remoteFlag: false))
        XCTAssertNil(locationCheck("US-Remote | US-FL | US-MI | US-PA | US-TN | US-TX", remoteFlag: true))
        XCTAssertEqual(locationCheck("US-Remote | US-AZ | US-AR | US-GA | US-FL", remoteFlag: true), "4 states (incl. GA)")
        XCTAssertEqual(locationCheck("Remote - Florida; Remote - Georgia; Remote - Texas", remoteFlag: false), "3 states (incl. GA)")
        XCTAssertEqual(shortLocation("US-Remote | US-AZ | US-AR | US-CT | US-DE | US-FL | US-GA | US-IN"), "Remote · 7 states (incl. GA)")
    }

    func testRemoteFlagDoesNotOverrideWorkplace() {
        var settings = Settings()
        settings.requirePay = false
        settings.categories = Categories.all
        let context = ScanContext(settings: settings)
        var raw = Raw(id: "remote-test", title: "Customer Service Representative")
        raw.remote = true
        raw.url = "https://example.com/jobs/1"
        raw.desc = "Answer customer questions from home."
        for workplace in ["hybrid", "onsite", "on-site", "on site"] {
            raw.workplace = workplace
            let result = evaluate(raw, company: "Acme", saved: true, sc: context, settings: settings, isBoard: false)
            XCTAssertNil(result.0, workplace)
            XCTAssertEqual(result.1, "not open to your state", workplace)
        }
        raw.workplace = "remote"
        XCTAssertNotNil(evaluate(raw, company: "Acme", saved: true, sc: context, settings: settings, isBoard: false).0)
    }

    func testExplicitHiringExclusions() {
        Home.set("GA")
        XCTAssertTrue(excludesHomeState("We cannot hire in California, Georgia, or New York."))
        XCTAssertTrue(excludesHomeState("We are unable to hire residents of GA, NY and CA."))
        XCTAssertTrue(excludesHomeState("We cannot hire in TX. We cannot hire in Georgia."))
        XCTAssertFalse(excludesHomeState("We cannot hire in Texas. Georgia applicants welcome."))
        XCTAssertFalse(excludesHomeState("We cannot hire in Texas but we hire in Georgia."))
        XCTAssertFalse(excludesHomeState("We hire in Georgia and Texas."))
        XCTAssertFalse(excludesHomeState("We serve customers in Georgia."))
        XCTAssertFalse(excludesHomeState("We cannot hire in West Virginia."))
        var settings = Settings()
        settings.requirePay = false
        settings.categories = Categories.all
        let context = ScanContext(settings: settings)
        var raw = Raw(id: "state-exclusion", title: "Customer Service Representative")
        raw.remote = true
        raw.location = "Remote - US"
        raw.url = "https://example.com/jobs/1"
        raw.desc = "We cannot hire in Georgia."
        let result = evaluate(raw, company: "Acme", saved: true, sc: context, settings: settings, isBoard: false)
        XCTAssertNil(result.0)
        XCTAssertEqual(result.1, "not open to your state")
    }

    func testOtherState() {
        Home.set("TX")
        defer { Home.set("GA") }
        XCTAssertEqual(locationCheck("Remote - Texas", remoteFlag: false), "Texas")
        XCTAssertFalse(titleExcludesHome("Customer Service Representative - Remote - TX, TN, PA, MI, FL Only"))
        XCTAssertTrue(titleExcludesHome("Account Executive - Southeast"))
        XCTAssertEqual(stateNote("Only residents of the following states may apply: Georgia, Ohio."), "Only some states can apply — check that Texas is eligible")
        Home.set("zz")
        XCTAssertEqual(Home.state, "GA")
    }

    func testTitles() {
        XCTAssertEqual(cleanTitle("Job Posting Title Remote --- Automotive Customer Service Representative"), "Automotive Customer Service Representative (Remote)")
        XCTAssertTrue(titleExcludesHome("Healthcare Customer Service Representative - Remote - TX, TN, PA, MI, FL Only"))
        XCTAssertTrue(titleExcludesHome("FACTS Account Executive- Florida"))
        XCTAssertTrue(titleExcludesHome("Mid-Atlantic Account Executive"))
        for ok in ["Southeast Account Executive", "Customer Service Representative - Remote", "Account Executive - Georgia", "IT Support Specialist - Remote", "Customer Service Rep - GA, FL, TX Only"] {
            XCTAssertFalse(titleExcludesHome(ok), ok)
        }
    }

    func testPay() {
        XCTAssertEqual(parsePay("The pay range is $18.50 - $21 per hour."), "$18.50–$21/hr")
        XCTAssertEqual(parsePay("Salary: $45,000 to $55,000 annually"), "$45,000–$55,000/yr")
        XCTAssertEqual(parsePay("Eligible for a $500 sign-on bonus"), "")
        XCTAssertEqual(payHourly("$45,000–$55,000/yr"), 21.63)
        XCTAssertEqual(formatPeriodRange(4000, 5000, period: "monthly"), "$48,000–$60,000/yr")
        XCTAssertTrue(unrealisticPay("$75,000–$950,000/yr"))
        XCTAssertFalse(unrealisticPay("$80,000–$140,000/yr"))
    }

    func testMinimumPayWithSalaryCeilings() {
        XCTAssertTrue(belowMinimumPay("Up to $18/hr", minimum: 20))
        XCTAssertFalse(belowMinimumPay("Up to $25/hr", minimum: 20))
        XCTAssertFalse(belowMinimumPay("Up to $20/hr", minimum: 20))
        XCTAssertTrue(belowMinimumPay("Up to $31,200/yr", minimum: 20))
        XCTAssertTrue(belowMinimumPay("$18–$25/hr", minimum: 20))
        XCTAssertFalse(belowMinimumPay("$20–$25/hr", minimum: 20))
        XCTAssertFalse(belowMinimumPay("", minimum: 20))
        XCTAssertFalse(belowMinimumPay("Up to $18/hr", minimum: 0))
    }

    func testMalformedAndMaximumOnlyPay() {
        XCTAssertEqual(formatRange(.nan, 25, interval: "hour"), "")
        XCTAssertEqual(formatRange(20, .infinity, interval: "hour"), "")
        XCTAssertEqual(formatRange(0, 1e100, interval: "year"), "")
        XCTAssertEqual(formatRange(-20, 25, interval: "hour"), "")
        XCTAssertEqual(formatRange(30, 20, interval: "hour"), "")
        XCTAssertEqual(formatRange(0, 0, interval: ""), "")
        XCTAssertEqual(formatPeriodRange(1e308, 1e308, period: "monthly"), "")
        XCTAssertEqual(formatRange(0, 25, interval: ""), "Up to $25/hr")
        XCTAssertEqual(formatRange(20, 0, interval: "hour"), "$20/hr")
        XCTAssertEqual(formatRange(18.5, 22, interval: "hour"), "$18.50–$22/hr")
        XCTAssertEqual(formatPeriodRange(0, 5000, period: "monthly"), "Up to $60,000/yr")
        XCTAssertEqual(parsePay("Compensation: up to $25 per hour."), "Up to $25/hr")
        XCTAssertEqual(parsePay("Pay $0 per hour."), "")
        XCTAssertEqual(payHourly("Up to $25/hr"), 0)
        XCTAssertEqual(payHourly("$18–$25/hr"), 18)
        XCTAssertTrue(salaryAsk(pay: "Up to $25/hr", typicalHourly: 0).contains("full pay range"))
    }

    func testDegreeAndClosed() {
        XCTAssertEqual(degreeStatus("Bachelor's degree required."), "Degree required")
        XCTAssertEqual(degreeStatus("Bachelor's degree or equivalent experience."), "Degree preferred / or experience")
        XCTAssertEqual(degreeStatus("High school diploma or GED."), "No degree required")
        XCTAssertFalse(closedReason("Sorry, this job is no longer accepting applications.").isEmpty)
        XCTAssertTrue(closedReason("We are accepting applications on a rolling basis").isEmpty)
    }

    func testScams() {
        XCTAssertFalse(scamCheck(title: "Data Entry Clerk", desc: "Interview will be over Telegram with our hiring manager.", company: "Acme", pay: "$25/hr", category: Cat.data).isEmpty)
        XCTAssertFalse(scamCheck(title: "Entry-Level Data Entry Clerk$45 per Hour", desc: "Type data.", company: "Victory Staffing", pay: "$45–$55/hr", category: Cat.data).isEmpty)
        XCTAssertFalse(scamCheck(title: "Remote Data Entry Assistant", desc: "Data entry.", company: "Copperhead Grille", pay: "$75,000–$950,000/yr", category: Cat.data).isEmpty)
        XCTAssertTrue(scamCheck(title: "Fraud Intelligence Analyst", desc: "Investigate where a Social Security Number or bank account details were misused.", company: "SentiLink", pay: "$70,000/yr", category: Cat.finance).isEmpty)
        XCTAssertTrue(scamCheck(title: "Customer Service Representative", desc: "Answer calls. Pay $18-$21 per hour.", company: "Humana", pay: "$18–$21/hr", category: Cat.service).isEmpty)
    }

    func testText() {
        XCTAssertEqual(stripHTML("<p>Hello&nbsp;<b>world</b> &amp; you</p>"), "Hello world & you")
        XCTAssertNotNil(parseAnyTime("2026-12-10T08:00:00Z"))
        XCTAssertNotNil(parseAnyTime("1765353600"))
        XCTAssertNotNil(parseWorkdayPosted("Posted 3 Days Ago"))
    }

    func testDirectRequisitionsKeepDistinctOpenings() {
        var first = Job(id: "first", title: "Support Specialist", company: "Acme")
        first.source = "Greenhouse"
        first.url = "https://boards.greenhouse.io/acme/jobs/123?utm_source=board"
        var copy = first
        copy.id = "copy"
        copy.source = "Remotive"
        copy.followUrl = "https://boards.greenhouse.io/acme/jobs/123?gh_src=another"
        var second = first
        second.id = "second"
        second.url = "https://boards.greenhouse.io/acme/jobs/456"
        XCTAssertEqual(first.searchIdentityKey, copy.searchIdentityKey)
        XCTAssertNotEqual(first.searchIdentityKey, second.searchIdentityKey)
        XCTAssertEqual(mergePartialResults([first], previous: [copy, second]).map(\.id), ["first", "second"])

        first.url = "https://careers.acme.com/jobs?jobId=123"
        second.url = "https://careers.acme.com/jobs?jobId=456"
        XCTAssertNotEqual(first.searchIdentityKey, second.searchIdentityKey)
        second.url = "https://careers.acme.com/jobs?utm_campaign=search&jobId=123"
        XCTAssertEqual(first.searchIdentityKey, second.searchIdentityKey)
    }

    func testPartialSearchKeepsUniqueResults() {
        var fresh = Job(id: "fresh", title: "Support Agent", company: "Acme")
        fresh.isNew = true
        var older = Job(id: "older", title: "support agent", company: "ACME")
        older.isNew = true
        var retained = Job(id: "retained", title: "Claims Processor", company: "Beta")
        retained.isNew = true
        let merged = mergePartialResults([fresh], previous: [older, retained, retained, fresh])
        XCTAssertEqual(merged.map(\.id), ["fresh", "retained"])
        XCTAssertTrue(merged[0].isNew)
        XCTAssertFalse(merged[1].isNew)
        XCTAssertEqual(mergePartialResults([], previous: [retained, retained]).count, 1)
    }

    func testPostingDatesAndSearchCache() {
        let now = Date(timeIntervalSince1970: 1_797_408_000)
        let cal = Calendar.current
        XCTAssertEqual(parseWorkdayPosted("Posted 2 Hours Ago", now: now), cal.date(byAdding: .hour, value: -2, to: now))
        XCTAssertEqual(parseWorkdayPosted("Posted 15 Minutes Ago", now: now), cal.date(byAdding: .minute, value: -15, to: now))
        XCTAssertEqual(parseWorkdayPosted("Posted 2 Weeks Ago", now: now), cal.date(byAdding: .weekOfYear, value: -2, to: now))
        XCTAssertEqual(parseWorkdayPosted("Posted 30+ Days Ago", now: now), cal.date(byAdding: .day, value: -31, to: now))
        XCTAssertEqual(parseAnyTime("1765353600000"), parseAnyTime("1765353600"))
        XCTAssertNil(parseAnyTime("999999999999999"))
        XCTAssertNil(parseAnyTime("-1"))
        var st = Settings()
        st.days = 3
        let sc = ScanContext(settings: st, now: now)
        XCTAssertTrue(sc.recent(nil))
        XCTAssertTrue(sc.recent(now))
        XCTAssertFalse(sc.recent(now.addingTimeInterval(3 * 86400)))
        XCTAssertFalse(sc.recent(now.addingTimeInterval(-5 * 86400)))
        let key = searchKey(st)
        st.trustCompanies = ["Acme"]
        XCTAssertNotEqual(searchKey(st), key)
        XCTAssertTrue(searchKey(st).contains(AppInfo.version))
        XCTAssertNil(locationCheck("Remote US - Texas only", remoteFlag: true))
        XCTAssertNotNil(locationCheck("Remote US - Georgia only", remoteFlag: true))
    }

    func testOutsideUS() {
        XCTAssertTrue(foreignOnly(location: "Toronto, ON", desc: "", pay: ""))
        XCTAssertTrue(foreignOnly(location: "Remote - British Columbia", desc: "", pay: ""))
        XCTAssertTrue(foreignOnly(location: "Remote", desc: "You must reside in Canada to be considered.", pay: ""))
        XCTAssertTrue(foreignOnly(location: "Remote", desc: "This is a remote role open to candidates across Canada.", pay: ""))
        XCTAssertTrue(foreignOnly(location: "Remote", desc: "", pay: "CA$55,000 - CA$65,000"))
        XCTAssertFalse(foreignOnly(location: "Remote", desc: "Open to candidates anywhere in the US or Canada.", pay: "$20/hr"))
        XCTAssertFalse(foreignOnly(location: "Remote - US", desc: "We serve customers across Canada and the US.", pay: ""))
        XCTAssertFalse(foreignOnly(location: "Remote", desc: "Join us! Great benefits.", pay: "$18 - $20 per hour"))
        XCTAssertFalse(foreignOnly(location: "Customer Service Agent, on-call", desc: "", pay: ""))
        XCTAssertNil(locationCheck("Remote - Anywhere in Canada", remoteFlag: true))
        XCTAssertNil(locationCheck("Remote, Toronto", remoteFlag: true))
        XCTAssertEqual(locationCheck("Remote - United States", remoteFlag: true), "US-wide")
    }

    func testRealEmployers() {
        XCTAssertNotNil(impersonation(company: "Amazon", applyLink: "https://forms.gle/abc"))
        XCTAssertNil(impersonation(company: "Amazon", applyLink: "https://www.amazon.jobs/en/jobs/123"))
        XCTAssertNil(impersonation(company: "Small Biz LLC", applyLink: "https://example.com/apply"))
        XCTAssertTrue(linkMatchesCompany("https://boards.greenhouse.io/teleperformance/jobs/1", "Teleperformance"))
        XCTAssertTrue(linkMatchesCompany("https://concentrix.wd1.myworkdayjobs.com/External", "Concentrix"))
        XCTAssertFalse(linkMatchesCompany("https://jobs.lever.co/acme/1", "Teleperformance"))
        XCTAssertGreaterThan(scamScore(title: "Data Entry", desc: "Apply here: https://forms.gle/xyz", company: "X Co", pay: "", category: Cat.data).score, 2)
        XCTAssertGreaterThan(scamScore(title: "Chat Agent", desc: "The interview will be held via text with our hiring manager.", company: "X Co", pay: "", category: Cat.chat).score, 2)
    }

    func testInterviewPrep() {
        let call = InterviewPrep.questions(category: Cat.callCenter)
        XCTAssertGreaterThan(call.count, InterviewPrep.general.count)
        XCTAssertEqual(InterviewPrep.questions(category: "Unknown").count, InterviewPrep.general.count)
        XCTAssertFalse(InterviewPrep.checklist.isEmpty)
    }

    func testBrokenFeeds() {
        // A bare "&" and an HTML entity: strict XML stops, the cleanup recovers every item.
        let bad = """
        <rss><channel><item><title>Support Rep &nbsp;at Acme & Co</title><link>https://a.com/1</link></item>
        <item><title>Data Entry Clerk</title><link>https://a.com/2?x=1&y=2</link><job_listing:company>Beta</job_listing:company></item></channel></rss>
        """
        let items = parseRSS(Data(bad.utf8))
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(str(items[1]["company"]), "Beta")
        // Unclosed HTML inside a description: read item by item.
        let worse = "<rss><channel><item><title>Chat Agent</title><description><p>Great job<br></description><link>https://b.com/1</link></item><item><title>Call Center Rep</title><link>https://b.com/2</link></item></channel></rss>"
        XCTAssertEqual(parseRSS(Data(worse.utf8)).count, 2)
    }

    func testNotReallyRemote() {
        XCTAssertFalse(inPersonNote("Paid on-site training for the first two weeks, then fully remote.").isEmpty)
        XCTAssertFalse(inPersonNote("Occasional visits to the office in Atlanta.").isEmpty)
        XCTAssertTrue(inPersonNote("This is a fully remote role.").isEmpty)
    }

    func testJobPostingData() {
        let page = """
        <html><head><script type="application/ld+json">
        {"@context":"https://schema.org","@graph":[{"@type":"Organization","name":"Acme"},
         {"@type":"JobPosting","title":"Remote Customer Service Representative","datePosted":"2026-12-01",
          "jobLocationType":"TELECOMMUTE","applicantLocationRequirements":{"@type":"Country","name":"USA"},
          "description":"&lt;p&gt;Help customers by phone.&lt;/p&gt;","url":"https://careers.acme.com/jobs/123-csr",
          "baseSalary":{"@type":"MonetaryAmount","currency":"USD","value":{"@type":"QuantitativeValue","minValue":18,"maxValue":20,"unitText":"HOUR"}}}]}
        </script></head><body>
        <a href="/jobs/123-csr">CSR</a><a href="/jobs/456-data-entry">Data</a><a href="https://other.com/jobs/789-x">X</a><a href="/about">About</a>
        </body></html>
        """
        let posts = jobPostings(in: page)
        XCTAssertEqual(posts.count, 1)
        let r = rawFromPosting(posts[0], pageURL: "https://careers.acme.com/jobs")
        XCTAssertNotNil(r)
        XCTAssertTrue(r!.remote)
        XCTAssertTrue(r!.location.contains("USA"))
        XCTAssertTrue(r!.pay.contains("/hr"), r!.pay)
        XCTAssertEqual(r!.url, "https://careers.acme.com/jobs/123-csr")
        XCTAssertNotNil(locationCheck(r!.location, remoteFlag: r!.remote))
        // Only job pages on the same site count.
        XCTAssertEqual(jobDetailLinks(page, base: URL(string: "https://careers.acme.com/jobs")!).count, 2)
        XCTAssertNotNil(readers["Careers page"])
    }
}
