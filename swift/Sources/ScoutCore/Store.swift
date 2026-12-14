import Foundation

/// Everything WFH Scout remembers, saved in ~/Library/Application Support/WFH Scout
/// (the same files the earlier version used).
public struct AppState: Codable, Sendable {
    public var seen: [String: Date] = [:]
    public var applied: [String: Date] = [:]
    public var hidden: [String: Date] = [:]
    public var settings = Settings()
    public var lastScan: Date?
    public var seedVersion = 0
    public var searches = 0
    public var removed: [String] = []
    public var starsVersion = 0
    public var unlocked: [String: Date] = [:]
    public var quickLinks: [QuickLink] = []
    public var suggestions: [Suggestion] = []
    public var tracker: [String: Tracked] = [:]
    public var resumeName = ""
    public var resumeSkills: [String] = []
    public var catalogUpdated: Date?

    public init() {}
    enum CodingKeys: String, CodingKey {
        case seen, applied, hidden, settings, lastScan, seedVersion, searches, removed, starsVersion, unlocked, quickLinks,
             suggestions, tracker, resumeName, resumeSkills, catalogUpdated
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func dates(_ k: CodingKeys) -> [String: Date] {
            ((try? c.decodeIfPresent([String: GoDate].self, forKey: k)) ?? nil)?.compactMapValues { $0.date } ?? [:]
        }
        seen = dates(.seen); applied = dates(.applied); hidden = dates(.hidden); unlocked = dates(.unlocked)
        settings = (try? c.decodeIfPresent(Settings.self, forKey: .settings)) ?? nil ?? Settings()
        lastScan = (try? c.decodeIfPresent(GoDate.self, forKey: .lastScan))??.date
        seedVersion = (try? c.decodeIfPresent(Int.self, forKey: .seedVersion)) ?? nil ?? 0
        searches = (try? c.decodeIfPresent(Int.self, forKey: .searches)) ?? nil ?? 0
        removed = (try? c.decodeIfPresent([String].self, forKey: .removed)) ?? nil ?? []
        starsVersion = (try? c.decodeIfPresent(Int.self, forKey: .starsVersion)) ?? nil ?? 0
        quickLinks = (try? c.decodeIfPresent([QuickLink].self, forKey: .quickLinks)) ?? nil ?? []
        suggestions = (try? c.decodeIfPresent([Suggestion].self, forKey: .suggestions)) ?? nil ?? []
        tracker = (try? c.decodeIfPresent([String: Tracked].self, forKey: .tracker)) ?? nil ?? [:]
        resumeName = (try? c.decodeIfPresent(String.self, forKey: .resumeName)) ?? nil ?? ""
        resumeSkills = (try? c.decodeIfPresent([String].self, forKey: .resumeSkills)) ?? nil ?? []
        catalogUpdated = (try? c.decodeIfPresent(GoDate.self, forKey: .catalogUpdated))??.date
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(seen.mapValues { GoDate($0) }, forKey: .seen)
        try c.encode(applied.mapValues { GoDate($0) }, forKey: .applied)
        try c.encode(hidden.mapValues { GoDate($0) }, forKey: .hidden)
        try c.encode(unlocked.mapValues { GoDate($0) }, forKey: .unlocked)
        try c.encode(settings, forKey: .settings); try c.encode(GoDate(lastScan), forKey: .lastScan)
        try c.encode(seedVersion, forKey: .seedVersion); try c.encode(searches, forKey: .searches)
        try c.encode(removed, forKey: .removed); try c.encode(starsVersion, forKey: .starsVersion)
        try c.encode(quickLinks, forKey: .quickLinks); try c.encode(suggestions, forKey: .suggestions)
        try c.encode(tracker, forKey: .tracker); try c.encode(resumeName, forKey: .resumeName)
        try c.encode(resumeSkills, forKey: .resumeSkills); try c.encode(GoDate(catalogUpdated), forKey: .catalogUpdated)
    }
}

/// One finished search, kept in History.
public struct HistoryEntry: Codable, Identifiable, Sendable {
    public var id: String
    public var started: Date
    public var finished: Date
    public var companies: Int
    public var boards: Int
    public var found: Int
    public var new: Int
    public var filtered: [String: Int]
    public var days: Int
    public var types: Int
    public var stopped: Bool
    public var jobs: [Job]
    public var leftOut: [LeftOut]
    enum CodingKeys: String, CodingKey { case id, started, finished, companies, boards, found, new, filtered, days, types, stopped, jobs, leftOut }
    public init(id: String, started: Date, finished: Date, companies: Int, boards: Int, found: Int, new: Int, filtered: [String: Int],
                days: Int, types: Int, stopped: Bool, jobs: [Job], leftOut: [LeftOut]) {
        self.id = id; self.started = started; self.finished = finished; self.companies = companies; self.boards = boards
        self.found = found; self.new = new; self.filtered = filtered; self.days = days; self.types = types
        self.stopped = stopped; self.jobs = jobs; self.leftOut = leftOut
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        started = try c.decodeIfPresent(GoDate.self, forKey: .started)?.date ?? Date()
        finished = try c.decodeIfPresent(GoDate.self, forKey: .finished)?.date ?? started
        companies = try c.decodeIfPresent(Int.self, forKey: .companies) ?? 0
        boards = try c.decodeIfPresent(Int.self, forKey: .boards) ?? 0
        found = try c.decodeIfPresent(Int.self, forKey: .found) ?? 0
        new = try c.decodeIfPresent(Int.self, forKey: .new) ?? 0
        filtered = try c.decodeIfPresent([String: Int].self, forKey: .filtered) ?? [:]
        days = try c.decodeIfPresent(Int.self, forKey: .days) ?? 3
        types = try c.decodeIfPresent(Int.self, forKey: .types) ?? 0
        stopped = try c.decodeIfPresent(Bool.self, forKey: .stopped) ?? false
        jobs = try c.decodeIfPresent([Job].self, forKey: .jobs) ?? []
        leftOut = try c.decodeIfPresent([LeftOut].self, forKey: .leftOut) ?? []
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(GoDate(started), forKey: .started); try c.encode(GoDate(finished), forKey: .finished)
        try c.encode(companies, forKey: .companies); try c.encode(boards, forKey: .boards); try c.encode(found, forKey: .found)
        try c.encode(new, forKey: .new); try c.encode(filtered, forKey: .filtered); try c.encode(days, forKey: .days)
        try c.encode(types, forKey: .types); try c.encode(stopped, forKey: .stopped); try c.encode(jobs, forKey: .jobs)
        try c.encode(leftOut, forKey: .leftOut)
    }
}

/// A listing dropped as a likely scam or closed, kept so you can double-check it.
public struct LeftOut: Codable, Hashable, Sendable {
    public var title: String
    public var company: String
    public var url: String
    public var source: String
    public var reason: String
}

public final class Store: @unchecked Sendable {
    public let dir: URL
    private let lock = NSLock()
    private var _companies: [Company] = []
    private var _state = AppState()
    private var _results: [Job] = []

    public init(dir: URL = Store.defaultDir()) {
        self.dir = dir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let cache = dir.appendingPathComponent("cache")
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        Net.cacheDir = cache
        load()
    }

    public static func defaultDir() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let d = support.appendingPathComponent("WFH Scout")
        let old = support.appendingPathComponent("Remote Job Finder")
        if !FileManager.default.fileExists(atPath: d.path), FileManager.default.fileExists(atPath: old.path) {
            try? FileManager.default.moveItem(at: old, to: d)
        }
        return d
    }

    // MARK: thread-safe access

    public func read<R>(_ f: (_ companies: [Company], _ state: AppState, _ results: [Job]) -> R) -> R {
        lock.lock(); defer { lock.unlock() }
        return f(_companies, _state, _results)
    }
    public func write<R>(_ f: (_ companies: inout [Company], _ state: inout AppState, _ results: inout [Job]) -> R) -> R {
        lock.lock(); defer { lock.unlock() }
        return f(&_companies, &_state, &_results)
    }
    public var companies: [Company] { read { c, _, _ in c } }
    public var state: AppState { read { _, s, _ in s } }
    public var results: [Job] { read { _, _, r in r } }
    public var settings: Settings { read { _, s, _ in s.settings } }

    // MARK: files

    private func file(_ name: String) -> URL { dir.appendingPathComponent(name) }

    private func load() {
        let dec = JSONDecoder()
        if let d = try? Data(contentsOf: file("companies.json")), let c = try? dec.decode([Company].self, from: d) { _companies = c }
        if let d = try? Data(contentsOf: file("state.json")), let s = try? dec.decode(AppState.self, from: d) { _state = s }
        if let d = try? Data(contentsOf: file("results.json")), let r = try? dec.decode([Job].self, from: d) { _results = r }
        Home.set(_state.settings.homeState)
        mergeSeeds()
        if _state.quickLinks.isEmpty { _state.quickLinks = defaultQuickLinks }
        // Fill in details for jobs saved by older versions.
        for i in _results.indices {
            var j = _results[i]
            if j.summary.isEmpty && !j.snippet.isEmpty { j.summary = summaryOf(j.snippet) }
            if j.jobType.isEmpty { j.jobType = jobTypeOf(j.title, j.snippet) }
            if j.applyMins == 0, readers[j.source] != nil { j.applyVia = j.source; j.applyMins = applyMinutes(j.source) }
            if j.stars == 0 || _state.starsVersion < starsVersion { rate(&j, direct: readers[j.source] != nil, weights: _state.settings) }
            _results[i] = j
        }
        _state.starsVersion = starsVersion
        save()
    }

    /// Adds built-in companies you don't have yet (never ones you removed).
    private func mergeSeeds() {
        let seedVersion = 5
        guard _companies.isEmpty || _state.seedVersion < seedVersion else { return }
        var have = Set<String>()
        for c in _companies { have.insert(c.name.lowercased()); have.insert(normURL(c.url)) }
        for k in _state.removed { have.insert(k) }
        for f in ["seed_companies", "seed_more", "seed_v15", "seed_v18"] {
            guard let u = Bundle.module.url(forResource: f, withExtension: "json", subdirectory: "Resources"),
                  let d = try? Data(contentsOf: u), let list = try? JSONDecoder().decode([Company].self, from: d) else { continue }
            for var c in list where !have.contains(c.name.lowercased()) && !have.contains(normURL(c.url)) {
                c.id = slug(c.name); c.enabled = true
                _companies.append(c)
                have.insert(c.name.lowercased())
            }
        }
        _state.seedVersion = seedVersion
    }

    public func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let cut = Date().addingTimeInterval(-60 * 86400)
        _state.seen = _state.seen.filter { $0.value >= cut }   // forget "seen" entries older than 60 days
        func put<T: Encodable>(_ v: T, _ name: String) {
            if let d = try? enc.encode(v) { try? d.write(to: file(name), options: .atomic) }
        }
        put(_companies, "companies.json"); put(_state, "state.json"); put(_results, "results.json")
    }

    /// Saves under the lock (use after `write`).
    public func persist() { lock.lock(); defer { lock.unlock() }; save() }

    // MARK: history

    public func history() -> [HistoryEntry] {
        guard let d = try? Data(contentsOf: file("history.json")) else { return [] }
        return (try? JSONDecoder().decode([HistoryEntry].self, from: d)) ?? []
    }
    public func addHistory(_ e: HistoryEntry) {
        var h = history()
        h.insert(e, at: 0)
        if h.count > 30 { h = Array(h.prefix(30)) }
        if let d = try? JSONEncoder().encode(h) { try? d.write(to: file("history.json"), options: .atomic) }
    }
    public func clearHistory() { try? FileManager.default.removeItem(at: file("history.json")) }

    public func log(_ s: String) {
        let line = "\(Date())  \(s)\n"
        if let h = try? FileHandle(forWritingTo: file("log.txt")) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        else { try? line.write(to: file("log.txt"), atomically: true, encoding: .utf8) }
    }
}

public let defaultQuickLinks: [QuickLink] = [
    QuickLink(name: "LinkedIn: remote jobs", url: "https://www.linkedin.com/jobs/search/?keywords=remote&f_WT=2&geoId=103644278&f_TPR=r259200"),
    QuickLink(name: "Indeed: remote call center", url: "https://www.indeed.com/jobs?q=call+center&l=Remote&fromage=3"),
    QuickLink(name: "Indeed: remote customer service", url: "https://www.indeed.com/jobs?q=customer+service&l=Remote&fromage=3"),
    QuickLink(name: "Indeed: remote data entry", url: "https://www.indeed.com/jobs?q=data+entry&l=Remote&fromage=3"),
    QuickLink(name: "ZipRecruiter: remote", url: "https://www.ziprecruiter.com/jobs-search?search=customer+service&location=Remote+%28USA%29&days=3"),
]

// MARK: - Achievements

public struct Achievement: Identifiable, Sendable {
    public let id: String, icon: String, name: String, desc: String
    public let goal: Int, have: Int
    public let unlocked: Date?
}

public struct Stats: Sendable {
    public init() {}
    public var today = 0, week = 0, total = 0, streak = 0, bestDay = 0, searches = 0, types = 0, interviews = 0, topRated = 0
}

public func computeStats(_ st: AppState, now: Date = Date()) -> Stats {
    var s = Stats(); s.searches = st.searches
    let cal = Calendar.current
    let today = cal.startOfDay(for: now)
    let monday = cal.date(byAdding: .day, value: -((cal.component(.weekday, from: today) + 5) % 7), to: today)!
    var perDay: [Date: Int] = [:]
    var types = Set<String>()
    for t in st.tracker.values {
        s.total += 1
        perDay[cal.startOfDay(for: t.applied), default: 0] += 1
        if t.applied >= today { s.today += 1 }
        if t.applied >= monday { s.week += 1 }
        if !t.job.category.isEmpty { types.insert(t.job.category) }
        if t.status == "Interview" || t.status == "Offer" { s.interviews += 1 }
        if t.job.stars >= 5 { s.topRated += 1 }
    }
    s.types = types.count
    s.bestDay = perDay.values.max() ?? 0
    var day = today
    if perDay[day] == nil { day = cal.date(byAdding: .day, value: -1, to: day)! }
    while perDay[day] != nil { s.streak += 1; day = cal.date(byAdding: .day, value: -1, to: day)! }
    return s
}

private let achievementDefs: [(id: String, icon: String, name: String, desc: String, goal: Int, have: (Stats) -> Int)] = [
    ("search1", "magnifyingglass", "First Scout", "Run your first search", 1, { $0.searches }),
    ("search10", "safari", "Regular Scout", "Run 10 searches", 10, { $0.searches }),
    ("search50", "antenna.radiowaves.left.and.right", "Dedicated Scout", "Run 50 searches", 50, { $0.searches }),
    ("search100", "mountain.2", "Master Scout", "Run 100 searches", 100, { $0.searches }),
    ("app1", "paperplane", "Shot Taken", "Apply to your first job", 1, { $0.total }),
    ("app5", "hand.raised", "High Five", "Apply to 5 jobs", 5, { $0.total }),
    ("app10", "10.circle", "Ten Down", "Apply to 10 jobs", 10, { $0.total }),
    ("app25", "target", "Quarter Century", "Apply to 25 jobs", 25, { $0.total }),
    ("app50", "medal", "Half Hundred", "Apply to 50 jobs", 50, { $0.total }),
    ("app100", "trophy", "Century Club", "Apply to 100 jobs", 100, { $0.total }),
    ("day5", "bolt", "Power Hour", "Apply to 5 jobs in one day", 5, { $0.bestDay }),
    ("day10", "flame", "On Fire", "Apply to 10 jobs in one day", 10, { $0.bestDay }),
    ("streak3", "calendar", "On a Roll", "Apply on 3 days in a row", 3, { $0.streak }),
    ("streak7", "calendar.badge.checkmark", "Week Warrior", "Apply on 7 days in a row", 7, { $0.streak }),
    ("types3", "rainbow", "Explorer", "Apply in 3 different job types", 3, { $0.types }),
    ("star5", "star", "Aim High", "Apply to a job rated 5 stars or more", 1, { $0.topRated }),
    ("interview1", "mic", "Got the Call", "Mark an application as Interview", 1, { $0.interviews }),
]

/// Every badge with progress; newly earned ones are recorded in `state.unlocked` and returned in `fresh`.
public func achievements(_ state: inout AppState, now: Date = Date()) -> (all: [Achievement], fresh: [Achievement]) {
    let st = computeStats(state, now: now)
    var all: [Achievement] = [], fresh: [Achievement] = []
    for d in achievementDefs {
        let have = min(d.have(st), d.goal)
        var when = state.unlocked[d.id]
        var isNew = false
        if when == nil && have >= d.goal { when = now; state.unlocked[d.id] = now; isNew = true }
        let a = Achievement(id: d.id, icon: d.icon, name: d.name, desc: d.desc, goal: d.goal, have: have, unlocked: when)
        if isNew { fresh.append(a) }
        all.append(a)
    }
    return (all.sorted { ($0.unlocked != nil) && ($1.unlocked == nil) }, fresh)
}

extension Store {
    /// Re-rates saved results (after you change the star weights).
    public func rerateAll() {
        write { _, state, results in
            for i in results.indices { rate(&results[i], direct: readers[results[i].source] != nil, weights: state.settings) }
        }
        persist()
    }
}
