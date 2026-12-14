import Foundation

// The saved data uses the same JSON files and field names as the earlier (Go) version of WFH Scout,
// so switching versions keeps your companies, applications, history and settings.

public struct Company: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var group: String
    public var url: String
    public var enabled: Bool
    /// Detected hiring system (filled in automatically).
    public var ats: String = ""
    public var atsUrl: String = ""
    /// Result of the last check: ok | nomatch | error | unsupported
    public var lastStatus: String = ""
    public var lastNote: String = ""
    public var lastFound: Int = 0
    public var lastCheck: Date?
    /// How this company was added: "" (built in or by you), "auto" (found by WFH Scout), "catalog" (shared list).
    public var origin: String = ""

    public init(id: String, name: String, group: String, url: String, enabled: Bool = true, origin: String = "") {
        self.id = id; self.name = name; self.group = group; self.url = url; self.enabled = enabled; self.origin = origin
    }

    enum CodingKeys: String, CodingKey { case id, name, group, url, enabled, ats, atsUrl, lastStatus, lastNote, lastFound, lastCheck, origin }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? slug(name)
        group = try c.decodeIfPresent(String.self, forKey: .group) ?? ""
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        ats = try c.decodeIfPresent(String.self, forKey: .ats) ?? ""
        atsUrl = try c.decodeIfPresent(String.self, forKey: .atsUrl) ?? ""
        lastStatus = try c.decodeIfPresent(String.self, forKey: .lastStatus) ?? ""
        lastNote = try c.decodeIfPresent(String.self, forKey: .lastNote) ?? ""
        lastFound = try c.decodeIfPresent(Int.self, forKey: .lastFound) ?? 0
        lastCheck = try c.decodeIfPresent(GoDate.self, forKey: .lastCheck)?.date
        origin = try c.decodeIfPresent(String.self, forKey: .origin) ?? ""
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name); try c.encode(group, forKey: .group)
        try c.encode(url, forKey: .url); try c.encode(enabled, forKey: .enabled)
        if !ats.isEmpty { try c.encode(ats, forKey: .ats) }
        if !atsUrl.isEmpty { try c.encode(atsUrl, forKey: .atsUrl) }
        if !lastStatus.isEmpty { try c.encode(lastStatus, forKey: .lastStatus) }
        if !lastNote.isEmpty { try c.encode(lastNote, forKey: .lastNote) }
        try c.encode(lastFound, forKey: .lastFound)
        if let d = lastCheck { try c.encode(GoDate(d), forKey: .lastCheck) }
        if !origin.isEmpty { try c.encode(origin, forKey: .origin) }
    }
}

public struct Job: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var company: String
    public var saved = false
    public var source = ""
    public var category = ""
    public var location = ""
    public var scope = ""
    public var pay = ""
    public var degree = ""
    public var note = ""
    public var posted: Date?
    public var url = ""
    public var isNew = false
    /// The job on the company's own careers site (job-board listings are traced back to it).
    public var followUrl = ""
    public var snippet = ""
    public var skills: [String] = []
    public var payHourly: Double = 0
    public var firstSeen: Date?
    public var stars: Double = 0
    public var jobType = ""
    public var applyMins = 0
    public var applyVia = ""
    public var summary = ""
    public var starWhy: [String] = []
    var scamPts = 0

    /// Where Apply should go: always the employer's own page when known.
    public var applyURL: String { followUrl.isEmpty ? url : followUrl }

    public init(id: String, title: String, company: String) { self.id = id; self.title = title; self.company = company }

    enum CodingKeys: String, CodingKey {
        case id, title, company, saved, source, category, location, scope, pay, degree, note, posted, url
        case isNew = "new", followUrl, snippet, skills, payHourly, firstSeen, stars, jobType, applyMins, applyVia, summary, starWhy
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) throws -> String { try c.decodeIfPresent(String.self, forKey: k) ?? "" }
        id = try s(.id); title = try s(.title); company = try s(.company)
        saved = try c.decodeIfPresent(Bool.self, forKey: .saved) ?? false
        source = try s(.source); category = try s(.category); location = try s(.location); scope = try s(.scope)
        pay = try s(.pay); degree = try s(.degree); note = try s(.note); url = try s(.url)
        posted = try c.decodeIfPresent(GoDate.self, forKey: .posted)?.date
        isNew = try c.decodeIfPresent(Bool.self, forKey: .isNew) ?? false
        followUrl = try s(.followUrl); snippet = try s(.snippet)
        skills = try c.decodeIfPresent([String].self, forKey: .skills) ?? []
        payHourly = try c.decodeIfPresent(Double.self, forKey: .payHourly) ?? 0
        firstSeen = try c.decodeIfPresent(GoDate.self, forKey: .firstSeen)?.date
        stars = try c.decodeIfPresent(Double.self, forKey: .stars) ?? 0
        jobType = try s(.jobType)
        applyMins = try c.decodeIfPresent(Int.self, forKey: .applyMins) ?? 0
        applyVia = try s(.applyVia); summary = try s(.summary)
        starWhy = try c.decodeIfPresent([String].self, forKey: .starWhy) ?? []
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(title, forKey: .title); try c.encode(company, forKey: .company)
        try c.encode(saved, forKey: .saved); try c.encode(source, forKey: .source); try c.encode(category, forKey: .category)
        try c.encode(location, forKey: .location); try c.encode(scope, forKey: .scope); try c.encode(pay, forKey: .pay)
        try c.encode(degree, forKey: .degree); try c.encode(note, forKey: .note); try c.encode(url, forKey: .url)
        try c.encode(GoDate(posted), forKey: .posted); try c.encode(isNew, forKey: .isNew)
        try c.encode(followUrl, forKey: .followUrl); try c.encode(snippet, forKey: .snippet); try c.encode(skills, forKey: .skills)
        try c.encode(payHourly, forKey: .payHourly); try c.encode(GoDate(firstSeen), forKey: .firstSeen); try c.encode(stars, forKey: .stars)
        try c.encode(jobType, forKey: .jobType); try c.encode(applyMins, forKey: .applyMins); try c.encode(applyVia, forKey: .applyVia)
        try c.encode(summary, forKey: .summary); try c.encode(starWhy, forKey: .starWhy)
    }
}

public struct QuickLink: Codable, Hashable, Sendable { public var name: String; public var url: String }

public struct Suggestion: Codable, Hashable, Sendable {
    public var company: String
    public var url: String
    public var ats: String
    public var jobs: Int
    public var example: String
}

/// A job you applied to, kept even after it drops out of search results.
public struct Tracked: Codable, Hashable, Sendable {
    public var job: Job
    public var status: String // Applied | Interview | Offer | Rejected | Withdrew
    public var notes: String
    public var applied: Date
    public var updated: Date
    enum CodingKeys: String, CodingKey { case job, status, notes, applied, updated }
    public init(job: Job, status: String = "Applied", notes: String = "", applied: Date = Date()) {
        self.job = job; self.status = status; self.notes = notes; self.applied = applied; self.updated = applied
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        job = try c.decode(Job.self, forKey: .job)
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "Applied"
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        applied = try c.decodeIfPresent(GoDate.self, forKey: .applied)?.date ?? Date()
        updated = try c.decodeIfPresent(GoDate.self, forKey: .updated)?.date ?? applied
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(job, forKey: .job); try c.encode(status, forKey: .status); try c.encode(notes, forKey: .notes)
        try c.encode(GoDate(applied), forKey: .applied); try c.encode(GoDate(updated), forKey: .updated)
    }
}

public struct Settings: Codable, Hashable, Sendable {
    public var days = 3
    public var categories: [String] = Categories.defaults
    public var useSaved = true
    public var useFeeds = true
    public var usajobsKey = ""
    public var usajobsEmail = ""
    public var requirePay = true
    public var autoUpdate = true
    public var excludeWords: [String] = []
    public var extraKeywords: [String] = []
    public var minPayHourly: Double = 0
    public var notify = true
    public var includeSenior = false
    public var adzunaId = ""
    public var adzunaKey = ""
    public var joobleKey = ""
    public var trustCompanies: [String] = []
    public var homeState = "GA"
    /// While the app is open, search when results are older than this many hours (0 = off).
    public var openSearchHours = 4
    /// Add employers found on job boards to your companies automatically.
    public var autoAddCompanies = true
    /// Use the shared company and job-board list that updates itself.
    public var useCatalog = true
    /// Morning search when the app isn't open: "off" or "HH:mm".
    public var dailySearchTime = "off"
    public var sortBy = "stars"
    /// How strict the scam filter is: "relaxed" (score 5+), "normal" (3+), "strict" (2+).
    public var scamLevel = "normal"
    /// Job-board listings must lead to the employer's own application page.
    public var requireDirectLink = true
    /// Employers found on job boards need at least this many matching listings to be added automatically.
    public var autoAddMinJobs = 1
    /// Shared-list companies need at least this reputation (0–100) to be added.
    public var minReputation = 50
    /// How much each part counts in the star rating (1 = normal).
    public var weightCompany = 1.0, weightPay = 1.0, weightDegree = 1.0, weightReal = 1.0, weightFit = 1.0
    /// Hide jobs below this many stars.
    public var minStars = 0.0
    /// Hide jobs that need a degree.
    public var hideDegreeRequired = false
    /// Interface: show one-line summaries, compact rows, group by job type.
    public var showSummaries = true
    public var compactRows = false
    public var accent = "pink"
    /// Job boards you switched off.
    public var disabledBoards: [String] = []

    public init() {}

    enum CodingKeys: String, CodingKey {
        case days, categories, useSaved, useFeeds, usajobsKey, usajobsEmail, requirePay, autoUpdate, excludeWords, extraKeywords,
             minPayHourly, notify, includeSenior, adzunaId, adzunaKey, joobleKey, trustCompanies, homeState, openSearchHours,
             autoAddCompanies, useCatalog, dailySearchTime, sortBy, v20, scamLevel, requireDirectLink, autoAddMinJobs, minReputation,
             weightCompany, weightPay, weightDegree, weightReal, weightFit, minStars, hideDegreeRequired, showSummaries, compactRows, accent, disabledBoards
        case autoSearch, autoTime
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let base = Settings()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) .flatMap { $0 } ?? def }
        days = v(.days, base.days)
        categories = v(.categories, base.categories)
        useSaved = v(.useSaved, base.useSaved); useFeeds = v(.useFeeds, base.useFeeds)
        usajobsKey = v(.usajobsKey, ""); usajobsEmail = v(.usajobsEmail, "")
        requirePay = v(.requirePay, base.requirePay); autoUpdate = v(.autoUpdate, true)
        excludeWords = v(.excludeWords, []); extraKeywords = v(.extraKeywords, [])
        minPayHourly = v(.minPayHourly, 0); notify = v(.notify, true); includeSenior = v(.includeSenior, false)
        adzunaId = v(.adzunaId, ""); adzunaKey = v(.adzunaKey, ""); joobleKey = v(.joobleKey, "")
        trustCompanies = v(.trustCompanies, []); homeState = v(.homeState, "GA")
        if homeState.isEmpty { homeState = "GA" }
        openSearchHours = v(.openSearchHours, base.openSearchHours)
        autoAddCompanies = v(.autoAddCompanies, true); useCatalog = v(.useCatalog, true)
        sortBy = v(.sortBy, "stars")
        scamLevel = v(.scamLevel, "normal"); requireDirectLink = v(.requireDirectLink, true)
        autoAddMinJobs = v(.autoAddMinJobs, 1); minReputation = v(.minReputation, 50)
        weightCompany = v(.weightCompany, 1.0); weightPay = v(.weightPay, 1.0); weightDegree = v(.weightDegree, 1.0)
        weightReal = v(.weightReal, 1.0); weightFit = v(.weightFit, 1.0)
        minStars = v(.minStars, 0.0); hideDegreeRequired = v(.hideDegreeRequired, false)
        showSummaries = v(.showSummaries, true); compactRows = v(.compactRows, false); accent = v(.accent, "pink")
        disabledBoards = v(.disabledBoards, [])
        if let t: String = try? c.decodeIfPresent(String.self, forKey: .dailySearchTime) { dailySearchTime = t }
        else {
            // Carry over the earlier version's morning search.
            let mode: String = v(.autoSearch, "off"), time: String = v(.autoTime, "08:00")
            dailySearchTime = (mode == "off" || mode.isEmpty) ? "off" : time
        }
        // 2.0 adds Call & contact center: switch it on once.
        if !v(.v20, false) && !categories.contains(Cat.callCenter) { categories.append(Cat.callCenter) }
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(days, forKey: .days); try c.encode(categories, forKey: .categories)
        try c.encode(useSaved, forKey: .useSaved); try c.encode(useFeeds, forKey: .useFeeds)
        try c.encode(usajobsKey, forKey: .usajobsKey); try c.encode(usajobsEmail, forKey: .usajobsEmail)
        try c.encode(requirePay, forKey: .requirePay); try c.encode(autoUpdate, forKey: .autoUpdate)
        try c.encode(excludeWords, forKey: .excludeWords); try c.encode(extraKeywords, forKey: .extraKeywords)
        try c.encode(minPayHourly, forKey: .minPayHourly); try c.encode(notify, forKey: .notify)
        try c.encode(includeSenior, forKey: .includeSenior)
        try c.encode(adzunaId, forKey: .adzunaId); try c.encode(adzunaKey, forKey: .adzunaKey); try c.encode(joobleKey, forKey: .joobleKey)
        try c.encode(trustCompanies, forKey: .trustCompanies); try c.encode(homeState, forKey: .homeState)
        try c.encode(openSearchHours, forKey: .openSearchHours); try c.encode(autoAddCompanies, forKey: .autoAddCompanies)
        try c.encode(useCatalog, forKey: .useCatalog); try c.encode(dailySearchTime, forKey: .dailySearchTime)
        try c.encode(sortBy, forKey: .sortBy); try c.encode(true, forKey: .v20)
        try c.encode(scamLevel, forKey: .scamLevel); try c.encode(requireDirectLink, forKey: .requireDirectLink)
        try c.encode(autoAddMinJobs, forKey: .autoAddMinJobs); try c.encode(minReputation, forKey: .minReputation)
        try c.encode(weightCompany, forKey: .weightCompany); try c.encode(weightPay, forKey: .weightPay)
        try c.encode(weightDegree, forKey: .weightDegree); try c.encode(weightReal, forKey: .weightReal); try c.encode(weightFit, forKey: .weightFit)
        try c.encode(minStars, forKey: .minStars); try c.encode(hideDegreeRequired, forKey: .hideDegreeRequired)
        try c.encode(showSummaries, forKey: .showSummaries); try c.encode(compactRows, forKey: .compactRows); try c.encode(accent, forKey: .accent)
        try c.encode(disabledBoards, forKey: .disabledBoards)
    }
}

/// Dates in the saved files are written the way Go writes them (RFC 3339, up to 9 fractional digits,
/// "0001-01-01T00:00:00Z" for no date).
struct GoDate: Codable {
    let date: Date?
    init(_ d: Date?) { date = d }
    init(from d: Decoder) throws {
        let s = try d.singleValueContainer().decode(String.self)
        date = GoDate.parse(s)
    }
    func encode(to e: Encoder) throws {
        var c = e.singleValueContainer()
        try c.encode(date.map { GoDate.format($0) } ?? "0001-01-01T00:00:00Z")
    }
    static func parse(_ s: String) -> Date? {
        if s.hasPrefix("0001-01-01") || s.isEmpty { return nil }
        // Trim fractional seconds to milliseconds so ISO8601DateFormatter can read them.
        var t = s
        if let dot = t.firstIndex(of: "."), let zoneStart = t[dot...].firstIndex(where: { $0 == "Z" || $0 == "+" || $0 == "-" }) {
            let frac = t[t.index(after: dot)..<zoneStart]
            let ms = String((frac + "000").prefix(3))
            t = String(t[..<dot]) + "." + ms + String(t[zoneStart...])
        }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: t) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: t)
    }
    static func format(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: d)
    }
}

/// "UnitedHealth Group / Optum" → "unitedhealth-group-optum"
public func slug(_ s: String) -> String {
    var out = ""
    for ch in s.lowercased() {
        if ch.isASCII && (ch.isLetter || ch.isNumber) { out.append(ch) }
        else if !out.isEmpty && !out.hasSuffix("-") { out.append("-") }
    }
    return out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
}

/// Lowercase link without scheme, "www.", query or trailing slash, for matching duplicates.
public func normURL(_ u: String) -> String {
    var u = u.trimmed.lowercased()
    for p in ["https://", "http://"] where u.hasPrefix(p) { u = String(u.dropFirst(p.count)) }
    if u.hasPrefix("www.") { u = String(u.dropFirst(4)) }
    if let i = u.firstIndex(where: { $0 == "?" || $0 == "#" }) { u = String(u[..<i]) }
    while u.hasSuffix("/") { u.removeLast() }
    return u
}

extension Tracked: Identifiable { public var id: String { job.id } }
