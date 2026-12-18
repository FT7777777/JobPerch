import Foundation

private let reHybridDesc = Rx(#"(?i)(this (role|position|job) is (a )?hybrid|hybrid (work )?(schedule|model|role|position)|in[- ]office \d+ days|\d+ days (a|per) week (in|on)[- ](the )?(office|site)|must (be able to )?commute|(must|required to|need to) (live|reside|be located|be based) within \d+ ?(miles|mi\b|km)|within (a )?(reasonable )?commut(ing|able) distance|temporarily remote|remote (until|through) (\w+ ){0,3}(return|transition)|(after|following|once) (the )?(initial )?(training|onboarding)( period)?,? (you will|this role will|the role will|employees will) (work|report|return) (on[- ]?site|in[- ](the )?office|in[- ]person))"#, anyOf: ["hybrid","office","commute","commut","within","remote","training","onboarding"])
/// Partly in person (training, orientation, occasional office days): still remote, but you need to live nearby.
private let reInPersonDesc = Rx(#"(?i)((on[- ]?site|in[- ](the )?office|in[- ]person) (paid )?(training|orientation|onboarding)|(training|orientation|onboarding) (will be|is|takes place) (held )?(on[- ]?site|in[- ](the )?office|in[- ]person)|(occasional|periodic|quarterly|monthly) (visits|trips|travel) to (the|our|a) (office|site|location)|(occasionally|periodically) (required|expected|asked) to (come|report|travel) (in)?to (the|our|an?) (office|site))"#, anyOf: ["training", "orientation", "onboarding", "visits", "trips", "travel", "occasionally", "periodically"])

/// A note when a remote job still needs some time in person.
public func inPersonNote(_ desc: String) -> String {
    reInPersonDesc.matches(desc, lower: LowerText(desc)) ? "Some in-person time (training or office visits): check the location before applying" : ""
}

private let hybridLabel = Rx(#"(?i)\bhybrid\b"#)
private let officeLabel = Rx(#"(?i)\b(on[- ]?site|in[- ](the )?office|in[- ]person|office[- ]based)\b"#)
private let officeRequirement = Rx(#"(?i)\b((this )?(role|position|job) is (an? |fully |100% )?|must (work|report) |(fully|100%) )(on[- ]?site|in[- ](the )?office|in[- ]person)\b|\b(on[- ]?site|in[- ]office) (role|position|job|only)\b|\b(5|five) days (a|per) week in (the )?office\b"#)
private let hybridSchedule = Rx(#"(?i)\bhybrid (work|arrangement|schedule|model|role|position|job)\b|\b(one|two|three|four|[1-4]) days (a |per |each )?week(ly)? (in|on)[- ](the )?(office|site)\b|\bin[- ]office [1-4] days\b"#)

// Explicit attendance requirements, including common federal job announcements.
private let reNoRemote = Rx(#"(?i)\b(?:remote (?:work|work arrangement|work option) (?:is )?(?:not available|not permitted|not allowed|not offered)|(?:this (?:position|role|job) is )?not (?:a )?remote (?:position|role|job)|remote (?:work )?(?:eligible|eligibility)\s*:\s*no\b|remote job\s*:\s*no\b|(?:no|not eligible for) telework\b|telework (?:eligible|eligibility)\s*:\s*no\b)"#, anyOf: ["remote","telework"])
private let reRegularOffice = Rx(#"(?i)\b(?:must (?:be able to )?(?:work|report) (?:daily |regularly )?(?:at|from|in|to) (?:our|the|a) (?:office|facility|worksite|work site|hospital|clinic|branch)|(?:this|the) (?:position|job|role) (?:requires|involves) (?:daily|full[- ]time) (?:on[- ]?site|in[- ]person|office) (?:attendance|presence|work)|(?:all|five|5) (?:working |business )?days (?:a|per|each) week (?:at|in) (?:the |our )?office)\b"#, anyOf: ["must","requires","involves","week"])
private let reMixedSchedule = Rx(#"(?i)\b(?:[1-4]|one|two|three|four) days (?:a |per |each )?week (?:working )?(?:remotely|from home)\b|\b(?:split|divide) (?:your |their |the )?(?:time|workweek) between (?:the |our )?office and (?:home|remote work)\b"#, anyOf: ["days","split","divide"])
private let reSplitDays = Rx(#"(?i)\b(?:[1-4]|one|two|three|four) days (?:on[- ]?site|in[- ](?:the )?office)\s*(?:[,;/+–—-]|and)\s*(?:[1-4]|one|two|three|four) days (?:remote(?:ly)?|from home)\b|\b(?:[1-4]|one|two|three|four) days (?:remote(?:ly)?|from home)\s*(?:[,;/+–—-]|and)\s*(?:[1-4]|one|two|three|four) days (?:on[- ]?site|in[- ](?:the )?office)\b"#, anyOf: ["days"])

private let titleHybridTag = Rx(#"(?i)(?:\(\s*hybrid\s*\)|\[\s*hybrid\s*\]|(?:^|[-–—|:])\s*hybrid\s*(?:$|[-–—|:]))"#)
private let titleOfficeTag = Rx(#"(?i)(?:\(\s*(?:on[- ]?site|in[- ]office|in[- ]person)\s*\)|\[\s*(?:on[- ]?site|in[- ]office|in[- ]person)\s*\]|(?:^|[-–—|:])\s*(?:on[- ]?site|in[- ]office|in[- ]person)\s*(?:$|[-–—|:]))"#)

/// Keep unknown arrangements out of office searches. A city alone proves no attendance requirement.
func postingMode(_ r: Raw) -> WorkMode? {
    let label = r.workplace.replacingOccurrences(of: "_", with: " ") + " " + r.location + " " + r.title
    let lower = LowerText(r.desc)
    // A clearly stated mixed schedule takes precedence over a generic remote tag.
    if reMixedSchedule.matches(r.desc, lower: lower) || reSplitDays.matches(r.desc, lower: lower) { return .hybrid }

    if hybridLabel.matches(r.workplace) { return .hybrid }
    if officeLabel.matches(r.workplace.replacingOccurrences(of: "_", with: " ")) { return .office }
    // Titles can describe the work itself ("Hybrid Cloud", "On-site Support") rather
    // than the employee's attendance. Trust explicit location labels and schedules;
    // accept a title tag only when it is clearly separated from the role name.
    if hybridLabel.matches(r.location) { return .hybrid }
    if officeLabel.matches(r.location) { return .office }
    if titleHybridTag.matches(r.title) { return .hybrid }
    if titleOfficeTag.matches(r.title) { return .office }
    if (lower.contains("hybrid") || lower.contains("days")) && hybridSchedule.matches(r.desc) { return .hybrid }
    if reRegularOffice.matches(r.desc, lower: lower) { return .office }
    if reNoRemote.matches(r.desc, lower: lower) {
        // Federal postings may say "Remote job: No" while offering telework.
        // That is not enough to infer a specific attendance arrangement.
        if r.desc.range(of: #"(?i)\btelework (?:eligible|eligibility)\s*:\s*yes\b"#, options: .regularExpression) != nil { return nil }
        return .office
    }
    if (lower.contains("office") || lower.contains("site") || lower.contains("person")) && officeRequirement.matches(r.desc) { return .office }
    if reHybridDesc.matches(r.desc, lower: lower) {
        // Commuting distance and temporary remote work alone do not establish a hybrid schedule.
        return hybridLabel.matches(r.desc) ? .hybrid : nil
    }
    return r.remote || reRemote.matches(label) || reStrongRemote.matches(r.desc, lower: lower) ? .remote : nil
}

/// Decides whether a posting is a match. Returns the job, or the reason it was left out.
public func evaluate(_ r0: Raw, company: String, saved: Bool, sc: ScanContext, settings st: Settings, isBoard: Bool) -> (Job?, String) {
    var r = r0
    r.title = sc.cleanedTitle(r.title)
    guard let cat = sc.category(r.title), sc.cats.contains(cat) || cat == Cat.extra else { return (nil, "not one of your job types") }
    if !sc.recent(r.posted) { return (nil, "older than your date range") }
    var loc = r.location.trimmingCharacters(in: CharacterSet(charactersIn: "; ")).trimmed
    r.desc = Rx.prepare(r.desc)
    if let reason = sc.postingFilterReason(title: r.title, description: r.desc, posted: r.posted) { return (nil, reason) }
    guard let mode = postingMode(r), st.workModes.contains(mode) else { return (nil, "not open to your state") }
    let matching: Set<String>
    let eligible: Set<String>
    if mode == .remote {
        eligible = Set(eligibleRemoteStateCodes(location: loc, workplace: r.workplace, title: r.title, description: r.desc))
        matching = eligible.intersection(sc.selectedStates)
    } else {
        eligible = localPostingStates(location: loc, title: r.title, description: r.desc)
            .subtracting(hiringExcludedStates(r.desc))
            .filter { !titleExcludesHome(r.title, state: $0) }
        matching = eligible.intersection(sc.selectedStates)
    }
    guard let matched = matching.min() else { return (nil, "not open to your state") }
    if foreignOnly(location: loc + " " + r.title, desc: r.desc, pay: r.pay) { return (nil, "not open to US residents") }
    let scope = eligibilityScope(eligible, selected: sc.selectedStates, mode: mode)
    if mode != .remote && statesIn(loc).isEmpty { loc = matching.sorted().map { Home.nameOf($0) }.joined(separator: ", ") + " (from posting)" }
    let closed = closedReason(r.desc)
    if !closed.isEmpty { return (nil, "closed: " + closed) }
    let pay = r.pay.isEmpty ? parsePay(r.desc) : r.pay
    if !isBoard, let why = impersonation(company: company, applyLink: r.url) {
        return (nil, "possible scam: " + why)
    }
    let normalizedEmployer = company.trimmed.lowercased()
    if normalizedEmployer.isEmpty { return (nil, "possible scam: missing employer name") }
    let trusted = sc.trustedEmployerNames.contains(normalizedEmployer)
    if let why = unsafeApplicationLink(r.url) { return (nil, "possible scam: " + why) }
    // One scam check supplies warnings and filtering for all feed sources.
    let scam = scamScore(title: r.title, desc: r.desc, company: company, pay: pay, category: cat)
    // Critical requests must be blocked regardless of source or trusted company name.
    if let warning = criticalScamWarning(scam.why) { return (nil, "possible scam: " + warning) }
    // Trusted names can still override ordinary board scoring, never critical checks.
    if isBoard && !trusted {
        let limit = st.scamLevel == "relaxed" ? 5 : st.scamLevel == "strict" ? 2 : 3
        if scam.score >= limit { return (nil, "possible scam: " + scam.why.joined(separator: ", ")) }
    }
    if pay.isEmpty && st.requirePay { return (nil, "no pay listed") }
    if belowMinimumPay(pay, minimum: st.minPayHourly) { return (nil, "below your minimum pay") }
    if loc.isEmpty { loc = "Remote" }
    var j = Job(id: r.id, title: r.title.trimmed, company: company)
    j.workMode = mode
    j.eligibleStateCodes = eligible.sorted()
    j.scamPts = scam.score
    j.saved = saved; j.category = cat; j.location = shortLocation(loc, state: matched); j.scope = scope; j.pay = pay
    // Only analyze fields required for advanced filters before building display metadata.
    j.jobType = jobTypeOf(r.title, r.desc)
    if let reason = sc.advancedFilters.employmentReason(j.jobType) { return (nil, reason) }
    j.reqs = jobRequirements(r.desc)
    let attendance = mode == .remote ? inPersonNote(r.desc) : ""
    j.note = attendance
    if let reason = sc.advancedFilters.reason(j) { return (nil, reason) }
    j.degree = degreeStatus(r.desc); j.note = [stateNote(r.desc, state: matched), attendance].filter { !$0.isEmpty }.joined(separator: ". "); j.posted = r.posted; j.url = r.url
    j.snippet = snippet(r.desc); j.payHourly = payHourly(pay); j.skills = findSkills(r.title + " " + r.desc)
    j.summary = summaryOf(j.snippet); j.closes = closingDate(r.desc); j.asks = requirementItems(r.desc)
    if j.location.count > 140 { j.location = String(j.location.prefix(137)) + "…" }
    return (j, "")
}

/// Live state of a search, shown in the app.
public struct ScanProgress: Sendable, Equatable {
    public var running = false
    public var total = 0
    public var done = 0
    public var found = 0
    public var current = ""
    public var message = ""
    public var started: Date?
    public var finished: Date?
    public init() {}
}

/// Runs searches: every enabled company's hiring system plus the job boards.
public final class Scanner: @unchecked Sendable {
    public let store: Store
    private let lock = NSLock()
    private var _progress = ScanProgress()
    private var _live: [Job] = []
    private var liveRevision: UInt64 = 0
    private var counts: [String: Int] = [:]
    private var boardIssues: [String: String] = [:]
    private var observedBoardIDs = Set<String>()
    private var left: [LeftOut] = []
    private var rejectedResults = Set<String>()
    private var found: [String: Suggestion] = [:]
    private var task: Task<Void, Never>?

    /// Called on any thread when progress or live results change.
    public var onChange: (@Sendable () -> Void)?
    /// A nil summary ends the UI wait without notifying for stops or problem-only retries.
    public var onSearchEnd: (@Sendable (SearchSummary?, [String]) -> Void)?
    /// Compatibility callback with the first new listing and newly added employers.
    public var onFinish: (@Sendable (Int, Int, Job?, [String]) -> Void)?

    public init(store: Store) { self.store = store }

    public var progress: ScanProgress { lock.lock(); defer { lock.unlock() }; return _progress }
    public var live: [Job] { lock.lock(); defer { lock.unlock() }; return _live }

    /// One coherent snapshot; do not retain the growing array on progress-only updates.
    public func snapshot(since revision: UInt64?) -> (progress: ScanProgress, revision: UInt64, jobs: [Job]?) {
        lock.withLock {
            (_progress, liveRevision, revision == liveRevision ? nil : _live)
        }
    }

    private var lastNotify = Date.distantPast
    /// Changes progress; tells the window at most ~12 times a second (always when a search starts or ends).
    private func update(_ f: (inout ScanProgress) -> Void) {
        lock.lock()
        let was = _progress.running
        f(&_progress)
        let now = Date()
        let tell = was != _progress.running || now.timeIntervalSince(lastNotify) > 0.08
        if tell { lastNotify = now }
        lock.unlock()
        if tell { onChange?() }
    }

    public func stop() {
        let active = lock.withLock { task }
        active?.cancel()
    }

    /// Starts a search. `problemsOnly` re-checks only companies whose last check failed.
    @discardableResult
    public func start(problemsOnly: Bool = false) -> Bool {
        lock.lock()
        if _progress.running { lock.unlock(); return false }
        _progress = ScanProgress(); _progress.running = true; _progress.started = Date(); _progress.message = "Starting…"
        _live = []; liveRevision &+= 1
        counts = [:]; boardIssues = [:]; observedBoardIDs = []; left = []; found = [:]; rejectedResults = []
        // Publish the task while holding the lock, so Stop cannot miss a just-started search.
        task = Task.detached(priority: .userInitiated) { [self] in
            await run(problemsOnly: problemsOnly)
        }
        lock.unlock()
        onChange?()
        return true
    }

    private func countReason(_ why: String) {
        guard let group = scanRejectionGroup(why) else { return }
        lock.withLock { counts[group, default: 0] += 1 }
    }

    private func mergeRejectionCounts(_ batch: [String: Int]) {
        guard !batch.isEmpty else { return }
        lock.withLock {
            for (group, count) in batch { counts[group, default: 0] += count }
        }
    }

    private func noteLeftOut(_ r: Raw, _ company: String, _ source: String, _ why: String) {
        guard why.hasPrefix("possible scam") || why.hasPrefix("closed") else { return }
        let key = resultSafetyKey(company: company, title: r.title)
        lock.lock()
        rejectedResults.insert(key)
        if left.count < 300 { left.append(LeftOut(title: r.title, company: company, url: r.url, source: source, reason: why)) }; lock.unlock()
    }

    /// Keeps a blocked job-board listing (a big brand's name without its hiring site) for the weekly report and Left out list.
    private func noteBlocked(_ j: Job, _ source: String, _ why: String) {
        let key = resultSafetyKey(company: j.company, title: j.title)
        lock.lock()
        rejectedResults.insert(key)
        if left.count < 300 { left.append(LeftOut(title: j.title, company: j.company, url: j.url, source: source, reason: why)) }; lock.unlock()
    }

    private func run(problemsOnly: Bool) async {
        let st = store.settings
        let scanKey = searchKey(st)
        let now = Date()
        var pausedCompanies = 0
        store.write { companies, _, _ in
            pausedCompanies = quarantineAutomaticCompanies(&companies, now: now)
        }
        if pausedCompanies > 0 { store.persist() }
        let sc = ScanContext(settings: st, now: now)
        // A position hint avoids repeated linear scans of thousands of employers.
        // Every write checks the hint again, since the user may edit the list.
        let companySnapshot = store.companies
        // All boards share the same membership lookup for this scan.
        let enabled: [Company] = companySnapshot.filter { c in
            guard c.enabled else { return false }
            if problemsOnly { return c.lastStatus == "error" || c.lastStatus == "unsupported" }
            return st.useSaved
        }
        // Bounded keyword-based employer searches are not proof of no openings.
        // Revisit those sooner, and revisit yesterday's rotated search coverage.
        let reuse = !problemsOnly && !st.recheckAll && store.state.lastSearchKey == scanKey
        let comps = enabled.filter { c in
            !(reuse && canReuseEmployerNoMatch(c, now: now))
        }
        let skipped = enabled.count - comps.count
        let boards = (st.useFeeds && !problemsOnly) ? Catalog.activeSources(store).filter { !st.disabledBoards.contains($0.name) && $0.supports(st.workModes) } : []
        // Skip unused indexes on single-source runs and avoid temporary tuple arrays.
        let savedCompanyNames: Set<String> = boards.isEmpty ? [] : Set(companySnapshot.lazy.map { $0.name.lowercased() })
        let companyIndices: [String: Int] = comps.isEmpty ? [:] : Dictionary(
            companySnapshot.enumerated().lazy.map { ($0.element.id, $0.offset) },
            uniquingKeysWith: { first, _ in first })
        update { $0.total = comps.count + boards.count
                 $0.message = skipped > 0 ? "Checking companies… (skipping \(skipped) with recently checked no-match results)" : "Checking companies…"
                 if pausedCompanies > 0 { $0.message += " · paused \(pausedCompanies) automatic companies for review" } }

        // One locked append per employer batch; board results still arrive individually
        // as their application links are verified.
        let addBatch: @Sendable ([Job]) -> Void = { [self] jobs in
            guard !jobs.isEmpty else { return }
            update { progress in
                _live.append(contentsOf: jobs)
                liveRevision &+= 1
                progress.found = _live.count
            }
        }
        let add: @Sendable (Job) -> Void = { j in addBatch([j]) }
        // Interleave boards and prioritized employers so neither source type blocks the other.
        // Keep per-host connection limits and all screening checks unchanged.
        let ordered = prioritizedEmployers(comps)
        var scheduled: [Either] = []
        scheduled.reserveCapacity(boards.count + ordered.count)
        for i in 0..<max(boards.count, ordered.count) {
            if i < boards.count { scheduled.append(.board(boards[i])) }
            if i < ordered.count { scheduled.append(.company(ordered[i])) }
        }
        let work = scheduled
        let limit = st.searchSpeed == "gentle" ? 24 : st.searchSpeed == "fast" ? 72 : 56
        await parallel(limit, work.count) { [self] i in
            if Task.isCancelled { return }
            switch work[i] {
            case .company(let c): await checkCompany(c, indexHint: companyIndices[c.id], sc: sc, st: st, problemsOnly: problemsOnly, addBatch: addBatch)
            case .board(let b): await checkBoard(b, sc: sc, st: st, saved: savedCompanyNames, add: add)
            }
            update { $0.done += 1 }
        }
        let stopped = Task.isCancelled
        finish(live, sc: sc, st: st, scanKey: scanKey, started: now, companies: enabled.count, boards: boards.count, stopped: stopped, problemsOnly: problemsOnly)
    }

    private enum Either { case company(Company), board(SourceSpec) }

    private func setCompany(_ id: String, hint: Int?, _ f: (inout Company) -> Void) {
        store.write { cs, _, _ in
            if let hint, cs.indices.contains(hint), cs[hint].id == id {
                f(&cs[hint])
            } else if let i = cs.firstIndex(where: { $0.id == id }) {
                f(&cs[i])
            }
        }
    }

    private func checkCompany(_ c0: Company, indexHint: Int?, sc: ScanContext, st: Settings, problemsOnly: Bool, addBatch: @escaping @Sendable ([Job]) -> Void) async {
        update { $0.current = c0.name }
        var ats = problemsOnly ? "" : c0.ats, atsURL = c0.atsUrl
        func status(_ s: String, _ note: String, _ n: Int) {
            setCompany(c0.id, hint: indexHint) { $0.lastStatus = s; $0.lastNote = note; $0.lastFound = n; $0.lastCheck = Date() }
        }
        // Sites that can't be read are tried again once a week (or right away if the link changes).
        if ats.isEmpty, c0.lastStatus == "unsupported", let t = c0.lastCheck, Date().timeIntervalSince(t) < 7 * 86400, !problemsOnly { return }
        if ats.isEmpty || ats == "unsupported" {
            let d = await detectATS(c0.url)
            if Task.isCancelled { return }
            if d.ats.isEmpty {
                status("unsupported", d.problem, 0)
                setCompany(c0.id, hint: indexHint) { $0.ats = ""; $0.atsUrl = "" }
                return
            }
            ats = d.ats; atsURL = d.url
            setCompany(c0.id, hint: indexHint) { $0.ats = d.ats; $0.atsUrl = d.url }
        }
        guard let reader = readers[ats] else { status("unsupported", "uses a careers system this app can't read yet", 0); return }
        let name = c0.name
        let readURL = atsURL
        let received: [Raw]
        do {
            // Sites that failed last time get less time, so a dead site can't hold up the search.
            received = try await withTimeout(c0.lastStatus == "error" ? 25 : 45) {
                try await reader(sc, readURL) { [self] t in self.update { $0.current = name + " — " + t } }
            }
        } catch let e as HTTPError where [400, 404, 422].contains(e.code) {
            if Task.isCancelled { return }
            status("error", "the saved hiring-system link doesn't work any more — paste a new one", 0)
            setCompany(c0.id, hint: indexHint) { $0.ats = "" }   // detect again next time
            return
        } catch is TimeoutError {
            if Task.isCancelled { return }
            status("error", "took too long to answer", 0); return
        } catch {
            if Task.isCancelled { return }
            status("error", error.localizedDescription, 0); return
        }
        guard !Task.isCancelled else { return }
        let raws = uniquePostings(received) { $0.id }
        var accepted: [Job] = []
        let applicationMinutes = applyMinutes(ats)
        var rejectionBatch: [String: Int] = [:]
        defer { mergeRejectionCounts(rejectionBatch) }
        // Checking postings is processor work: do a company's postings on all cores at once, then add them in order.
        let judged = onAllCores(raws.count) { i in evaluate(raws[i], company: name, saved: true, sc: sc, settings: st, isBoard: false) }
        for (r, (j0, why)) in zip(raws, judged) {
            if Task.isCancelled { addBatch(accepted); return }
            guard var j = j0 else {
                if let group = scanRejectionGroup(why) { rejectionBatch[group, default: 0] += 1 }
                noteLeftOut(r, name, ats, why)
                continue
            }
            j.source = ats; j.applyVia = ats; j.applyMins = applicationMinutes
            accepted.append(j)
        }
        let n = accepted.count
        addBatch(accepted)
        status(n > 0 ? "ok" : "nomatch", n > 0 ? "\(n) matching job(s)" : "no matching jobs right now", n)
    }

    private func noteBoardIssue(_ name: String, _ reason: String) {
        lock.withLock { boardIssues[name] = reason }
    }

    private func checkBoard(_ spec: SourceSpec, sc: ScanContext, st: Settings, saved: Set<String>, add: @escaping @Sendable (Job) -> Void) async {
        update { $0.current = "Job board: " + spec.name }
        let received: [BoardJob]
        do {
            received = try await withTimeout(75) { [self] in
                try await readSource(spec, sc, st, onIncomplete: { [self] reason in
                    noteBoardIssue(spec.name, "partial: " + reason)
                })
            }
        } catch {
            if !Task.isCancelled { noteBoardIssue(spec.name, boardFailureReason(error)) }
            return
        }
        guard !Task.isCancelled else { return }
        let items = uniquePostings(received) { $0.raw.id }
        let observedIDs = Set(items.lazy.map { $0.raw.id })
        lock.withLock { observedBoardIDs.formUnion(observedIDs) }
        // Evaluate first (cheap), then trace the survivors to the employer's own page (one page load each).
        var keep: [Job] = []
        keep.reserveCapacity(items.count)
        var rejectionBatch: [String: Int] = [:]
        defer { mergeRejectionCounts(rejectionBatch) }
        let judged = onAllCores(items.count) { i in
            evaluate(items[i].raw, company: items[i].company, saved: saved.contains(items[i].company.lowercased()), sc: sc, settings: st, isBoard: true)
        }
        for (it, (j0, why)) in zip(items, judged) {
            if Task.isCancelled { return }
            guard var j = j0 else {
                if let group = scanRejectionGroup(why) { rejectionBatch[group, default: 0] += 1 }
                noteLeftOut(it.raw, it.company, spec.name, why)
                continue
            }
            j.lastRetrieved = it.retrievedAt
            keep.append(j)
        }
        // Verify newer matching postings first so a cancelled or slow search
        // spends its available time on the most actionable listings.
        let fixed = prioritizedBoardCandidates(keep)
        await parallel(sc.boardLinkConcurrency, fixed.count) { [self] i in
            if Task.isCancelled { return }
            var j = fixed[i]
            j.source = spec.name
            var verifiedDestination = false
            if spec.isEmployerSite == true {
                j.followUrl = j.url
            } else if let d = await sc.directLinks.resolve(j.url) {
                // A big brand's name on a listing that doesn't go to that brand's own hiring site is a classic scam.
                if let why = unsafeApplicationLink(d.url) ?? impersonation(company: j.company, applyLink: d.url) {
                    countReason("possible scam: " + why)
                    noteBlocked(j, spec.name, "possible scam: " + why)
                    return
                }
                j.followUrl = d.url
                verifiedDestination = true
                if !d.ats.isEmpty { j.applyVia = d.ats; j.applyMins = applyMinutes(d.ats) }
                // Only add the employer when the hiring site really is theirs (not a staffing agency or look-alike).
                if !j.saved, j.scamPts == 0, let board = companyBoardLink(d.url), readers[board.ats] != nil, linkMatchesCompany(d.url, j.company) {
                    noteFound(j, board)
                }
            } else if st.requireDirectLink {
                // Apply has to go straight to the employer, so listings that can't be traced are left out.
                countReason("no direct company link")
                return
            }
            if !verifiedDestination,
               let why = unsafeApplicationLink(j.applyURL) ?? (j.followUrl.isEmpty ? nil : impersonation(company: j.company, applyLink: j.followUrl)) {
                countReason("possible scam: " + why)
                noteBlocked(j, spec.name, "possible scam: " + why)
                return
            }
            guard !Task.isCancelled else { return }
            add(j)
        }
    }

    private func noteFound(_ j: Job, _ board: (ats: String, url: String)) {
        let key = j.company.lowercased()
        lock.withLock {
            var s = found[key] ?? Suggestion(company: j.company, url: board.url, ats: board.ats, jobs: 0, example: j.title)
            s.jobs += 1
            found[key] = s
        }
    }

    private func finish(_ jobs: [Job], sc: ScanContext, st: Settings, scanKey: String, started: Date, companies: Int, boards: Int, stopped: Bool, problemsOnly: Bool) {
        // Cache source priority and posting dates once, rather than looking them up
        // during every comparison in the duplicate-preference sort.
        let priorities = jobs.map { (direct: readers[$0.source] != nil, saved: $0.saved, date: $0.posted ?? .distantPast) }
        func prefers(_ i: Int, _ j: Int) -> Bool {
            let a = priorities[i], b = priorities[j]
            if a.direct != b.direct { return a.direct }
            if a.saved != b.saved { return a.saved }
            if a.date != b.date { return a.date > b.date }
            return jobs[i].id < jobs[j].id
        }
        let sorted = jobs.count < 2 || (1..<jobs.count).allSatisfy { !prefers($0, $0 - 1) }
            ? Array(jobs.indices) : jobs.indices.sorted(by: prefers)
        lock.lock(); let suggestions = Array(found.values).sorted { $0.jobs > $1.jobs }; var filtered = counts; var leftOut = left; let rejected = rejectedResults; let issues = boardIssues; let observed = observedBoardIDs; lock.unlock()
        var added: [String] = []
        var final: [Job] = []
        var newCount = 0
        store.write { cs, state, results in
            var dedup = Set<String>()
            dedup.reserveCapacity(sorted.count * 2)
            var listedNow = Set<String>()
            listedNow.reserveCapacity(sorted.count)
            final.reserveCapacity(sorted.count)
            for position in sorted {
                var j = jobs[position]
                let idKey = "id:" + j.id
                if dedup.contains(idKey) { continue }
                let key = j.searchIdentityKey
                if dedup.contains(key) { continue }
                let priorSeen = state.seen[j.id]
                let priorListed = state.firstListed[key]
                if undatedPostingOutsideWindow(j, previouslySeen: priorSeen, previouslyListed: priorListed, cutoff: sc.cutoff, identityKey: key) {
                    filtered["too old", default: 0] += 1
                    continue
                }
                if let t = priorSeen {
                    j.firstSeen = t
                } else {
                    // An undated posting already known by its direct application
                    // identity must not become a new alert merely because its feed ID changed.
                    j.isNew = !(j.posted == nil && key.hasPrefix("direct:") && priorListed != nil)
                    j.firstSeen = started
                    state.seen[j.id] = started
                }
                // A stale discarded copy must not block another eligible posting.
                dedup.insert(key); dedup.insert(idKey)
                listedNow.insert(key)
                // The same job at the same company, even when reposted under a new listing: when did it first show up?
                let first = min(min(state.firstListed[key] ?? started, state.firstListed[j.listingKey] ?? started),
                                min(j.firstSeen ?? started, min(j.posted ?? started, started)))
                state.firstListed[key] = first
                j.listedSince = first
                rate(&j, direct: priorities[position].direct, weights: st)   // Only score eligible, unique listings once age is known.
                j.lastRetrieved = min(j.lastRetrieved ?? started, started)
                final.append(j)
            }
            // Forget jobs that haven't been listed for a long while.
            state.firstListed = state.firstListed.filter { listedNow.contains($0.key) || started.timeIntervalSince($0.value) < 180 * 86400 }
            let recoverBoards = !stopped && !problemsOnly && state.lastSearchKey == scanKey
            if stopped || problemsOnly || (recoverBoards && !issues.isEmpty) {
                // Never restore a result rejected in this scan, including when the visible
                // Left out list reached its display cap. Recheck stored snippets as well.
                var retained: [Job] = []
                for job in results where cachedJobMatchesSearch(job, sc: sc, settings: st) {
                    if !rejected.isEmpty && rejected.contains(resultSafetyKey(company: job.company, title: job.title)) { continue }
                    if !stopped && !problemsOnly && !canRecoverBoardJob(job, issues: issues, observed: observed, now: started, cutoff: sc.cutoff) { continue }
                    if let why = cachedResultIssue(job, now: started) {
                        let group = why.hasPrefix("closed") ? "closed or expired" : "possible scams"
                        filtered[group, default: 0] += 1
                        if leftOut.count < 300 {
                            leftOut.append(LeftOut(title: job.title, company: job.company, url: job.applyURL,
                                                  source: job.source, reason: why))
                        }
                    } else {
                        var cached = job
                        if !stopped && !problemsOnly && !cached.note.contains(cachedBoardNote) {
                            cached.note = [cached.note, cachedBoardNote].filter { !$0.isEmpty }.joined(separator: ". ")
                        }
                        retained.append(cached)
                    }
                }
                final = mergePartialResults(final, previous: retained, rejected: rejected)
            }
            final = rankedSearchResults(final)
            newCount = final.reduce(into: 0) { if $1.isNew { $0 += 1 } }
            results = final
            state.lastScan = started
            if !stopped && !problemsOnly { state.lastSearchKey = scanKey }
            if !problemsOnly { state.searches += 1 }
            // Real employers found on job boards (their own hiring site, clean listings) join your companies.
            if st.autoAddCompanies {
                var have = Set<String>()
                if suggestions.contains(where: { $0.jobs >= st.autoAddMinJobs }) {
                    have.reserveCapacity(cs.count * 2 + state.removed.count)
                    have.formUnion(state.removed)
                    for company in cs {
                        have.insert(company.name.lowercased())
                        have.insert(normURL(company.url))
                    }
                }
                for s in suggestions where s.jobs >= st.autoAddMinJobs && !have.contains(s.company.lowercased()) && !have.contains(normURL(s.url)) {
                    var c = Company(id: slug(s.company) + "-auto", name: s.company, group: "Found automatically", url: s.url, enabled: true, origin: "auto")
                    c.ats = s.ats; c.atsUrl = s.url
                    cs.append(c); added.append(s.company)
                    have.insert(s.company.lowercased()); have.insert(normURL(s.url))
                }
                state.suggestions = []
            } else if !suggestions.isEmpty || !stopped {
                state.suggestions = suggestions
            }
            // Lifetime counts for achievements.
            state.bump(Counter.jobsFound, by: final.count)
            state.bump(Counter.newJobs, by: newCount)
            state.bump(Counter.scamsAvoided, by: filtered["possible scams"] ?? 0)
            state.bump(Counter.autoAdded, by: added.count)
            if final.count >= 100 { state.bump(Counter.bigSearch) }
            if !stopped && !problemsOnly && Date().timeIntervalSince(started) < 120 { state.bump(Counter.fastSearch) }
            if stopped { state.bump(Counter.stopped) }
            if !problemsOnly {
                let cal = Calendar.current
                let c = cal.dateComponents([.year, .month, .day, .hour], from: started)
                let day = (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
                if state.counters[Counter.lastSearchDay] != day { state.counters[Counter.lastSearchDay] = day; state.bump(Counter.searchDays) }
                if (c.hour ?? 12) < 8 { state.bump(Counter.earlySearch) }
                if (c.hour ?? 12) >= 22 { state.bump(Counter.lateSearch) }
                if cal.isDateInWeekend(started) { state.bump(Counter.weekendSearch) }
            }
            _ = achievements(&state)
        }
        store.persist()
        let finished = Date()
        store.addHistory(HistoryEntry(id: ISO8601DateFormatter().string(from: started), started: started, finished: finished, companies: companies,
                                      boards: boards, found: final.count, new: newCount, filtered: filtered, days: st.days, types: st.categories.count,
                                      stopped: stopped, jobs: final, leftOut: leftOut))
        let parts = ["possible scams", "closed or expired", "too old", "outside selected location or work arrangement", "outside the US", "no pay listed", "below minimum pay", "outside selected job types", "no link to the company's own application", "excluded by advanced filters"]
            .compactMap { k in filtered[k].map { "\($0) \(k)" } }
        let issueSummary = issues.keys.sorted().prefix(4).map { name in name + " (" + (issues[name] ?? "") + ")" }.joined(separator: ", ")
        let additionalIssues = issues.count > 4 ? " + \(issues.count - 4) more" : ""
        let secs = Int(finished.timeIntervalSince(started))
        let minutes = secs / 60 > 0 ? "\(secs / 60) min " : ""
        var message = stopped ? "Stopped — \(final.count) jobs so far" : "Done in \(minutes)\(secs % 60) sec — \(final.count) jobs (\(newCount) new)"
        if !stopped {
            if !parts.isEmpty { message += " · left out: " + parts.joined(separator: ", ") }
            if !added.isEmpty { message += " · added \(added.count) new compan\(added.count == 1 ? "y" : "ies")" }
            if !issues.isEmpty { message += " · board coverage incomplete: " + issueSummary + additionalIssues }
        }
        update {
            $0.running = false
            $0.finished = finished
            $0.current = ""
            $0.message = message
        }
        onSearchEnd?(SearchSummary(total: final.count, new: newCount, stopped: stopped, problemsOnly: problemsOnly), added)
        onFinish?(newCount, final.count, final.first(where: \.isNew), added)
    }
}

/// Prefer dated, fresh candidates without removing undated listings.
func prioritizedBoardCandidates(_ jobs: [Job]) -> [Job] {
    guard jobs.count > 1 else { return jobs }
    // Board feeds are often already newest-first. Sort only integer positions
    // when needed, retaining source order for equal or unknown timestamps.
    let dates = jobs.map { $0.posted ?? .distantPast }
    guard dates.indices.dropFirst().contains(where: { dates[$0 - 1] < dates[$0] }) else { return jobs }
    return jobs.indices.sorted { dates[$0] > dates[$1] }.map { jobs[$0] }
}

/// Shared classification for both batched and individual rejections.
func scanRejectionGroup(_ why: String) -> String? {
    let group: String
    if why.hasPrefix("possible scam") { group = "possible scams" }
    else if why.hasPrefix("closed") { group = "closed or expired" }
    else if why == "older than your date range" { group = "too old" }
    else if why == "not open to your state" || why == "hybrid" { group = "outside selected location or work arrangement" }
    else if why == "not open to US residents" { group = "outside the US" }
    else if why == "no pay listed" { group = "no pay listed" }
    else if why == "below your minimum pay" { group = "below minimum pay" }
    else if why == "not one of your job types" { group = "outside selected job types" }
    else if why == "no direct company link" { group = "no link to the company's own application" }
    else if why.hasPrefix("advanced filter:") || ["posting date not stated", "excluded posting phrase", "required posting phrase not found"].contains(why) { group = "excluded by advanced filters" }
    else { return nil }
    return group
}

/// Stable linear-time equivalent of sorting employers by previous search outcome.
func prioritizedEmployers(_ companies: [Company]) -> [Company] {
    var successful: [Company] = [], ordinary: [Company] = [], failed: [Company] = []
    for company in companies {
        if company.lastStatus == "error" { failed.append(company) }
        else if company.lastFound > 0 { successful.append(company) }
        else { ordinary.append(company) }
    }
    successful.reserveCapacity(companies.count)
    successful.append(contentsOf: ordinary)
    successful.append(contentsOf: failed)
    return successful
}

/// Automatic discoveries can be paused reversibly. Manual company records are retained.
@discardableResult
func quarantineAutomaticCompanies(_ companies: inout [Company], now: Date) -> Int {
    var count = 0
    for index in companies.indices where companies[index].origin == "auto" && companies[index].enabled {
        let company = companies[index]
        let destination = company.atsUrl.isEmpty ? company.url : company.atsUrl
        let mismatch = knownEmployer(named: company.name) == nil ? nil :
            impersonation(company: company.name, applyLink: destination)
        guard let reason = unsafeApplicationLink(destination) ?? mismatch else { continue }
        companies[index].enabled = false
        companies[index].lastStatus = "error"
        companies[index].lastNote = "Paused for review: " + reason + ". Check the employer's careers site and correct this link before enabling."
        companies[index].lastFound = 0
        companies[index].lastCheck = now
        count += 1
    }
    return count
}

/// Used for old copies only. A newly evaluated, eligible copy remains available.
func resultSafetyKey(company: String, title: String) -> String {
    company.trimmed.lowercased() + "|" + cleanTitle(title).trimmed.lowercased()
}

func criticalScamWarning(_ reasons: [String]) -> String? {
    reasons.first { $0 == accountCredentialWarning || $0 == privateCodeWarning || $0 == earningsWarning ||
                    $0 == personalFundsWarning || $0 == giftCardCodeWarning || $0 == remoteAccessWarning ||
                    $0 == checkOverpaymentWarning }
}

/// Reject concealed or unusable destinations before displaying an application link.
func unsafeApplicationLink(_ link: String) -> String? {
    guard let url = URL(string: link), url.scheme?.lowercased() == "https",
          let host = url.host, !host.isEmpty else { return "missing or non-HTTPS application link" }
    guard url.user == nil, url.password == nil else { return "application link conceals its destination with an @ sign" }
    guard url.port == nil || url.port == 443 else { return "application link uses an unusual port" }
    return applicationHostWarning(url)
}

/// Stored snippets cannot replace a full recheck, but must not revive known warning signs.
func cachedResultIssue(_ job: Job, now: Date) -> String? {
    if let deadline = job.closes, deadline < now { return "closed: application deadline has passed" }
    let closed = closedReason(job.snippet)
    if !closed.isEmpty { return "closed: " + closed }
    if let why = unsafeApplicationLink(job.applyURL) { return "possible scam: " + why }
    if !job.followUrl.isEmpty || readers[job.source] != nil,
       let why = impersonation(company: job.company, applyLink: job.applyURL) {
        return "possible scam: " + why
    }
    let score = scamScore(title: job.title, desc: job.snippet, company: job.company,
                          pay: job.pay, category: job.category)
    if let why = criticalScamWarning(score.why) { return "possible scam: " + why }
    return nil
}

/// Limit negative caching for readers that use bounded keyword queries.
/// The daily rotation must take effect immediately when the UTC day changes.
func canReuseEmployerNoMatch(_ company: Company, now: Date) -> Bool {
    guard company.lastStatus == "nomatch", let checked = company.lastCheck else { return false }
    let age = now.timeIntervalSince(checked)
    guard age >= 0 else { return false }
    let keywordBased = ["Workday", "SmartRecruiters", "Oracle", "Eightfold", "Careers page"].contains(company.ats)
    if keywordBased {
        guard floor(checked.timeIntervalSince1970 / 86400) == floor(now.timeIntervalSince1970 / 86400) else { return false }
        return age < 3600
    }
    return age < 6 * 3600
}

/// A known direct requisition can retain its age when a feed changes IDs.
/// Do not apply title-only history to different jobs sharing a generic title.
func undatedPostingOutsideWindow(_ job: Job, previouslySeen: Date?, previouslyListed: Date?, cutoff: Date?, identityKey: String? = nil) -> Bool {
    guard job.posted == nil, let cutoff else { return false }
    if let previouslySeen, previouslySeen < cutoff { return true }
    if let previouslyListed, previouslyListed < cutoff, (identityKey ?? job.searchIdentityKey).hasPrefix("direct:") { return true }
    return false
}

/// Recheck a cached result against current settings, even when a search is
/// stopped early. Do not resurrect jobs from disabled sources or old filters.
func cachedJobMatchesSearch(_ job: Job, sc: ScanContext, settings st: Settings) -> Bool {
    guard st.workModes.contains(job.workMode), jobMatchesSearchState(job, settings: st),
          sc.wantTitle(job.title), sc.recent(job.posted ?? job.firstSeen) else { return false }
    // Cached snippets cannot establish full-description phrase matches safely.
    if !sc.requiredPosting.isEmpty || sc.excludedPosting != nil { return false }
    if sc.requirePostingDate && job.posted == nil { return false }
    let direct = readers[job.source] != nil
    if direct {
        guard st.useSaved else { return false }
    } else {
        guard st.useFeeds, !st.disabledBoards.contains(job.source) else { return false }
        if st.requireDirectLink && job.followUrl.isEmpty { return false }
    }
    if st.requirePay && job.pay.isEmpty { return false }
    if belowMinimumPay(job.pay, minimum: st.minPayHourly) { return false }
    return sc.advancedFilters.reason(job) == nil
}

/// Immutable search-wide filter sets; shared by every posting evaluation.
struct AdvancedSearchFilters: Sendable {
    let types: Set<String>
    let benefits: Set<String>
    let schedules: Set<String>
    let entryLevel: Bool
    let equipment: Bool
    let noInPerson: Bool

    init(_ settings: Settings) {
        types = Set(settings.searchEmploymentTypes)
        benefits = Set(settings.searchRequiredBenefits)
        schedules = Set(settings.searchSchedules)
        entryLevel = settings.searchEntryLevelOnly
        equipment = settings.searchEquipmentProvided
        noInPerson = settings.searchNoInPerson
    }

    func employmentReason(_ type: String) -> String? {
        if !types.isEmpty && !types.contains(type.isEmpty ? "Not stated" : type) {
            return "advanced filter: employment type"
        }
        return nil
    }

    func reason(_ job: Job) -> String? {
        if let reason = employmentReason(job.jobType) { return reason }
        if !benefits.isEmpty && !benefits.allSatisfy({ job.reqs.benefits.contains($0) }) {
            return "advanced filter: required benefits not stated"
        }
        if !schedules.isEmpty && schedules.isDisjoint(with: job.reqs.schedule) {
            return "advanced filter: selected schedule not stated"
        }
        if entryLevel && !job.reqs.experience.contains(where: { $0 == "Entry level" || $0 == "No experience needed" }) {
            return "advanced filter: entry-level or no-experience wording not stated"
        }
        if equipment && !job.reqs.setup.contains("Equipment provided") {
            return "advanced filter: employer-provided equipment not stated"
        }
        if noInPerson && job.workMode == .remote && job.note.contains("Some in-person time") {
            return "advanced filter: in-person attendance"
        }
        return nil
    }
}

/// These filters use normalized fields derived from the available full posting.
func additionalSearchFilterReason(_ job: Job, settings: Settings) -> String? {
    AdvancedSearchFilters(settings).reason(job)
}

let cachedBoardNote = "Previously retrieved — source search incomplete; confirm availability"

/// Preserve only recently retrieved, unobserved listings from temporarily
/// incomplete sources, and never extend the expiry on subsequent failures.
func canRecoverBoardJob(_ job: Job, issues: [String: String], observed: Set<String>, now: Date, cutoff: Date?) -> Bool {
    guard let issue = issues[job.source], !observed.contains(job.id),
          let retrieved = job.lastRetrieved else { return false }
    let reason = issue.replacingOccurrences(of: "partial: ", with: "").components(separatedBy: " [").first ?? ""
    guard ["timed out", "rate limited", "server unavailable", "connection or response error", "search time limit reached", "unexpected response"].contains(reason) else { return false }
    let age = now.timeIntervalSince(retrieved)
    guard age >= 0, age <= 86400 else { return false }
    if let cutoff, let date = job.posted ?? job.firstSeen, date < cutoff { return false }
    return cachedResultIssue(job, now: now) == nil
}

/// Rank after combining live and retained results, with a stable tie-breaker.
func rankedSearchResults(_ jobs: [Job]) -> [Job] {
    guard jobs.count > 1 else { return jobs }
    let order = Dictionary(uniqueKeysWithValues: Categories.all.enumerated().map { ($1, $0) })
    // Compute expensive keys once per job, not on every sort comparison.
    let keys = jobs.map { job in
        (cached: job.note.contains(cachedBoardNote), stars: job.stars,
         category: order[job.category] ?? 99, date: job.posted ?? job.firstSeen ?? .distantPast)
    }
    func precedes(_ i: Int, _ j: Int) -> Bool {
        let a = keys[i], b = keys[j]
        if a.cached != b.cached { return !a.cached }
        if a.stars != b.stars { return a.stars > b.stars }
        if a.category != b.category { return a.category < b.category }
        if a.date != b.date { return a.date > b.date }
        return jobs[i].id < jobs[j].id
    }
    // Preserve the existing array buffer if a retained or refreshed list is already ranked.
    if (1..<jobs.count).allSatisfy({ !precedes($0, $0 - 1) }) { return jobs }
    return jobs.indices.sorted(by: precedes).map { jobs[$0] }
}

/// Keep old results after a partial search, without reviving a duplicate of a fresh listing.
func mergePartialResults(_ fresh: [Job], previous: [Job], rejected: Set<String> = []) -> [Job] {
    // A complete scan has no old listings to recover; avoid parsing every fresh application URL.
    guard !previous.isEmpty else { return fresh }
    var final = fresh
    final.reserveCapacity(fresh.count + previous.count)
    var ids = Set(fresh.map(\.id))
    var keys = Set(fresh.map { $0.searchIdentityKey })
    for var j in previous {
        // Skip known duplicates and blocked listings before parsing application URLs.
        guard !ids.contains(j.id) else { continue }
        guard rejected.isEmpty || !rejected.contains(resultSafetyKey(company: j.company, title: j.title)) else { continue }
        let k = j.searchIdentityKey
        guard !keys.contains(k) else { continue }
        ids.insert(j.id); keys.insert(k)
        j.isNew = false
        final.append(j)
    }
    return final
}

public struct TimeoutError: Error {}

/// Runs `op`, giving up after `seconds`.
public func withTimeout<T: Sendable>(_ seconds: Double, _ op: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { g in
        g.addTask { try await op() }
        g.addTask { try await Task.sleep(nanoseconds: UInt64(seconds * 1e9)); throw TimeoutError() }
        let r = try await g.next()!
        g.cancelAll()
        return r
    }
}

/// The settings that decide which jobs a search keeps. When they change, every company is checked again.
func searchKey(_ s: Settings) -> String {
    func packed(_ values: [String]) -> String {
        values.map { "\($0.utf8.count):\($0)" }.joined(separator: "|")
    }
    let filters = [AppInfo.version, s.workModes.map(\.rawValue).sorted().joined(separator: ","), s.categories.sorted().joined(separator: ","), "\(s.days)", s.searchStates.sorted().joined(separator: ","), s.homeState, "\(s.includeSenior)", "\(s.requirePay)", "\(s.minPayHourly)",
                   packed(s.extraKeywords), packed(s.excludeWords), packed(s.trustCompanies.sorted()), s.scamLevel, "\(s.requireDirectLink)"]
    // Only credential availability is recorded; never persist API keys here.
    let sources = ["\(s.useSaved)", "\(s.useFeeds)", "\(s.useCatalog)", s.disabledBoards.sorted().joined(separator: ","),
                   "\(!s.usajobsKey.isEmpty && !s.usajobsEmail.isEmpty)", "\(!s.adzunaId.isEmpty && !s.adzunaKey.isEmpty)", "\(!s.joobleKey.isEmpty)"]
    let postingFilters = [s.requiredPostingPhrases, s.excludedPostingPhrases, "\(s.matchAllPostingPhrases)", "\(s.requirePostingDate)",
                          s.searchEmploymentTypes.sorted().joined(separator: ","), s.searchRequiredBenefits.sorted().joined(separator: ","),
                          s.searchSchedules.sorted().joined(separator: ","), "\(s.searchEntryLevelOnly)", "\(s.searchEquipmentProvided)", "\(s.searchNoInPerson)"]
    // Encode phrase strings unambiguously even when users type delimiters.
    let phraseKey = postingFilters.map { "\($0.utf8.count):\($0)" }.joined(separator: "|")
    return packed(filters + sources + [phraseKey])
}


/// `f(0) … f(n-1)` spread over every processor core, results in order. For processor-heavy work like
/// checking postings; small batches just run in place.
public func onAllCores<T>(_ n: Int, _ f: (Int) -> T) -> [T] {
    guard n > 0 else { return [] }
    let cores = ProcessInfo.processInfo.activeProcessorCount
    if n < 24 || cores < 2 { return (0..<n).map(f) }
    // Bound dispatch overhead while retaining enough chunks to balance uneven
    // posting complexity. Each output index is written exactly once.
    let chunks = min(n, cores * 4)
    var out = [T?](repeating: nil, count: n)
    out.withUnsafeMutableBufferPointer { buf in
        let slots = buf
        withoutActuallyEscaping(f) { f in
            DispatchQueue.concurrentPerform(iterations: chunks) { chunk in
                for i in stride(from: chunk, to: n, by: chunks) { slots[i] = f(i) }
            }
        }
    }
    return out.map { $0! }
}

/// Overlapping pages sometimes repeat a complete posting. Hash the small ID
/// first. Only compare full records for collisions, preserving revisions and
/// different employers that share an ID. Keep the original array when unique.
func uniquePostings<T: Hashable>(_ input: [T], id: (T) -> String) -> [T] {
    guard input.count > 1 else { return input }
    var first: [String: Int] = [:]
    first.reserveCapacity(input.count)
    var variants = Set<T>()
    var kept: [T]?
    for (i, item) in input.enumerated() {
        let key = id(item)
        if let prior = first[key] {
            if input[prior] == item || !variants.insert(item).inserted {
                if kept == nil {
                    kept = Array(input.prefix(i))
                    kept?.reserveCapacity(input.count)
                }
                continue
            }
        } else {
            first[key] = i
        }
        kept?.append(item)
    }
    return kept ?? input
}
