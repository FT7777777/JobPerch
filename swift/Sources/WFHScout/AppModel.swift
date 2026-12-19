import SwiftUI
import ScoutCore
import UserNotifications
import UniformTypeIdentifiers

/// Connects the search engine to the windows. Everything the interface shows comes from here.
@MainActor
@Observable
final class AppModel {
    let store: Store
    let scanner: ScoutCore.Scanner
    let updater: Updater

    var companies: [Company] = []
    var state = AppState()
    var results: [Job] = []
    var progress = ScanProgress()
    /// Remembers the last filtered and sorted job list, so it's only rebuilt when something it depends on changes.
    @ObservationIgnored let listCache = ListCache()
    /// Each job's searchable text, kept until the results change (see `searchText`).
    @ObservationIgnored var scopeIndex: JobScopeIndex?
    /// Each job's info line, kept until your data or settings change (see `facts`).
    @ObservationIgnored var factsCache: (key: Int, map: [String: [JobFact]]) = (-1, [:])
    /// Goes up whenever a setting changes.
    @ObservationIgnored var settingsRev = 0
    /// Goes up every time saved data is reloaded (so cached views know to refresh).
    @ObservationIgnored var reloads = 0
    /// The page showing in the window.
    static let rememberTabKey = "JobPerch.rememberSidebarTab"
    private static let lastTabKey = "JobPerch.lastSidebarTab"
    var page: SidebarItem = .jobs {
        didSet {
            guard !UITest.on, oldValue.sidebarParent != page.sidebarParent else { return }
            UserDefaults.standard.set(page.sidebarParent.key, forKey: Self.lastTabKey)
        }
    }
    /// What's typed on Check a Job, kept while you visit other pages.
    var checkText = ""
    var checkLink = ""
    var checkCompany = ""
    /// Shows the file picker for a resume (from any page or menu).
    var pickingResume = false
    /// A file is being dragged over the window.
    var resumeDropTarget = false
    /// File types a resume can be.
    static let resumeTypes: [UTType] = [.pdf, .rtf, .rtfd, .plainText, .html,
                                        UTType(filenameExtension: "docx") ?? .data, UTType(filenameExtension: "doc") ?? .data, UTType(filenameExtension: "odt") ?? .data]
    static func isResumeFile(_ u: URL) -> Bool { ["pdf", "docx", "doc", "rtf", "rtfd", "txt", "text", "md", "html", "htm", "odt"].contains(u.pathExtension.lowercased()) }

    /// Reads a resume file and keeps its skills (the file itself stays where it is, on your Mac).
    func importResume(_ u: URL) {
        let scoped = u.startAccessingSecurityScopedResource()
        defer { if scoped { u.stopAccessingSecurityScopedResource() } }
        let text = resumeText(u).trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 40 else {
            show("Couldn't read the words in \(u.lastPathComponent). If it's a scan or photo, save it from Word or Google Docs as a PDF and try again")
            return
        }
        let profile = resumeProfile(text)
        store.write { _, s, _ in s.resumeName = u.lastPathComponent; s.resumeSkills = profile.skills; s.resumeProfile = profile; s.counters[Counter.resume] = 1 }
        store.persist(); reload()
        // A ready-made alert for jobs that fit you well (once; edit or delete it on Saved).
        if !settings.alerts.contains(where: { $0.minMatch > 0 }) {
            var a = JobAlert(name: "Strong matches for me")
            a.minMatch = 75
            var x = settings; x.alerts.append(a); settings = x
        }
        resumeFit = ResumeFitRef()
    }

    /// Shows what JobPerch learned from the resume, with the job types to search.
    var resumeFit: ResumeFitRef?

    /// How well a job fits your resume, or nil without one.
    func match(_ j: Job) -> MatchResult? {
        guard let p = state.resumeProfile else { return nil }
        freshenCaches()
        if let m = matchCache[j.id] { return m }
        if matcher == nil { matcher = ResumeMatcher(p) }
        guard let m = matcher?.match(j) else { return nil }
        matchCache[j.id] = m
        return m
    }

    // MARK: per-job caches (speed)
    // Scoring a job (resume match, verified employer, pick score) is fairly costly and lists ask for it
    // again and again, so each is worked out once and kept until the data changes.
    @ObservationIgnored private var cacheRev = -1
    @ObservationIgnored private var matcher: ResumeMatcher?
    @ObservationIgnored private var matchCache: [String: MatchResult] = [:]
    @ObservationIgnored private var verifiedCache: [String: String?] = [:]
    @ObservationIgnored private var pickCache: [String: Double] = [:]
    private func freshenCaches() {
        guard cacheRev != reloads else { return }
        cacheRev = reloads
        matcher = nil
        matchCache.removeAll(keepingCapacity: true); verifiedCache.removeAll(keepingCapacity: true); pickCache.removeAll(keepingCapacity: true)
    }

    /// Why the employer is verified, or nil (cached).
    func verified(_ j: Job) -> String? {
        freshenCaches()
        if let v = verifiedCache[j.id] { return v }
        let v = verification(j)
        verifiedCache[j.id] = v
        return v
    }

    /// Today's plan: as many of the best jobs as you have left for today's goal (5 without a goal),
    /// only quick applications if you checked in tired, never likely ghost jobs.
    func todaysPlan(_ jobs: [Job]) -> (jobs: [Job], tired: Bool) {
        let tired = (todayEnergy ?? 0) >= 4 || settings.lowEnergy
        let goal = settings.dailyGoal
        let left = goal > 0 ? max(0, goal - stats.today) : 5
        let applied = state.applied, tracker = state.tracker, hidden = state.hidden
        let now = Date()
        let picks = bestJobs(jobs, limit: left, include: { job in
            applied[job.id] == nil && tracker[job.id] == nil && hidden[job.id] == nil
                && dailyPickEligible(job, quickOnly: tired, now: now)
        }, score: { pickScore($0) })
        return (picks, tired)
    }

    @ObservationIgnored private var suggestionJobs: [Job] = []
    @ObservationIgnored private var suggestionIndex = JobSuggestionIndex(jobs: [])

    func jobSuggestions(_ query: String) -> (companies: [String], titles: [String]) {
        // Structured queries use the filter examples, never a raw label completion.
        guard !query.contains(":"), !query.contains("|"),
              query.trimmingCharacters(in: .whitespaces).count >= 2 else { return ([], []) }
        let current = results
        if !(current.isEmpty && suggestionJobs.isEmpty) && !sameStorage(current, suggestionJobs) {
            suggestionIndex = JobSuggestionIndex(jobs: current)
            suggestionJobs = current
        }
        return suggestionIndex.matches(query)
    }

    /// Jobs to go through in Apply mode, started from another page (the Jobs page picks it up).
    var planRequest: [Job]?

    /// How good a pick a job is for you today (cached): stars, freshness, verified, competition, favorite, resume match.
    func pickScore(_ j: Job) -> Double {
        freshenCaches()
        if let x = pickCache[j.id] { return x }
        let x = dailyPickScore(j, verified: verified(j) != nil, favorite: isFavorite(j.company),
                               match: match(j)?.percent, resumeSkills: state.resumeSkills)
        pickCache[j.id] = x
        return x
    }

    /// Adds job types to the search, sorts by best match and searches.
    func searchResumeTypes(_ types: [String]) {
        var x = settings
        for t in types where !x.categories.contains(t) { x.categories.append(t) }
        x.sortBy = "match"
        settings = x
        page = .jobs
        if !searching { search() }
    }

    func removeResume() {
        store.write { _, s, _ in s.resumeName = ""; s.resumeSkills = []; s.resumeProfile = nil }
        store.persist(); reload()
        show("Resume removed")
    }

    /// Text read from the link's page, checked along with what's typed.
    var checkPageText = ""
    /// Read the link's page as soon as Check a Job opens (set when a job is sent there).
    var checkReadPageNext = false

    /// Opens Check a Job filled in with a job from the list, and reads its page.
    func checkForScams(_ j: Job) {
        checkText = [j.title, j.company, j.location, j.pay, j.summary.isEmpty ? j.snippet : j.summary]
            .filter { !$0.isEmpty }.joined(separator: "\n")
        checkCompany = j.company
        checkLink = j.applyURL
        checkPageText = ""
        checkReadPageNext = true
        page = .check
    }
    /// Set only when they actually change, so the job list doesn't redraw on every progress tick.
    var searching = false
    var hasStatus = false
    var live: [Job] = []
    var history: [HistoryEntry] = []
    var achievements: [Achievement] = []
    var stats = Stats()
    var toast: String?
    var celebrate: Achievement?
    /// New achievements waiting to slide in, one at a time, and how many more were earned than shown.
    var achievementPopups: [Achievement] = []
    var extraPopups = 0
    var viewingHistory: HistoryEntry?
    var update = UpdateInfo()

    var settings: ScoutSettings {
        get { state.settings }
        set { saveSettings(newValue) }
    }

    private var autoTimer: Timer?

    /// The running model, so the app can save everything when it quits.
    nonisolated(unsafe) static weak var current: AppModel?

    init() {
        store = UITest.on ? Store(dir: UITest.dir) : Store()   // the build's window check never touches your data
        scanner = ScoutCore.Scanner(store: store)
        updater = Updater()
        // Progress can change hundreds of times a second; the window refreshes at most ~6 times a second.
        scanner.onChange = { [weak self] in Task { @MainActor in self?.progressChanged() } }
        if !UITest.on { UNUserNotificationCenter.current().delegate = SearchNotificationPresenter.shared }
        scanner.onSearchEnd = { [weak self] summary, added in
            Task { @MainActor in
                guard let self else { return }
                self.searchFinished(summary: summary, added: added)
                let cache = self.store.dir.appendingPathComponent("cache")
                Task.detached(priority: .utility) { Net.pruneCache(in: cache) }
            }
        }
        reload()
        if !UITest.on {
            let defaults = UserDefaults.standard
            let restore = defaults.object(forKey: Self.rememberTabKey) as? Bool ?? true
            let last = restore ? defaults.string(forKey: Self.lastTabKey) : nil
            page = SidebarItem.launchPage(last: last, fallback: state.settings.startPage)
            defaults.set(page.sidebarParent.key, forKey: Self.lastTabKey)
        }
        // Start with a fresh view unless you chose to remember it.
        if !state.settings.rememberView && state.settings.viewIsCustom { var x = state.settings; x.resetView(); saveSettings(x) }
        AppModel.current = self
        if !UITest.on { Task { await startup() } }
    }

    // MARK: loading

    /// What the industry and pay lookups were last built from. Arrays share memory until changed,
    /// so the same memory means nothing changed.
    @ObservationIgnored private var lastCompanies: [Company] = []
    @ObservationIgnored private var lastResults: [Job] = []
    private func sameStorage<T>(_ a: [T], _ b: [T]) -> Bool {
        a.count == b.count && (a.isEmpty || a.withUnsafeBufferPointer { x in b.withUnsafeBufferPointer { y in x.baseAddress == y.baseAddress } })
    }

    /// Prints how long each part of `reload` takes (for the benchmark).
    @ObservationIgnored var reloadTimings = false

    func reload() {
        var mark = Date()
        func lap(_ what: String) {
            guard reloadTimings else { return }
            print(String(format: "bench: reload part: %@ %.1f ms", what, Date().timeIntervalSince(mark) * 1000)); mark = Date()
        }
        let (c, s, r) = store.read { ($0, $1, $2) }
        if !sameStorage(companies, c) { companies = c }
        state = s
        if !sameStorage(results, r) { results = r }
        lap("read and publish")
        // Only when the companies or jobs changed (most reloads are a click that changes neither).
        if !sameStorage(c, lastCompanies) {
            var ind: [String: String] = [:]
            for co in c { ind[co.name.lowercased()] = industryOf(co.group) }
            industryByCompany = ind
            lastCompanies = c
        }
        if !sameStorage(r, lastResults) {
            var byType: [String: [Double]] = [:]
            for j in r where j.payHourly > 0 { byType[j.category, default: []].append(j.payHourly) }
            typicalPay = byType.filter { $0.value.count >= 5 }.mapValues { v in let s = v.sorted(); return s[s.count / 2] }
            lastResults = r
        }
        lap("industries and typical pay")
        reloads += 1
        scheduleRemindersSoon()
        let updatedFavorites = Set(s.favoriteCompanies)
        if favoriteSet != updatedFavorites { favoriteSet = updatedFavorites }
        updateDockBadge()
        lap("reminders, favorites, dock badge")
        let h = store.history()
        if h.count != history.count || h.first?.id != history.first?.id { history = h }
        lap("history")
        var st = state
        let now = Date()
        let computed = computeStats(st, now: now)
        let a = ScoutCore.achievements(&st, stats: computed, now: now)
        if achievements != a.all { achievements = a.all }
        if stats != computed { stats = computed }
        lap("achievements and stats")
        if !a.fresh.isEmpty {
            store.write { _, s, _ in s.unlocked = st.unlocked }
            store.persistSoon()   // in the background: an unlocked badge shouldn't make the window wait
            state.unlocked = st.unlocked
            play(settings.unlockSound)
            if settings.notify && settings.notifyAchievements && NSApp?.isActive == false {
                notify(title: a.fresh.count == 1 ? "Achievement unlocked: \(a.fresh[0].name)" : "\(a.fresh.count) achievements unlocked",
                       body: a.fresh.count == 1 ? a.fresh[0].desc : a.fresh.prefix(3).map(\.name).joined(separator: ", "))
            }
            if settings.showCelebrations {
                // Completing a category (or Hall of Fame) gets the big celebration; every other badge slides in as a popup.
                if let big = a.fresh.first(where: { $0.id == overallBadgeID }) ?? a.fresh.first(where: { isCompletionBadge($0.id) }) { celebrate = big }
                let small = a.fresh.filter { !isCompletionBadge($0.id) }.sorted { $0.tier > $1.tier }
                // One or two show one at a time; more than that show as a single popup that names the best one,
                // so a burst of badges doesn't cover the window for a minute.
                let shown = small.count <= 2 ? small.count : 1
                withAnimation(.spring(duration: 0.4)) { achievementPopups.append(contentsOf: small.prefix(shown)) }
                extraPopups += small.count - shown
            }
        }
    }

    /// Reminders are rescheduled a moment after changes settle, not on every click.
    @ObservationIgnored private var reminderTask: Task<Void, Never>?
    private func scheduleRemindersSoon() {
        reminderTask?.cancel()
        reminderTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self, !Task.isCancelled else { return }
            self.scheduleGoalReminder()
            self.scheduleWeeklyReport()
        }
    }

    @ObservationIgnored private var pullScheduled = false
    private func progressChanged() {
        if !scanner.progress.running { pullProgress(); return }
        guard !pullScheduled else { return }
        pullScheduled = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 160_000_000)
            pullScheduled = false
            pullProgress()
        }
    }

    private func pullProgress() {
        let next = scanner.progress
        // Keep the waiting screen in place until the completion callback reloads the final snapshot.
        if searching && !next.running { return }
        if progress != next { progress = next }
        if searching != next.running { searching = next.running }
        let st = next.running || !next.message.isEmpty
        if hasStatus != st { hasStatus = st }
        // The scanner's completion callback reloads persisted data once.
        // Progress notifications only publish progress, not the entire store.
    }

    private func startup() async {
        // Update first (it may restart the app), then the shared list, then a search if results are old.
        if let v = UserDefaults.standard.string(forKey: "justUpdatedTo") {
            UserDefaults.standard.removeObject(forKey: "justUpdatedTo")
            if v == AppInfo.version { show("Updated to JobPerch \(v) ✓") }
        }
        lastUpdateCheck = Date()
        checkingUpdates = true
        update = await updater.check()
        checkingUpdates = false
        if settings.autoUpdate && update.available {
            await installUpdate()   // on success the app reopens as the new version; on failure startup carries on
        }
        let added = await Catalog.refresh(store)
        if !added.isEmpty { reload(); show("Added \(added.count) companies from the shared list") }
        let cacheDirectory = store.dir.appendingPathComponent("cache")
        Task.detached(priority: .utility) {
            Net.pruneCache(in: cacheDirectory)
        }
        startAutoSearchTimer()
        maybeAutoSearch()
        if settings.notify { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    // MARK: searching

    private var awake: NSObjectProtocol?

    func search(problemsOnly: Bool = false) {
        guard !installing else { show("Wait for the update to finish before searching."); return }
        viewingHistory = nil
        if !searching && scanner.start(problemsOnly: problemsOnly) {
            searching = true
            if settings.keepAwake && awake == nil {
                awake = ProcessInfo.processInfo.beginActivity(options: [.idleSystemSleepDisabled, .userInitiated], reason: "Searching for jobs")
            }
            pullProgress()
        }
    }
    func stop() { scanner.stop() }

    private func startAutoSearchTimer() {
        autoTimer?.invalidate()
        autoTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.periodicUpdateCheck()
                self?.maybeAutoSearch()
                if let self { _ = await Catalog.refresh(self.store) }
            }
        }
    }

    private func maybeAutoSearch() {
        let h = settings.openSearchHours
        guard h > 0, !searching else { return }
        if settings.skipAutoOnLowPower && ProcessInfo.processInfo.isLowPowerModeEnabled { return }
        let last = state.lastScan ?? .distantPast
        if Date().timeIntervalSince(last) >= Double(h) * 3600 { search() }
    }

    private func searchFinished(summary: SearchSummary?, added: [String]) {
        if let a = awake { ProcessInfo.processInfo.endActivity(a); awake = nil }
        reload()
        searching = false
        pullProgress()
        guard let summary else { return }
        if settings.searchDoneSound { play(settings.searchSound) }
        let alerts = matchingAlertSummary()
        var details: [String] = []
        if !alerts.isEmpty { details.append(alerts) }
        if !added.isEmpty { details.append("Added \(added.count) companies") }
        if !details.isEmpty { show(details.joined(separator: " · ")) }
        if settings.notify && !UITest.on {
            let top = qualifyingNewJobs(results, settings: settings).max { $0.stars < $1.stars }
            if let job = top { details.append("\(job.title) — \(job.company)") }
            if settings.notifySearchDone || top != nil || !alerts.isEmpty {
                let request = summary.request(sound: settings.notifySound && (!NSApp.isActive || !settings.searchDoneSound),
                                              detail: details.joined(separator: "\n"))
                UNUserNotificationCenter.current().add(request)
            }
        }
        // Look for new employers and job boards in the background (at most once a day).
        let st = store
        Task.detached(priority: .utility) {
            let r = await Discovery.run(st, log: { st.log($0) })
            if !r.companies.isEmpty || !r.boards.isEmpty {
                await MainActor.run {
                    self.reload()
                    var parts: [String] = []
                    if !r.companies.isEmpty { parts.append("\(r.companies.count) new compan\(r.companies.count == 1 ? "y" : "ies")") }
                    if !r.boards.isEmpty { parts.append("\(r.boards.count) new job board\(r.boards.count == 1 ? "" : "s")") }
                    self.show("Found " + parts.joined(separator: " and ") + " on its own")
                }
            }
        }
    }

    // MARK: settings

    func saveSettings(_ s: ScoutSettings) {
        let old = state.settings
        guard s != old else { return }
        state.settings = s
        settingsRev += 1
        store.write { _, st, _ in st.settings = s }
        store.persistSoon()   // sliders and toggles can change many times a second
        Home.set(s.homeState)
        let weightsChanged = [old.weightCompany, old.weightPay, old.weightDegree, old.weightReal, old.weightFit] != [s.weightCompany, s.weightPay, s.weightDegree, s.weightReal, s.weightFit]
        if weightsChanged { store.rerateAll(); results = store.results; reloads += 1 }
        if old.openSearchHours != s.openSearchHours { startAutoSearchTimer() }
        if old.dockBadge != s.dockBadge { updateDockBadge() }
        if old.dailySearchTime != s.dailySearchTime { MorningSearch.set(s.dailySearchTime) }
        if old.notify != s.notify || old.notifySound != s.notifySound || old.dailyGoal != s.dailyGoal
            || old.goalReminder != s.goalReminder || old.goalReminderHour != s.goalReminderHour
            || old.weeklyReport != s.weeklyReport {
            scheduleRemindersSoon()
        }
    }

    func binding<T>(_ kp: WritableKeyPath<ScoutSettings, T>) -> Binding<T> {
        Binding(get: { self.state.settings[keyPath: kp] }, set: { v in var s = self.state.settings; s[keyPath: kp] = v; self.saveSettings(s) })
    }

    // MARK: jobs

    /// Jobs shown on the Jobs page: a saved search from History, jobs found so far, or the latest results.
    var shownJobs: [Job] {
        if let h = viewingHistory { return h.jobs }
        if searching { return [] }
        return results
    }

    func isApplied(_ j: Job) -> Bool { state.applied[j.id] != nil || state.tracker[j.id] != nil }
    func isHidden(_ j: Job) -> Bool { state.hidden[j.id] != nil }

    @ObservationIgnored private var companyApps: (key: Int, map: [String: Tracked]) = (-1, [:])
    /// Your latest application at this company in the last 30 days, if any (to avoid applying to one employer over and over).
    func recentApplication(at company: String) -> Tracked? {
        let tracker = state.tracker
        if companyApps.key != tracker.count {
            var map: [String: Tracked] = [:]
            for t in tracker.values {
                let k = t.job.company.lowercased()
                if let old = map[k], old.applied >= t.applied { continue }
                map[k] = t
            }
            companyApps = (tracker.count, map)
        }
        guard let t = companyApps.map[company.lowercased()], t.applied > Date().addingTimeInterval(-30 * 86400) else { return nil }
        return t
    }

    func markApplied(_ j: Job) {
        // Minutes since you clicked Apply on this job (if it was in the last 3 hours and took at least a minute).
        var mins: Int?
        if let start = applyStarted.removeValue(forKey: j.id) {
            let m = Int((Date().timeIntervalSince(start) / 60).rounded(.up))
            if m >= 1 && m <= 180 { mins = min(m, 120) }
        }
        store.write { _, s, _ in
            s.applied[j.id] = Date()
            if s.tracker[j.id] == nil { var t = Tracked(job: j); t.minutes = mins; s.tracker[j.id] = t }
        }
        store.persistSoon(); reload()
        show(mins.map { "Marked as applied (took \(durationText($0)))" } ?? "Marked as applied — see Applied")
    }

    /// When you clicked Apply on each job, to time applications.
    @ObservationIgnored var applyStarted: [String: Date] = [:]

    /// The last job you clicked Apply on, to ask "Did you apply?" when you come back to JobPerch.
    @ObservationIgnored private var lastApplyClick: (job: Job, at: Date)?
    /// The job the "Did you apply?" banner is asking about.
    var pendingApply: Job?
    /// The job picked with the arrow keys (or the last one clicked), and the jobs with details open.
    var selectedJob: String?
    var expandedJobs: Set<String> = []
    func toggleExpanded(_ id: String) {
        withAnimation(.easeInOut(duration: 0.2)) { if expandedJobs.contains(id) { expandedJobs.remove(id) } else { expandedJobs.insert(id) } }
    }
    /// Apply mode asks for itself (Mark applied & next), so the banner stays away while it's open.
    var applyModeOpen = false

    /// Coming back to JobPerch at least 30 seconds after clicking Apply: ask whether you applied.
    func appBecameActive() {
        guard !applyModeOpen, let c = lastApplyClick, Date().timeIntervalSince(c.at) >= 30, !isApplied(c.job) else { return }
        lastApplyClick = nil
        withAnimation { pendingApply = c.job }
    }

    /// "yes" marks it applied (with the time it took), "later" asks again next time, "skip" forgets it.
    func answerPendingApply(_ answer: String) {
        guard let j = pendingApply else { return }
        withAnimation { pendingApply = nil }
        switch answer {
        case "yes": markApplied(j)
        case "later": lastApplyClick = (j, Date())
        default: applyStarted[j.id] = nil
        }
    }

    /// Sets or corrects how long an application took.
    func setMinutes(_ id: String, _ m: Int?) {
        store.write { _, s, _ in s.tracker[id]?.minutes = m }
        store.persistSoon(); reload()
    }

    /// An answer to a common application question, filled in for this job.
    func answer(_ q: ApplicationQuestion, for j: Job) -> String {
        fillAnswer(q, saved: settings.answers[q.key],
                   AnswerContext(job: j, profile: state.resumeProfile, details: settings.myDetails, typicalHourly: typicalPay[j.category] ?? 0))
    }

    // MARK: offers

    var offerSheet: OfferRef?
    var showOffers = false
    var offers: [Tracked] { state.tracker.values.filter { $0.status == "Offer" }.sorted { offerHourly($0) > offerHourly($1) } }

    func setOffer(_ id: String, pay: String, start: Date?, deadline: Date?) {
        store.write { _, s, _ in
            s.tracker[id]?.offerPay = pay.trimmingCharacters(in: .whitespaces)
            s.tracker[id]?.offerStart = start; s.tracker[id]?.offerDeadline = deadline
            if s.tracker[id]?.status != "Offer" { s.tracker[id]?.status = "Offer"; s.tracker[id]?.updated = Date() }
        }
        store.persistSoon(); reload()
        // A reminder the morning before they need your answer.
        let center = UNUserNotificationCenter.current()
        let rid = "offer-" + id
        center.removePendingNotificationRequests(withIdentifiers: [rid])
        if settings.notify, let d = deadline, let t = state.tracker[id],
           let before = Calendar.current.date(byAdding: .day, value: -1, to: d),
           let fire = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: before), fire > Date() {
            let c = UNMutableNotificationContent()
            c.title = "Offer from \(t.job.company): answer due tomorrow"
            c.body = "Compare your offers in JobPerch (Applied › Compare offers) before you decide."
            if settings.notifySound { c.sound = .default }
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: rid, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
        show("Offer saved" + (deadline == nil ? "" : ". You'll be reminded the day before your answer is due"))
    }

    // MARK: interviews

    /// The application whose interview time is being set.
    var interviewSheet: InterviewRef?
    /// Interviews from an hour ago onward, soonest first.
    var upcomingInterviews: [Tracked] {
        let cut = Date().addingTimeInterval(-3600)
        return state.tracker.values.filter { ($0.interviewAt ?? .distantPast) > cut }.sorted { ($0.interviewAt ?? .distantFuture) < ($1.interviewAt ?? .distantFuture) }
    }

    func setInterview(_ id: String, at: Date, minutes: Int, link: String, addToCalendar: Bool) {
        store.write { _, s, _ in
            s.tracker[id]?.interviewAt = at; s.tracker[id]?.interviewMinutes = minutes
            s.tracker[id]?.interviewLink = link.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.tracker[id]?.status == "Applied" { s.tracker[id]?.status = "Interview"; s.tracker[id]?.updated = Date() }
        }
        store.persistSoon(); reload()
        scheduleInterviewReminder(id)
        if addToCalendar { addInterviewToCalendar(id) } else { show("Interview saved. You'll get a reminder an hour before") }
    }

    /// Opens the interview as a calendar event, which Calendar offers to add.
    func addInterviewToCalendar(_ id: String) {
        guard let t = state.tracker[id], let ics = interviewICS(t) else { return }
        let safe = t.job.company.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Interview with \(safe.isEmpty ? "employer" : safe).ics")
        do { try ics.write(to: url, atomically: true, encoding: .utf8) } catch { show("Couldn't make the calendar file"); return }
        NSWorkspace.shared.open(url)
        show("Opening Calendar: click OK there to add your interview")
    }

    /// A notification an hour before the interview.
    func scheduleInterviewReminder(_ id: String) {
        let center = UNUserNotificationCenter.current()
        let rid = "interview-" + id
        center.removePendingNotificationRequests(withIdentifiers: [rid])
        guard settings.notify, let t = state.tracker[id], let at = t.interviewAt else { return }
        let fire = at.addingTimeInterval(-3600)
        guard fire > Date() else { return }
        let c = UNMutableNotificationContent()
        c.title = "Interview with \(t.job.company) in 1 hour"
        c.body = "\(t.job.title). Check your prep in JobPerch (Applied › Prepare)" + (t.interviewLink.isEmpty ? "." : ", and have the link ready.")
        if settings.notifySound { c.sound = .default }
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        center.add(UNNotificationRequest(identifier: rid, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
    }

    /// Today's energy check-in (1 fresh … 5 drained), if any.
    var todayEnergy: Int? { state.energyLog[dayKey()] }
    func setEnergy(_ level: Int) {
        store.write { _, s, _ in s.energyLog[dayKey()] = level }
        store.persistSoon(); reload()
        show(level >= 4 ? "Thanks for checking in. Go easy on yourself today" : "Energy noted")
    }
    func unmarkApplied(_ j: Job) {
        // Keep what's removed (status, notes, interview and offer details) so it can be put back.
        let applied = state.applied[j.id], tracked = state.tracker[j.id]
        store.write { _, s, _ in s.applied[j.id] = nil; s.tracker[j.id] = nil }
        store.persistSoon(); reload()
        guard applied != nil || tracked != nil else { return }
        show("Removed “\(j.title)” from Applied") { [weak self] in
            guard let self else { return }
            self.store.write { _, s, _ in s.applied[j.id] = applied; s.tracker[j.id] = tracked }
            self.store.persistSoon(); self.reload()
            self.show("“\(j.title)” is back in Applied")
        }
    }
    func hide(_ j: Job) {
        store.write { _, s, _ in s.hidden[j.id] = Date(); s.bump(Counter.hidden) }
        store.persistSoon(); reload()
        show("Hidden “\(j.title)”") { [weak self] in
            guard let self else { return }
            self.store.write { _, s, _ in s.hidden[j.id] = nil }
            self.store.persistSoon(); self.reload()
            self.show("“\(j.title)” is back")
        }
    }
    func updateTracked(_ id: String, status: String? = nil, notes: String? = nil) {
        store.write { _, s, _ in
            if let st = status { s.tracker[id]?.status = st }
            if let n = notes { s.tracker[id]?.notes = n }
            s.tracker[id]?.updated = Date()
        }
        store.persistSoon()
        if let t = store.state.tracker[id] { state.tracker[id] = t }
        if status != nil { reload() }
    }
    func trust(_ company: String) {
        var s = settings
        if !s.trustCompanies.contains(company) { s.trustCompanies.append(company) }
        settings = s
        store.write { _, st, _ in st.bump(Counter.trusted) }; store.persistSoon(); reload()
        show("\(company) marked as reviewed. Critical checks still apply.")
    }

    func updateDockBadge() {
        guard let tile = NSApp?.dockTile else { return }
        guard settings.dockBadge else {
            if tile.badgeLabel != nil { tile.badgeLabel = nil }
            return
        }
        let hidden = state.hidden
        let n = results.reduce(into: 0) { count, job in
            if job.isNew && hidden[job.id] == nil { count += 1 }
        }
        let label = n > 0 ? "\(n)" : nil
        if tile.badgeLabel != label { tile.badgeLabel = label }
    }

    // MARK: saved jobs and favorite companies

    func isSaved(_ j: Job) -> Bool { state.savedJobs[j.id] != nil }
    /// Saved jobs you haven't applied to, saved 4 or more days ago (they may close soon).
    var staleSaved: [SavedJob] {
        state.savedJobs.values.filter { !isApplied($0.job) && Date().timeIntervalSince($0.saved) >= 4 * 86400 }.sorted { $0.saved < $1.saved }
    }
    /// Favorite companies as a set (rebuilt on reload) so checking thousands of jobs is instant.
    var favoriteSet: Set<String> = []
    func isFavorite(_ company: String) -> Bool { !favoriteSet.isEmpty && favoriteSet.contains(company.trimmingCharacters(in: .whitespaces).lowercased()) }

    func toggleSaved(_ j: Job) {
        let was = isSaved(j)
        let before = state.savedJobs[j.id]
        store.write { _, s, _ in if was { s.savedJobs[j.id] = nil } else { s.savedJobs[j.id] = SavedJob(job: j); s.bump(Counter.saved) } }
        store.persistSoon(); reload()
        if was, let before {
            show("Removed from Saved") { [weak self] in
                guard let self else { return }
                self.store.write { _, s, _ in s.savedJobs[j.id] = before }
                self.store.persistSoon(); self.reload()
                self.show("Back in Saved")
            }
        } else {
            show("Saved for later — see Saved")
        }
    }
    /// Report a job as a scam: it's hidden, and the company is never shown again.
    func reportScam(_ j: Job) {
        let name = j.company.trimmingCharacters(in: .whitespaces)
        var x = settings
        if !name.isEmpty && !x.blockedCompanies.contains(where: { $0.lowercased() == name.lowercased() }) { x.blockedCompanies.append(name) }
        x.trustCompanies.removeAll { $0.lowercased() == name.lowercased() }
        settings = x
        store.write { cs, s, _ in
            s.hidden[j.id] = Date(); s.bump(Counter.reported)
            if let i = cs.firstIndex(where: { $0.name.lowercased() == name.lowercased() && $0.origin != "" }) {
                s.removed.append(name.lowercased()); cs.remove(at: i)
            }
        }
        store.persistSoon(); reload()
        show("Reported. You won't see jobs from \(name) again (undo under Settings › Jobs › Never show these companies).")
    }

    func toggleFavorite(_ company: String) {
        let key = company.trimmingCharacters(in: .whitespaces).lowercased()
        guard !key.isEmpty else { return }
        let was = isFavorite(company)
        store.write { _, s, _ in if was { s.favoriteCompanies.removeAll { $0 == key } } else { s.favoriteCompanies.append(key); s.bump(Counter.favorited) } }
        store.persistSoon(); reload()
        show(was ? "\(company) is no longer a favorite" : "\(company) added to favorites")
    }
    func resetAchievements() {
        store.write { _, s, _ in s.resetAchievements() }
        store.persist(); reload()
        show("Achievements reset — a fresh start")
    }

    /// If today's goal isn't met yet, a reminder this evening; once it's met, the reminder is removed.
    func scheduleGoalReminder() {
        let center = UNUserNotificationCenter.current()
        let id = "daily-goal"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let goal = settings.dailyGoal, today = stats.today
        guard settings.notify, settings.goalReminder, goal > 0, today < goal else { return }
        var when = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        when.hour = settings.goalReminderHour; when.minute = 0
        guard let fire = Calendar.current.date(from: when), fire > Date() else { return }
        let c = UNMutableNotificationContent()
        c.title = today == 0 ? "No applications yet today" : "\(goal - today) more to reach today's goal"
        c.body = "You've applied to \(today) of \(goal) today. Open JobPerch to find a few good ones."
        if settings.notifySound { c.sound = .default }
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
    }

    /// Release notes to show in What's new (empty = closed).
    var whatsNew: [ReleaseNotes] = []
    /// After an update: what changed since the version you last used (the last 6 releases the first time).
    func showWhatsNewIfUpdated() {
        let seen = settings.lastSeenVersion
        guard seen != AppInfo.version else { return }
        let all = bundledReleaseNotes()
        let list = seen.isEmpty ? Array(all.filter { !versionIsNewer($0.version, than: AppInfo.version) }.prefix(6))
                                : releasesSince(seen, current: AppInfo.version, in: all)
        if list.isEmpty { markWhatsNewSeen() } else { whatsNew = list }
    }
    func markWhatsNewSeen() { var x = settings; x.lastSeenVersion = AppInfo.version; settings = x }
    /// What's new from the Help menu: the last 10 releases.
    func openWhatsNew() { whatsNew = Array(bundledReleaseNotes().filter { !versionIsNewer($0.version, than: AppInfo.version) }.prefix(10)) }

    /// Shows Job market insights.
    var showInsights = false
    var showTypingTest = false

    /// Job list groups you've folded away (by their names), remembered between launches.
    var collapsedSections: Set<String> = Set((UserDefaults.standard.string(forKey: "collapsedSections") ?? "").split(separator: "\n").map(String.init)) {
        didSet { UserDefaults.standard.set(collapsedSections.sorted().joined(separator: "\n"), forKey: "collapsedSections") }
    }
    func toggleSection(_ title: String) {
        if collapsedSections.contains(title) { collapsedSections.remove(title) } else { collapsedSections.insert(title) }
    }

    // MARK: compare jobs

    /// Jobs picked for side-by-side comparison (up to 3), oldest pick first.
    var compareIDs: [String] = []
    var showCompare = false

    func isComparing(_ j: Job) -> Bool { compareIDs.contains(j.id) }

    func toggleCompare(_ j: Job) {
        if let i = compareIDs.firstIndex(of: j.id) { compareIDs.remove(at: i); return }
        if compareIDs.count >= 3 { compareIDs.removeFirst(); show("You can compare up to 3 jobs: replaced the first one you picked") }
        compareIDs.append(j.id)
        if compareIDs.count == 2 { show("Ready to compare: click Compare at the bottom of the window") }
    }

    /// The picked jobs, found in your current results, Saved or Applied.
    var compareList: [Job] {
        compareIDs.compactMap { id in
            results.first { $0.id == id } ?? state.savedJobs[id]?.job ?? state.tracker[id]?.job
        }
    }

    /// Saves your typing speed; jobs that ask for more are marked (and can be hidden).
    func setTypingSpeed(_ wpm: Int) {
        var s = state.settings; s.myWPM = max(0, wpm); saveSettings(s)
        show("Typing speed saved: \(wpm) WPM")
    }

    /// "45 WPM, 8,000 KPH"
    var mySpeedsText: String {
        var parts: [String] = []
        if settings.myWPM > 0 { parts.append("\(settings.myWPM) WPM") }
        if settings.myKPH > 0 { parts.append("\(kphText(settings.myKPH)) KPH") }
        return parts.joined(separator: ", ")
    }

    /// Saves your 10-key speed; jobs that ask for more are marked (and can be hidden).
    func setTenKeySpeed(_ kph: Int) {
        var s = state.settings; s.myKPH = max(0, kph); saveSettings(s)
        show("10-key speed saved: \(kphText(kph)) KPH")
    }

    func tenKeyJobsCount(upTo kph: Int) -> (total: Int, fits: Int) {
        let needs = results.compactMap { tenKeyNeeded($0.reqs) }
        return (needs.count, needs.filter { $0 <= kph }.count)
    }

    /// Of the jobs in your list that ask for a typing speed, how many you're fast enough for.
    func typingJobsCount(upTo wpm: Int) -> (total: Int, fits: Int) {
        let needs = results.compactMap { typingNeeded($0.reqs) }
        return (needs.count, needs.filter { $0 <= wpm }.count)
    }
    /// Shows the Your week summary.
    var showWeek = false
    /// The last 7 days, next to the 7 before.
    var week: WeekReport { weekReport(state, history: history) }

    /// The "Your week" notification for the coming Sunday at 6 PM (rescheduled with fresh numbers whenever data changes).
    func scheduleWeeklyReport() {
        let center = UNUserNotificationCenter.current()
        let id = "weekly-report"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard settings.notify, settings.weeklyReport else { return }
        var when = DateComponents(); when.weekday = 1; when.hour = 18; when.minute = 0
        let w = week
        let c = UNMutableNotificationContent()
        c.title = "Your week in JobPerch"
        c.body = w.applied == 0 && w.searches == 0 ? "A fresh week starts tomorrow. Open JobPerch to see what's new."
            : w.headline + ". Open JobPerch and click Your week on Applied for the full picture."
        if settings.notifySound { c.sound = .default }
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
    }

    /// Typical (median) hourly pay per job type in the current results, rebuilt on reload.
    var typicalPay: [String: Double] = [:]

    /// Applications waiting for a follow-up.
    var followUps: [Tracked] { state.tracker.values.filter { $0.needsFollowUp() }.sorted { $0.applied < $1.applied } }

    /// Adds one to a lifetime counter (for achievements).
    func tally(_ key: String) {
        store.write { _, s, _ in s.bump(key) }
        store.persistSoon(); reload()
    }

    func tallySearchExport(comparing: Bool) {
        store.write { _, s, _ in s.recordSearchExport(comparing: comparing) }
        store.persistSoon(); reload()
    }

    /// Counts a finished check on Check a Job, once per different message.
    @ObservationIgnored private var checkedKeys = Set<Int>()
    func noteCheck(key: Int, scam: Bool) {
        guard checkedKeys.insert(key).inserted else { return }
        store.write { _, s, _ in s.bump(Counter.jobChecks); if scam { s.bump(Counter.scamsCaught) } }
        store.persistSoon(); reload()
    }

    func markFollowedUp(_ id: String) {
        store.write { _, s, _ in s.tracker[id]?.followedUp = true; s.tracker[id]?.updated = Date() }
        store.persistSoon(); reload(); show("Nice — follow-up noted")
    }
    func snoozeFollowUp(_ id: String, days: Int = 3) {
        store.write { _, s, _ in s.tracker[id]?.followUp = Date().addingTimeInterval(Double(days) * 86400) }
        store.persistSoon(); reload(); show("Reminder moved \(days) days later")
    }

    /// After a search: tell you about new jobs that match your alerts.
    private func matchingAlertSummary() -> String {
        let alerts = settings.alerts.filter(\.enabled)
        guard !alerts.isEmpty else { return "" }
        let hits = AlertMatches(jobs: results.filter(\.isNew), alerts: alerts, excluding: alertExclusions) {
            match($0)?.percent
        }
        var lines: [String] = []
        for a in alerts {
            if let n = hits.fresh[a.id] { lines.append("\(a.name): \(n) new") }
        }
        return lines.joined(separator: " · ")
    }

    private var alertExclusions: Set<String> {
        Set(state.hidden.keys).union(state.applied.keys).union(state.tracker.keys)
    }

    func alertMatches(_ alerts: [JobAlert]) -> AlertMatches {
        AlertMatches(jobs: results, alerts: alerts, excluding: alertExclusions) { match($0)?.percent }
    }

    /// Company shown in the company sheet.
    var companySheet: CompanyRef?

    /// Plays one of the Mac's built-in sounds (or nothing for "off").
    func play(_ name: String) {
        guard name != "off", let snd = NSSound(named: NSSound.Name(name)) else { return }
        snd.volume = Float(settings.soundVolume)
        snd.play()
    }

    func notify(title: String, body: String) {
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body
        if settings.notifySound { c.sound = .default }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    /// Sorting, grouping and filters back to how they start.
    func resetView() {
        var x = settings; x.resetView(); settings = x
        show("Sorting, grouping and filters reset")
    }

    /// Brings back every job you hid.
    func unhideAll() {
        store.write { _, s, _ in s.hidden = [:] }
        store.persistSoon(); reload(); show("Hidden jobs are back")
    }

    /// Clears saved web pages (they're downloaded again when needed).
    func clearCache() {
        if let d = Net.cacheDir { try? FileManager.default.removeItem(at: d); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        show("Cache cleared")
    }

    /// Industry of each company (by lowercased name), refreshed on reload.
    var industryByCompany: [String: String] = [:]

    /// A job's industry: from its company's group, or else guessed from the kind of job.
    func industry(of j: Job) -> String {
        if let i = industryByCompany[j.company.lowercased()], i != "Other" { return i }
        switch j.category {
        case Cat.callCenter, Cat.service, Cat.chat: return "Call centers & outsourcing"
        case Cat.finance, Cat.accounting: return "Banking & finance"
        case Cat.insClaim: return "Insurance"
        case Cat.health, Cat.clinical: return "Healthcare"
        case Cat.it, Cat.tech, Cat.ai: return "Tech & telecom"
        case Cat.education: return "Education"
        case Cat.translation: return "Translation"
        case Cat.realEstate: return "Home, energy & services"
        case Cat.logistics: return "Travel & transportation"
        default: return "Other"
        }
    }

    func appliedDate(_ j: Job) -> Date? { state.tracker[j.id]?.applied ?? state.applied[j.id] }

    /// Opens a link in the browser chosen in Settings (or the default one).
    func open(_ url: String) {
        guard let u = URL(string: url) else { return }
        let ids = ["safari": "com.apple.Safari", "chrome": "com.google.Chrome", "firefox": "org.mozilla.firefox",
                   "edge": "com.microsoft.edgemac", "brave": "com.brave.Browser", "arc": "company.thebrowser.Browser"]
        if let id = ids[settings.openLinksWith], let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            NSWorkspace.shared.open([u], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(u)
        }
    }

    @ObservationIgnored private var applicationWindows: [String: ApplicationBrowserWindow] = [:]
    /// Live windows only. Form contents are never serialized into job records.
    private(set) var openApplicationEntries: [ApplicationWindowEntry] = []
    var openApplicationJobs: [Job] { openApplicationEntries.map(\.job) }

    func hasDefaultApplicationWindow(_ job: Job) -> Bool {
        let id = applicationWindowKey(job, persistent: settings.rememberBrowserSessions)
        return openApplicationEntries.contains { $0.id == id }
    }

    private func applicationWindowKey(_ job: Job, persistent: Bool) -> String {
        (persistent ? "remembered:" : "private:") + job.id
    }

    func resumeApplication(_ id: String) {
        guard let controller = applicationWindows[id] else { return }
        controller.bringForward()
    }

    func closeApplication(_ id: String) {
        applicationWindows[id]?.window?.performClose(nil)
    }

    func returnToJobWorkspace() {
        // Prefer the main workspace or an existing Apply Mode sheet over
        // another application window. The user's page and scroll remain intact.
        if let target = NSApp.windows.first(where: { window in
            window.isVisible && window.canBecomeKey && !window.isMiniaturized &&
            !applicationWindows.values.contains(where: { $0.window === window }) &&
            window.identifier?.rawValue != "WFHbook.ApplicationPopup" &&
            window.styleMask.contains(.resizable)
        }) {
            (target.attachedSheet ?? target).makeKeyAndOrderFront(nil)
        }
    }
    @ObservationIgnored lazy var browserHistory = BrowserHistoryStore(directory: store.dir)
    @ObservationIgnored lazy var browserBookmarks = BrowserBookmarkStore(directory: store.dir)
    @ObservationIgnored lazy var browserApplicationProgress = BrowserApplicationProgressStore(directory: store.dir)

    func clearApplicationBrowserBookmarks() {
        if browserBookmarks.clear() { show("Browser bookmarks cleared") }
        else { show("Could not clear browser bookmarks") }
    }
    var clearingBrowserData = false

    func clearApplicationBrowserHistory() {
        if browserHistory.clear() { show("Application browser history cleared") }
        else { show("Could not clear browser history") }
    }

    func beginBrowserDataRemoval() -> Bool {
        guard !clearingBrowserData else { return false }
        clearingBrowserData = true
        // Website storage is shared by persistent windows. Close them all
        // before deletion so pages cannot recreate removed data mid-operation.
        for controller in Array(applicationWindows.values) { controller.close() }
        applicationWindows.removeAll()
        openApplicationEntries.removeAll()
        return true
    }

    func clearApplicationBrowserData() {
        guard beginBrowserDataRemoval() else { return }
        ApplicationWebSession.clearWebsiteData { [weak self] in
            guard let self else { return }
            self.clearingBrowserData = false
            self.show(self.browserHistory.clear() ? "Browser history and website data cleared" : "Website data cleared; history could not be removed")
        }
    }

    func applyInExternalBrowser(_ job: Job) {
        guard let url = URL(string: job.applyURL), applicationBrowserURLAllowed(url) else {
            show("This application address is not a supported HTTPS link")
            return
        }
        warnAboutRepeatApplication(job)
        if applyStarted[job.id] == nil { applyStarted[job.id] = Date() }
        openApplicationInExternalBrowser(url, job: job)
        if settings.markAppliedOnApply && !isApplied(job) { markApplied(job) }
    }

    func openApplicationInExternalBrowser(_ url: URL, job: Job) {
        guard applicationBrowserURLAllowed(url) else { show("This application address is not a supported HTTPS link"); return }
        if !isApplied(job) && !settings.markAppliedOnApply { lastApplyClick = (job, Date()) }
        open(url.absoluteString)
    }

    func applyPrivately(_ job: Job) {
        guard !installing else { show("Wait for the update to finish before opening applications."); return }
        guard !clearingBrowserData else { show("Browser data is being cleared."); return }
        guard let url = URL(string: job.applyURL), applicationBrowserURLAllowed(url) else {
            show("This application address is not a supported HTTPS link")
            return
        }
        warnAboutRepeatApplication(job)
        if applyStarted[job.id] == nil { applyStarted[job.id] = Date() }
        showApplicationBrowser(job, url: url, persistent: false)
        if settings.markAppliedOnApply && !isApplied(job) { markApplied(job) }
    }

    private func showApplicationBrowser(_ job: Job, url: URL, persistent: Bool) {
        let key = applicationWindowKey(job, persistent: persistent)
        if let existing = applicationWindows[key], !existing.isClosed {
            existing.bringForward()
            return
        }
        let token = UUID()
        let controller = ApplicationBrowserWindow(job: job, url: url, model: self, token: token,
                                                   persistent: persistent) { [weak self] in
            guard let self, self.applicationWindows[key]?.token == token else { return }
            self.applicationWindows.removeValue(forKey: key)
            self.openApplicationEntries.removeAll { $0.id == key }
        }
        applicationWindows[key] = controller
        openApplicationEntries.removeAll { $0.id == key }
        openApplicationEntries.insert(ApplicationWindowEntry(id: key, job: job, persistent: persistent), at: 0)
        controller.bringForward()
    }

    private func warnAboutRepeatApplication(_ j: Job) {
        if !isApplied(j), let prev = sameJobApplied(j, in: Array(state.tracker.values)) {
            show("Heads up: you applied to \(prev.job.title) at \(prev.job.company) " + prev.applied.formatted(.relative(presentation: .named)) + ". This may be the same job")
        }
    }

    /// Apply: opens the employer's page, and marks the job applied if you turned that on.
    func apply(_ j: Job) {
        guard !installing else { show("Wait for the update to finish before opening applications."); return }
        warnAboutRepeatApplication(j)
        if settings.useApplicationBrowser {
            guard !clearingBrowserData else { show("Browser data is being cleared. Try again shortly."); return }
            guard let url = URL(string: j.applyURL), applicationBrowserURLAllowed(url) else {
                show("This application address is not a supported HTTPS link")
                return
            }
            let persistent = settings.rememberBrowserSessions
            if applyStarted[j.id] == nil { applyStarted[j.id] = Date() }
            showApplicationBrowser(j, url: url, persistent: persistent)
        } else {
            applyStarted[j.id] = Date()
            if !settings.markAppliedOnApply && !isApplied(j) { lastApplyClick = (j, Date()) }
            open(j.applyURL)
        }
        if settings.markAppliedOnApply && !isApplied(j) { markApplied(j) }
    }

    // MARK: companies

    func setCompany(_ id: String, _ f: (inout Company) -> Void) {
        store.write { cs, _, _ in if let i = cs.firstIndex(where: { $0.id == id }) { f(&cs[i]) } }
        store.persistSoon(); reload()
    }
    func remove(_ c: Company) {
        store.write { cs, s, _ in
            cs.removeAll { $0.id == c.id }
            s.removed += [c.name.lowercased(), normURL(c.url)]   // stays removed after updates
        }
        store.persistSoon(); reload()
    }
    func restore(_ c: Company) {
        store.write { cs, s, _ in
            if !cs.contains(where: { $0.id == c.id }) { cs.append(c) }
            s.removed.removeAll { $0 == c.name.lowercased() || $0 == normURL(c.url) }
        }
        store.persistSoon(); reload()
    }
    func addCompany(name: String, url: String, group: String = "Added by me") -> Bool {
        let n = name.trimmingCharacters(in: .whitespaces), u = url.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, u.hasPrefix("http") else { return false }
        if companies.contains(where: { normURL($0.url) == normURL(u) || $0.name.lowercased() == n.lowercased() }) { return false }
        store.write { cs, s, _ in
            cs.append(Company(id: slug(n) + "-\(Int(Date().timeIntervalSince1970) % 100000)", name: n, group: group, url: u))
            s.removed.removeAll { $0 == n.lowercased() || $0 == normURL(u) }
            s.bump(Counter.myAdded)
        }
        store.persistSoon(); reload()
        return true
    }

    // MARK: misc

    func show(_ text: String) {
        toast = text
        toastUndo = nil
        Task { try? await Task.sleep(nanoseconds: 3_000_000_000); if toast == text { toast = nil } }
    }

    /// The last thing that can be undone (from the Undo button on the message, or ⌘Z), for about 10 seconds.
    var toastUndo: (() -> Void)?

    /// A message with an Undo button that stays a little longer.
    func show(_ text: String, undo: @escaping () -> Void) {
        toast = text
        toastUndo = undo
        Task {
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if toast == text { toast = nil; toastUndo = nil }
        }
    }

    func undoLast() {
        guard let u = toastUndo else { return }
        toastUndo = nil
        toast = nil
        u()
    }

    private(set) var installing = false
    private(set) var checkingUpdates = false
    var updateBusy: Bool { installing || checkingUpdates }

    func checkForUpdatesManually() async {
        guard !updateBusy else { return }
        checkingUpdates = true
        lastUpdateCheck = Date()
        update = await updater.check()
        checkingUpdates = false
        if update.available { await installUpdate() }
        else if update.latest.isEmpty { show("Couldn't verify the update feed. Check your connection and try again.") }
        else { show("JobPerch is up to date (\(AppInfo.version))") }
    }
    private var lastUpdateCheck = Date()

    func installUpdate() async {
        guard !installing, update.available else { return }
        guard !searching, openApplicationEntries.isEmpty else {
            show("Update ready. Finish your search and close application windows before installing.")
            return
        }
        installing = true; defer { installing = false }
        guard store.persist() else {
            show("Update postponed: JobPerch could not save your data.")
            return
        }
        show("Updating JobPerch to \(update.latest)…")
        let st = store
        if let why = await updater.install(update, log: { st.log($0) }, canReplace: { [weak self] in
            guard let self else { return "app is closing" }
            guard !self.searching, self.openApplicationEntries.isEmpty else { return "finish your search and close application windows before updating" }
            guard self.store.persist(), self.store.autoBackup("Before update to \(self.update.latest)") != nil else {
                return "your data could not be saved and backed up"
            }
            return nil
        }) {
            show("Couldn't update right now: \(why). It'll try again later.")
        }
    }

    /// While the app stays open, look for updates every 6 hours (and install between searches).
    private func periodicUpdateCheck() async {
        guard settings.autoUpdate, !updateBusy, Date().timeIntervalSince(lastUpdateCheck) > 6 * 3600 else { return }
        lastUpdateCheck = Date()
        checkingUpdates = true
        let u = await updater.check()
        checkingUpdates = false
        update = u
        if u.available && !searching { await installUpdate() }
    }
}

struct CachedJobSection { let title: String; let jobs: [Job] }

/// Keeps the last filtered job list and derived display data.
final class ListCache {
    /// For each job shown, how many repeat postings were folded into it.
    var repeats: [String: Int] = [:]
    private var settings: ScoutSettings?
    private var key: [Int] = []
    private var value: [Job] = []
    private var input: [Job]?
    private(set) var companyCount = 0
    private(set) var newCount = 0
    private var cachedSections: [CachedJobSection]?
    func sections(build: () -> [CachedJobSection]) -> [CachedJobSection] {
        if let cachedSections { return cachedSections }
        let sections = build()
        cachedSections = sections
        return sections
    }
    func get(settings s: ScoutSettings, key k: [Int], source: [Job]? = nil, build: () -> [Job]) -> [Job] {
        let sameInput: Bool
        switch (input, source) {
        case (nil, nil): sameInput = true
        case let (a?, b?):
            sameInput = a.count == b.count && (a.isEmpty || a.withUnsafeBufferPointer { x in
                b.withUnsafeBufferPointer { y in x.baseAddress == y.baseAddress }
            })
        default: sameInput = false
        }
        if sameInput, let old = settings, old == s, k == key { return value }
        value = build(); settings = s; key = k; input = source
        cachedSections = nil
        var companies = Set<String>(), newJobs = 0
        for job in value {
            companies.insert(job.company)
            if job.isNew { newJobs += 1 }
        }
        companyCount = companies.count
        newCount = newJobs
        return value
    }
}

struct ResumeFitRef: Identifiable { let id = UUID() }
struct InterviewRef: Identifiable { let id: String }
struct OfferRef: Identifiable { let id: String }
struct CompanyRef: Identifiable { let name: String; var id: String { name } }


/// One job may have a remembered window and a separate private window.
struct ApplicationWindowEntry: Identifiable {
    let id: String
    let job: Job
    let persistent: Bool
}
