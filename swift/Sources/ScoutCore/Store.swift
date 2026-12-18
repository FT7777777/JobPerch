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
    /// What your resume says about you, for match percentages (nil until a resume is added, or re-added after 2.2.2).
    public var resumeProfile: ResumeProfile?
    /// When each job (company + title, so reposts count as the same job) was first listed, for spotting ghost jobs.
    public var firstListed: [String: Date] = [:]
    /// How drained you felt each day you checked in ("2026-12-14" → 1 fresh … 5 drained).
    public var energyLog: [String: Int] = [:]
    /// The search settings of the last finished search, so companies with no matches can be skipped for a few hours.
    public var lastSearchKey = ""
    public var catalogUpdated: Date?
    /// Lifetime counts used by achievements (jobs found, new jobs, companies added…).
    public var counters: [String: Int] = [:]
    /// Companies you starred (lowercased names).
    public var favoriteCompanies: [String] = []
    /// Jobs you saved to apply to later, by job id.
    public var savedJobs: [String: SavedJob] = [:]
    /// After "Reset achievements": only applications from this date and searches above this count count.
    public var achievementsSince: Date?
    public var achievementsSearchBase = 0

    public init() {}
    enum CodingKeys: String, CodingKey {
        case seen, applied, hidden, settings, lastScan, seedVersion, searches, removed, starsVersion, unlocked, quickLinks,
             suggestions, tracker, resumeName, resumeSkills, resumeProfile, firstListed, energyLog, lastSearchKey, catalogUpdated, counters, favoriteCompanies, savedJobs, achievementsSince, achievementsSearchBase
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
        resumeProfile = (try? c.decodeIfPresent(ResumeProfile.self, forKey: .resumeProfile)) ?? nil
        firstListed = dates(.firstListed)
        energyLog = (try? c.decodeIfPresent([String: Int].self, forKey: .energyLog)) ?? nil ?? [:]
        lastSearchKey = (try? c.decodeIfPresent(String.self, forKey: .lastSearchKey)) ?? nil ?? ""
        catalogUpdated = (try? c.decodeIfPresent(GoDate.self, forKey: .catalogUpdated))??.date
        counters = (try? c.decodeIfPresent([String: Int].self, forKey: .counters)) ?? nil ?? [:]
        favoriteCompanies = (try? c.decodeIfPresent([String].self, forKey: .favoriteCompanies)) ?? nil ?? []
        savedJobs = (try? c.decodeIfPresent([String: SavedJob].self, forKey: .savedJobs)) ?? nil ?? [:]
        achievementsSince = (try? c.decodeIfPresent(GoDate.self, forKey: .achievementsSince))??.date
        achievementsSearchBase = (try? c.decodeIfPresent(Int.self, forKey: .achievementsSearchBase)) ?? nil ?? 0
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
        try c.encode(resumeSkills, forKey: .resumeSkills); try c.encodeIfPresent(resumeProfile, forKey: .resumeProfile)
        try c.encode(firstListed.mapValues { GoDate($0) }, forKey: .firstListed); try c.encode(energyLog, forKey: .energyLog); try c.encode(lastSearchKey, forKey: .lastSearchKey); try c.encode(GoDate(catalogUpdated), forKey: .catalogUpdated)
        try c.encode(counters, forKey: .counters)
        try c.encode(favoriteCompanies, forKey: .favoriteCompanies); try c.encode(savedJobs, forKey: .savedJobs)
        try c.encode(GoDate(achievementsSince), forKey: .achievementsSince); try c.encode(achievementsSearchBase, forKey: .achievementsSearchBase)
    }
}

/// A job saved to apply to later.
public struct SavedJob: Codable, Hashable, Sendable, Identifiable {
    public var job: Job
    public var saved: Date
    public var id: String { job.id }
    enum CodingKeys: String, CodingKey { case job, saved }
    public init(job: Job, saved: Date = Date()) { self.job = job; self.saved = saved }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        job = try c.decode(Job.self, forKey: .job)
        saved = (try? c.decodeIfPresent(GoDate.self, forKey: .saved))??.date ?? Date()
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(job, forKey: .job); try c.encode(GoDate(saved), forKey: .saved)
    }
}

extension AppState {
    public func isFavorite(_ company: String) -> Bool { favoriteCompanies.contains(company.trimmingCharacters(in: .whitespaces).lowercased()) }
    /// Starts achievements over: earned badges and counters are cleared, and only new applications and searches count.
    public mutating func resetAchievements(now: Date = Date()) {
        unlocked = [:]; counters = [:]
        achievementsSince = now; achievementsSearchBase = searches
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
        let d = support.appendingPathComponent(AppInfo.dataFolder)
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
        if let d = try? Data(contentsOf: file("companies.json")), let c = try? dec.decode([Company].self, from: d) {
            _companies = c
            savedCompanies = c
        }
        if let d = try? Data(contentsOf: file("state.json")), let s = try? dec.decode(AppState.self, from: d) { _state = s }
        if let d = try? Data(contentsOf: file("results.json")), let r = try? dec.decode([Job].self, from: d) {
            _results = r
            savedResults = r
        }
        Home.set(_state.settings.homeState)
        mergeSeeds()
        if _state.quickLinks.isEmpty { _state.quickLinks = defaultQuickLinks }
        // Drop saved jobs that turn out to be only for people outside the US.
        // Preserve the original array storage if no entries need migration.
        let foreignIndices = _results.indices.filter { i in
            let j = _results[i]
            return foreignOnly(location: j.location + " " + j.title, desc: j.snippet, pay: j.pay)
                || locationCheck(j.location, remoteFlag: true) == nil && !j.location.isEmpty && j.location != "Remote" && reForeignPlace.matches(j.location)
        }
        if !foreignIndices.isEmpty {
            let excluded = Set(foreignIndices)
            _results = _results.enumerated().compactMap { excluded.contains($0.offset) ? nil : $0.element }
        }
        // Fill in details for jobs saved by older versions.
        for i in _results.indices {
            var j = _results[i]
            if j.summary.isEmpty && !j.snippet.isEmpty { j.summary = summaryOf(j.snippet) }
            if j.jobType.isEmpty { j.jobType = jobTypeOf(j.title, j.snippet) }
            if j.applyMins == 0, readers[j.source] != nil { j.applyVia = j.source; j.applyMins = applyMinutes(j.source) }
            // Rated again each time: how long a job has been listed (a ghost-job sign) changes from day to day.
            rate(&j, direct: readers[j.source] != nil, weights: _state.settings)
            if j != _results[i] { _results[i] = j }
        }
        _state.starsVersion = starsVersion
        save()
    }

    // MARK: Backup and restore

    static let backupFiles = ["companies.json", "state.json", "results.json", "history.json", "discovery.json"]

    /// Everything you've saved, as one file: {"wfhScoutBackup": 1, "version": "...", "files": {name: base64}}.
    public func backup() -> Data? {
        guard persist() else { return nil }
        var files: [String: String] = [:]
        for f in Store.backupFiles { if let d = try? Data(contentsOf: file(f)) { files[f] = d.base64EncodedString() } }
        guard ["companies.json", "state.json", "results.json"].allSatisfy({ files[$0] != nil }) else { return nil }
        let obj: [String: Any] = ["wfhScoutBackup": 1, "version": AppInfo.version, "made": ISO8601DateFormatter().string(from: Date()), "files": files]
        return try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
    }

    /// Saves a backup in the data folder's Backups folder (keeps the 5 newest). Used before every update.
    @discardableResult
    public func autoBackup(_ label: String) -> URL? {
        guard let d = backup() else { return nil }
        let folder = dir.appendingPathComponent("Backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let url = folder.appendingPathComponent("\(label) \(stamp).json")
        guard (try? d.write(to: url, options: .atomic)) != nil else { return nil }
        let all = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                return da > db
            }
        for old in all.dropFirst(5) { try? FileManager.default.removeItem(at: old) }
        return url
    }

    public enum RestoreError: Error { case notABackup, unreadable }

    /// Replaces your data with a backup (the current data is kept as a backup file in the data folder first).
    public func restore(_ data: Data) throws {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], (obj["wfhScoutBackup"] as? Int) == 1,
              let files = obj["files"] as? [String: String] else { throw RestoreError.notABackup }
        // Check every file decodes before touching anything.
        var decoded: [String: Data] = [:]
        for (name, b64) in files where Store.backupFiles.contains(name) {
            guard let d = Data(base64Encoded: b64) else { throw RestoreError.unreadable }
            decoded[name] = d
        }
        let decoder = JSONDecoder()
        guard let st = decoded["state.json"],
              let stateObject = try? JSONSerialization.jsonObject(with: st) as? [String: Any],
              !stateObject.isEmpty,
              (try? decoder.decode(AppState.self, from: st)) != nil else { throw RestoreError.unreadable }
        // AppState tolerates older missing fields. Validate important fields
        // when present so damaged backups cannot silently erase those records.
        if let value = stateObject["tracker"] {
            guard value is [String: Any], let data = try? JSONSerialization.data(withJSONObject: value),
                  (try? decoder.decode([String: Tracked].self, from: data)) != nil else { throw RestoreError.unreadable }
        }
        if let value = stateObject["savedJobs"] {
            guard value is [String: Any], let data = try? JSONSerialization.data(withJSONObject: value),
                  (try? decoder.decode([String: SavedJob].self, from: data)) != nil else { throw RestoreError.unreadable }
        }
        if let value = stateObject["settings"], !(value is [String: Any]) { throw RestoreError.unreadable }
        if let data = decoded["companies.json"], (try? decoder.decode([Company].self, from: data)) == nil { throw RestoreError.unreadable }
        if let data = decoded["results.json"], (try? decoder.decode([Job].self, from: data)) == nil { throw RestoreError.unreadable }
        if let data = decoded["history.json"], (try? decoder.decode([HistoryEntry].self, from: data)) == nil { throw RestoreError.unreadable }
        if let data = decoded["discovery.json"], (try? JSONSerialization.jsonObject(with: data)) == nil { throw RestoreError.unreadable }
        guard let safety = backup() else { throw RestoreError.unreadable }
        try safety.write(to: file("before-restore-backup.json"), options: .atomic)
        // Serialize restore against in-flight snapshot writes, using the same
        // lock order as persist. An older snapshot must not overwrite restored data.
        writeLock.lock(); defer { writeLock.unlock() }
        lock.lock(); defer { lock.unlock() }
        // The safety backup is already secured; also roll back any partial
        // writes on a filesystem error before reloading the in-memory state.
        var originals: [String: Data] = [:]
        for name in decoded.keys where FileManager.default.fileExists(atPath: file(name).path) {
            originals[name] = try Data(contentsOf: file(name))
        }
        var written: [String] = []
        do {
            for (name, d) in decoded {
                try d.write(to: file(name), options: .atomic)
                written.append(name)
            }
        } catch {
            for name in written {
                if let original = originals[name] { try? original.write(to: file(name), options: .atomic) }
                else { try? FileManager.default.removeItem(at: file(name)) }
            }
            throw error
        }
        historyLock.lock(); historyCache = nil; historyLock.unlock()
        savedCompanies = nil
        savedResults = nil
        load()
    }

    /// Adds built-in companies you don't have yet (never ones you removed).
    private func mergeSeeds() {
        let seedVersion = 11
        guard _companies.isEmpty || _state.seedVersion < seedVersion else { return }
        var have = Set<String>()
        for c in _companies { have.insert(c.name.lowercased()); have.insert(normURL(c.url)) }
        for k in _state.removed { have.insert(k) }
        for f in ["seed_companies", "seed_more", "seed_v15", "seed_v18", "seed_v20", "seed_v21", "seed_v22", "seed_v24"] {
            guard let u = ResourceFiles.url(f, "json"),
                  let d = try? Data(contentsOf: u), let list = try? JSONDecoder().decode([Company].self, from: d) else { continue }
            for var c in list where !have.contains(c.name.lowercased()) && !have.contains(normURL(c.url)) {
                c.id = slug(c.name); c.enabled = true
                _companies.append(c)
                have.insert(c.name.lowercased())
                have.insert(normURL(c.url))
            }
        }
        _state.seedVersion = seedVersion
    }

    /// Saves now. The caller holds `lock`. (Used while loading; everything else goes through `persist`.)
    public func save() { _ = writeSnapshot(takeSnapshot()) }

    private struct Snapshot { let companies: [Company]?; let state: AppState; let results: [Job]? }
    /// The arrays as last saved. Holding them keeps their memory, so "same memory as last time" reliably
    /// means "unchanged" (arrays share memory until something changes them), and an unchanged list isn't rewritten.
    private var savedCompanies: [Company]?
    private var savedResults: [Job]?
    private let writeLock = NSLock()

    /// What to save (the caller holds `lock`). Instant: arrays are shared, not copied.
    private func takeSnapshot() -> Snapshot {
        let cut = Date().addingTimeInterval(-60 * 86400)
        if _state.seen.contains(where: { $0.value < cut }) { _state.seen = _state.seen.filter { $0.value >= cut } }   // forget "seen" entries older than 60 days
        func same<T>(_ a: [T], _ b: [T]) -> Bool {
            a.count == b.count && a.withUnsafeBufferPointer { x in b.withUnsafeBufferPointer { y in x.baseAddress == y.baseAddress } }
        }
        let c = savedCompanies.map { same(_companies, $0) } == true ? nil : _companies
        let r = savedResults.map { same(_results, $0) } == true ? nil : _results
        return Snapshot(companies: c, state: _state, results: r)
    }

    private func writeSnapshot(_ snap: Snapshot) -> Bool {
        let enc = JSONEncoder()
        @discardableResult
        func put<T: Encodable>(_ v: T, _ name: String) -> Bool {
            do {
                let d = try enc.encode(v)
                try d.write(to: file(name), options: .atomic)
                return true
            } catch { return false }
        }
        // The cache records only successfully written arrays, so transient
        // disk failures cannot suppress subsequent attempts.
        var succeeded = true
        if let c = snap.companies {
            if put(c, "companies.json") { savedCompanies = c } else { succeeded = false }
        }
        if !put(snap.state, "state.json") { succeeded = false }
        if let r = snap.results {
            if put(r, "results.json") { savedResults = r } else { succeeded = false }
        }
        return succeeded
    }

    /// Saves now. The data is only locked for the instant it takes to grab a snapshot; turning it into files
    /// happens after, so clicks never wait for a save. Saves happen one at a time, oldest first.
    @discardableResult
    public func persist() -> Bool {
        saveQueue.sync { pending = false }
        return saveUnlocked()
    }

    @discardableResult
    private func saveUnlocked() -> Bool {
        writeLock.lock(); defer { writeLock.unlock() }
        lock.lock(); let snap = takeSnapshot(); lock.unlock()
        return writeSnapshot(snap)
    }

    private let saveQueue = DispatchQueue(label: "wfhscout.save", qos: .utility)
    private var pending = false
    /// Saves in the background a moment later; many quick changes (typing notes, marking jobs) become one write.
    public func persistSoon() {
        saveQueue.async { [self] in
            if pending { return }
            pending = true
            saveQueue.asyncAfter(deadline: .now() + 0.6) { [self] in
                guard pending else { return }
                pending = false
                saveUnlocked()
            }
        }
    }

    // MARK: history

    private var historyCache: [HistoryEntry]?
    private let historyLock = NSLock()
    /// Your last 30 searches (read from disk once, then kept in memory).
    public func history() -> [HistoryEntry] {
        historyLock.lock(); defer { historyLock.unlock() }
        if let h = historyCache { return h }
        var h: [HistoryEntry] = []
        if let d = try? Data(contentsOf: file("history.json")) { h = (try? JSONDecoder().decode([HistoryEntry].self, from: d)) ?? [] }
        historyCache = h
        return h
    }
    public func addHistory(_ e: HistoryEntry) {
        var h = history()
        h.insert(e, at: 0)
        if h.count > 30 { h = Array(h.prefix(30)) }
        historyLock.lock(); historyCache = h; historyLock.unlock()
        if let d = try? JSONEncoder().encode(h) { try? d.write(to: file("history.json"), options: .atomic) }
    }
    public func clearHistory() {
        historyLock.lock(); historyCache = []; historyLock.unlock()
        try? FileManager.default.removeItem(at: file("history.json"))
    }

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

extension Store {
    /// Re-rates saved results (after you change the star weights).
    public func rerateAll() {
        write { _, state, results in
            for i in results.indices { rate(&results[i], direct: readers[results[i].source] != nil, weights: state.settings) }
        }
        persistSoon()
    }
}
