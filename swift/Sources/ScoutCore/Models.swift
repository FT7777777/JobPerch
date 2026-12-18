import Foundation

// The saved data uses the same JSON files and field names as the earlier (Go) version of JobPerch,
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
    /// How this company was added: "" (built in or by you), "auto" (found by JobPerch), "catalog" (shared list).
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

public enum WorkMode: String, CaseIterable, Codable, Sendable {
    case remote = "Remote"
    case hybrid = "Hybrid"
    case office = "In-office"
}

/// Additional local refinements, stored optionally so older saved filters still decode.
public struct ResultRefinements: Codable, Hashable, Sendable {
    public var company = ""
    public var skill = ""
    public var workModes: [String] = []
    public var degrees: [String] = []
    public var experience: [String] = []
    public var setup: [String] = []
    public var minRating: Double = 0
    public var maxApplyMinutes = 0
    public var retrievedWithinDays = 0
    public var knownPostedOnly = false
    public init() {}

    func preparedForMatching() -> Self {
        var result = self
        result.company = company.trimmingCharacters(in: .whitespacesAndNewlines)
        result.skill = skill.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }

    public func matches(_ job: Job, now: Date) -> Bool {
        preparedForMatching().matchesPrepared(job, now: now)
    }

    func matchesPrepared(_ job: Job, now: Date) -> Bool {
        if !company.isEmpty && job.company.range(of: company, options: [.caseInsensitive, .diacriticInsensitive]) == nil { return false }
        if !skill.isEmpty && !job.skills.contains(where: { $0.range(of: skill, options: [.caseInsensitive, .diacriticInsensitive]) != nil }) { return false }
        if !workModes.isEmpty && !workModes.contains(job.workMode.rawValue) { return false }
        if !degrees.isEmpty && !degrees.contains(job.degree.isEmpty ? "Not stated" : job.degree) { return false }
        if !experience.isEmpty && !experience.contains(where: { job.reqs.experience.contains($0) }) { return false }
        if !setup.allSatisfy({ job.reqs.setup.contains($0) }) { return false }
        if minRating > 0 && job.stars < minRating { return false }
        if maxApplyMinutes > 0 && (job.applyMins <= 0 || job.applyMins > maxApplyMinutes) { return false }
        if knownPostedOnly && job.posted == nil { return false }
        if retrievedWithinDays > 0 {
            guard let retrieved = job.lastRetrieved, retrieved <= now,
                  retrieved >= now.addingTimeInterval(-Double(retrievedWithinDays) * 86400) else { return false }
        }
        return true
    }
}

/// Local-only controls over already retrieved jobs. No network search is required.
public struct ResultFilters: Codable, Hashable, Sendable {
    public var employmentTypes: [String] = []
    public var benefits: [String] = []
    public var schedules: [String] = []
    public var sources: [String] = []
    public var postedWithinDays = 0
    public var minHourlyPay: Double = 0
    public var maxHourlyPay: Double = 0
    public var knownPayOnly = false
    public var savedOnly = false
    public var directLinkOnly = false
    public var entryLevelOnly = false
    public var equipmentProvidedOnly = false
    public var closingWithinDays = 0
    private var refinements: ResultRefinements?
    public var detail: ResultRefinements {
        get { refinements ?? ResultRefinements() }
        set { refinements = newValue == ResultRefinements() ? nil : newValue }
    }
    public init() {}

    public func preparedForMatching() -> Self {
        var result = self
        if let refinements { result.detail = refinements.preparedForMatching() }
        return result
    }

    public func matches(_ job: Job, isSaved: Bool, now: Date) -> Bool {
        preparedForMatching().matchesPrepared(job, isSaved: isSaved, now: now)
    }

    public func matchesPrepared(_ job: Job, isSaved: Bool, now: Date) -> Bool {
        if let refinements, !refinements.matchesPrepared(job, now: now) { return false }
        if !employmentTypes.isEmpty && !employmentTypes.contains(job.jobType.isEmpty ? "Not stated" : job.jobType) { return false }
        if !benefits.allSatisfy({ job.reqs.benefits.contains($0) }) { return false }
        if !schedules.isEmpty && !schedules.contains(where: { job.reqs.schedule.contains($0) }) { return false }
        if !sources.isEmpty && !sources.contains(job.source.isEmpty ? "Not stated" : job.source) { return false }
        if postedWithinDays > 0 {
            guard let posted = job.posted, posted >= now.addingTimeInterval(-Double(postedWithinDays) * 86400), posted <= now else { return false }
        }
        if knownPayOnly && job.payHourly <= 0 { return false }
        if minHourlyPay > 0 && job.payHourly < minHourlyPay { return false }
        if maxHourlyPay > 0 && (job.payHourly <= 0 || job.payHourly > maxHourlyPay) { return false }
        if savedOnly && !isSaved { return false }
        if directLinkOnly && job.followUrl.isEmpty && readers[job.source] == nil { return false }
        if entryLevelOnly && !job.reqs.experience.contains(where: { $0 == "Entry level" || $0 == "No experience needed" }) { return false }
        if equipmentProvidedOnly && !job.reqs.setup.contains("Equipment provided") { return false }
        if closingWithinDays > 0 {
            guard let deadline = job.closes, deadline >= now, deadline <= now.addingTimeInterval(Double(closingWithinDays) * 86400) else { return false }
        }
        return true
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
    public var workMode: WorkMode = .remote
    public var workLocationKey: String {
        workMode == .remote ? "" : "|" + workMode.rawValue + "|" + location.trimmed.lowercased()
    }
    var listingKey: String { company.trimmed.lowercased() + "|" + title.lowercased() + workLocationKey }

    /// A requisition-specific identity for direct career links. Preserve distinct jobs with
    /// identical titles; remove only well-known tracking parameters, not job identifiers.
    private static let searchTrackingParameters: Set<String> = ["utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "utm_id", "gclid", "fbclid", "gh_src"]
    public var searchIdentityKey: String {
        let direct = !followUrl.isEmpty || readers[source] != nil
        guard var parts = URLComponents(string: applyURL),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil else { return "title:" + listingKey }
        parts.scheme = "https"
        parts.host = host.lowercased()
        // Some career sites route to the actual requisition after "#".
        // Retain only job routes and ID fields, never arbitrary auth fragments.
        let fragment = parts.fragment ?? ""
        parts.fragment = nil
        if !fragment.isEmpty {
            let route = fragment.prefix { $0 != "?" && $0 != "&" }
            let components = route.split(separator: "/")
            let labels: Set<String> = ["job", "jobs", "jobdetail", "requisition", "position", "vacancy", "opening"]
            if let index = components.firstIndex(where: { labels.contains($0.lowercased()) }),
               index + 1 < components.count {
                parts.fragment = components[index...].joined(separator: "/")
            }
            let keys: Set<String> = ["jobid", "job_id", "job", "reqid", "requisitionid", "positionid"]
            for pair in fragment.split(whereSeparator: { $0 == "?" || $0 == "&" }) {
                let pieces = pair.split(separator: "=", maxSplits: 1)
                if pieces.count == 2 && keys.contains(pieces[0].lowercased()) {
                    parts.fragment = (parts.fragment ?? "") + "?" + pieces[0].lowercased() + "=" + String(pieces[1])
                    break
                }
            }
        }
        let items = (parts.queryItems ?? []).filter { !Self.searchTrackingParameters.contains($0.name.lowercased()) }
        parts.queryItems = items.isEmpty ? nil : items.sorted {
            if $0.name != $1.name { return $0.name < $1.name }
            return ($0.value ?? "") < ($1.value ?? "")
        }
        guard !parts.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).isEmpty || !items.isEmpty || parts.fragment != nil,
              let link = parts.string else { return "title:" + listingKey }
        let employer = company.trimmed.lowercased()
        if direct { return "direct:" + employer + "|" + link + "|" + workMode.rawValue + workLocationKey }
        // Board-only links cannot prove two different boards represent the
        // same vacancy. Keep distinct postings instead of merging by title.
        // Include the title to avoid collapsing different jobs behind a shared URL.
        return "board:" + source.lowercased() + "|" + employer + "|" + link + "|" + title.trimmed.lowercased() + "|" + workMode.rawValue + workLocationKey
    }
    public var scope = ""
    /// Explicit eligibility from the full posting; nil for older records.
    public var eligibleStateCodes: [String]?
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
    /// Last successful retrieval, not proof that applications remain open.
    public var lastRetrieved: Date?
    public var stars: Double = 0
    public var jobType = ""
    public var applyMins = 0
    public var applyVia = ""
    public var summary = ""
    public var starWhy: [String] = []
    /// Experience, schedule, setup, other requirements and benefits, read from the full posting.
    public var reqs = JobReqs()
    /// When JobPerch first saw this job listed (reposts included), for spotting ghost jobs.
    public var listedSince: Date?
    /// When applications close, if the posting says.
    public var closes: Date?
    /// The posting's own list of requirements ("High school diploma", "Comfortable with Zendesk"…), when it has one.
    public var asks: [String] = []
    var scamPts = 0

    /// Where Apply should go: always the employer's own page when known.
    public var applyURL: String { followUrl.isEmpty ? url : followUrl }

    public init(id: String, title: String, company: String) { self.id = id; self.title = title; self.company = company }

    enum CodingKeys: String, CodingKey {
        case id, title, company, saved, source, category, location, scope, workMode, pay, degree, note, posted, url
        case isNew = "new", followUrl, snippet, skills, payHourly, firstSeen, stars, jobType, applyMins, applyVia, summary, starWhy, reqs, listedSince, closes, asks, eligibleStateCodes, lastRetrieved
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) throws -> String { try c.decodeIfPresent(String.self, forKey: k) ?? "" }
        id = try s(.id); title = try s(.title); company = try s(.company)
        saved = try c.decodeIfPresent(Bool.self, forKey: .saved) ?? false
        workMode = try c.decodeIfPresent(WorkMode.self, forKey: .workMode) ?? .remote
        source = try s(.source); category = try s(.category); location = try s(.location); scope = try s(.scope)
        eligibleStateCodes = try? c.decodeIfPresent([String].self, forKey: .eligibleStateCodes)
        pay = try s(.pay); degree = try s(.degree); note = try s(.note); url = try s(.url)
        posted = try c.decodeIfPresent(GoDate.self, forKey: .posted)?.date
        isNew = try c.decodeIfPresent(Bool.self, forKey: .isNew) ?? false
        followUrl = try s(.followUrl); snippet = try s(.snippet)
        skills = try c.decodeIfPresent([String].self, forKey: .skills) ?? []
        payHourly = try c.decodeIfPresent(Double.self, forKey: .payHourly) ?? 0
        firstSeen = try c.decodeIfPresent(GoDate.self, forKey: .firstSeen)?.date
        lastRetrieved = (try? c.decodeIfPresent(GoDate.self, forKey: .lastRetrieved))?.date
        stars = try c.decodeIfPresent(Double.self, forKey: .stars) ?? 0
        jobType = try s(.jobType)
        applyMins = try c.decodeIfPresent(Int.self, forKey: .applyMins) ?? 0
        applyVia = try s(.applyVia); summary = try s(.summary)
        starWhy = try c.decodeIfPresent([String].self, forKey: .starWhy) ?? []
        reqs = (try? c.decodeIfPresent(JobReqs.self, forKey: .reqs)) ?? nil ?? JobReqs()
        listedSince = (try? c.decodeIfPresent(GoDate.self, forKey: .listedSince))??.date
        closes = (try? c.decodeIfPresent(GoDate.self, forKey: .closes))??.date
        asks = (try? c.decodeIfPresent([String].self, forKey: .asks)) ?? nil ?? []
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(title, forKey: .title); try c.encode(company, forKey: .company)
        try c.encode(saved, forKey: .saved); try c.encode(source, forKey: .source); try c.encode(category, forKey: .category)
        try c.encode(workMode, forKey: .workMode)
        try c.encodeIfPresent(eligibleStateCodes, forKey: .eligibleStateCodes)
        if let retrieved = lastRetrieved { try c.encode(GoDate(retrieved), forKey: .lastRetrieved) }
        try c.encode(location, forKey: .location); try c.encode(scope, forKey: .scope); try c.encode(pay, forKey: .pay)
        try c.encode(degree, forKey: .degree); try c.encode(note, forKey: .note); try c.encode(url, forKey: .url)
        try c.encode(GoDate(posted), forKey: .posted); try c.encode(isNew, forKey: .isNew)
        try c.encode(followUrl, forKey: .followUrl); try c.encode(snippet, forKey: .snippet); try c.encode(skills, forKey: .skills)
        try c.encode(payHourly, forKey: .payHourly); try c.encode(GoDate(firstSeen), forKey: .firstSeen); try c.encode(stars, forKey: .stars)
        try c.encode(jobType, forKey: .jobType); try c.encode(applyMins, forKey: .applyMins); try c.encode(applyVia, forKey: .applyVia)
        try c.encode(summary, forKey: .summary); try c.encode(starWhy, forKey: .starWhy)
        if !reqs.isEmpty { try c.encode(reqs, forKey: .reqs) }
        if let l = listedSince { try c.encode(GoDate(l), forKey: .listedSince) }
        if let x = closes { try c.encode(GoDate(x), forKey: .closes) }
        if !asks.isEmpty { try c.encode(asks, forKey: .asks) }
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
    /// When to follow up (nil = the default, a week after applying); `followedUp` once you've done it.
    public var followUp: Date?
    public var followedUp: Bool = false
    /// How long the application took, in minutes (timed from Apply to Mark applied), if known.
    public var minutes: Int?
    /// The interview's date and time, length in minutes and meeting link, once you set them.
    public var interviewAt: Date?
    public var interviewMinutes: Int = 30
    public var interviewLink: String = ""
    /// An offer: the pay offered (often different from the posting), when you'd start and when they need an answer.
    public var offerPay: String = ""
    public var offerStart: Date?
    public var offerDeadline: Date?
    enum CodingKeys: String, CodingKey { case job, status, notes, applied, updated, followUp, followedUp, minutes, interviewAt, interviewMinutes, interviewLink, offerPay, offerStart, offerDeadline }

    /// Still waiting to hear back and it's time to follow up.
    public func needsFollowUp(now: Date = Date()) -> Bool {
        guard status == "Applied", !followedUp else { return false }
        return now >= (followUp ?? applied.addingTimeInterval(7 * 86400))
    }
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
        followUp = (try? c.decodeIfPresent(GoDate.self, forKey: .followUp))??.date
        followedUp = (try? c.decodeIfPresent(Bool.self, forKey: .followedUp)) ?? nil ?? false
        minutes = (try? c.decodeIfPresent(Int.self, forKey: .minutes)) ?? nil
        interviewAt = (try? c.decodeIfPresent(GoDate.self, forKey: .interviewAt))??.date
        interviewMinutes = (try? c.decodeIfPresent(Int.self, forKey: .interviewMinutes)) ?? nil ?? 30
        interviewLink = (try? c.decodeIfPresent(String.self, forKey: .interviewLink)) ?? nil ?? ""
        offerPay = (try? c.decodeIfPresent(String.self, forKey: .offerPay)) ?? nil ?? ""
        offerStart = (try? c.decodeIfPresent(GoDate.self, forKey: .offerStart))??.date
        offerDeadline = (try? c.decodeIfPresent(GoDate.self, forKey: .offerDeadline))??.date
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(job, forKey: .job); try c.encode(status, forKey: .status); try c.encode(notes, forKey: .notes)
        try c.encode(GoDate(applied), forKey: .applied); try c.encode(GoDate(updated), forKey: .updated)
        try c.encode(GoDate(followUp), forKey: .followUp); try c.encode(followedUp, forKey: .followedUp)
        try c.encodeIfPresent(minutes, forKey: .minutes)
        if let i = interviewAt { try c.encode(GoDate(i), forKey: .interviewAt); try c.encode(interviewMinutes, forKey: .interviewMinutes) }
        if !interviewLink.isEmpty { try c.encode(interviewLink, forKey: .interviewLink) }
        if !offerPay.isEmpty { try c.encode(offerPay, forKey: .offerPay) }
        if let d = offerStart { try c.encode(GoDate(d), forKey: .offerStart) }
        if let d = offerDeadline { try c.encode(GoDate(d), forKey: .offerDeadline) }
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
    public var requirePostingDate = false
    public var requiredPostingPhrases = ""
    public var excludedPostingPhrases = ""
    public var matchAllPostingPhrases = true
    public var searchEmploymentTypes: [String] = []
    public var searchRequiredBenefits: [String] = []
    public var searchSchedules: [String] = []
    public var searchEntryLevelOnly = false
    public var searchEquipmentProvided = false
    public var searchNoInPerson = false
    public var autoUpdate = true
    public var excludeWords: [String] = []
    public var extraKeywords: [String] = []
    public var workModes: Set<WorkMode> = [.remote]
    public var searchButtonTitle: String {
        let selected = WorkMode.allCases.filter { workModes.contains($0) }
        if selected.count == WorkMode.allCases.count { return "Find All Jobs" }
        if selected.isEmpty { return "Find Jobs" }
        return "Find " + selected.map(\.rawValue).joined(separator: " & ") + " Jobs"
    }
    public var minPayHourly: Double = 0
    public var notify = true
    public var includeSenior = false
    public var adzunaId = ""
    public var adzunaKey = ""
    public var joobleKey = ""
    public var trustCompanies: [String] = []
    public var homeState = "GA"
    /// Empty in legacy settings; the existing homeState remains the fallback.
    public var selectedStates: Set<String> = []
    private static let validStateCodes = Set(usStates.map(\.code))
    public var searchStates: Set<String> {
        let valid = selectedStates.intersection(Self.validStateCodes)
        return valid.isEmpty ? [Self.validStateCodes.contains(homeState) ? homeState : "GA"] : valid
    }
    public var searchStateNames: [String] {
        let selected = searchStates
        return usStates.filter { selected.contains($0.code) }.map(\.name)
    }
    public mutating func setSearchStates(_ codes: Set<String>) {
        let valid = codes.intersection(Self.validStateCodes)
        guard !valid.isEmpty else { return }
        selectedStates = valid
        if !valid.contains(homeState) { homeState = valid.sorted().first ?? "GA" }
    }

    /// One shared state for remote eligibility and both local work arrangements.
    public var searchStateName: String {
        usStates.first(where: { $0.code == homeState })?.name ?? homeState
    }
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
    /// Hide jobs below this resume match % (0 = off; needs a resume).
    public var minMatch = 0
    /// Requirement filters (read from each posting): hide Windows-only jobs (on by default: JobPerch runs on a Mac),
    /// only jobs with health insurance, hide night shifts, weekends and independent contractor jobs.
    public var hideNoMac = true
    public var onlyHealthInsurance = false
    public var hideNights = false
    /// Hide jobs whose hours start before 7 AM or end after 7 PM in your time zone.
    public var hideOddHours = false
    /// Your typing speed (words per minute) from the typing test or typed in by hand; 0 = not set.
    public var myWPM = 0
    /// Your 10-key speed (keystrokes per hour) from the 10-key test; 0 = not set.
    public var myKPH = 0
    /// Hide jobs that ask for a faster typing speed than yours.
    public var hideFasterTyping = false
    public var hideWeekends = false
    public var hide1099 = false
    /// Hide jobs listed 45+ days (reposts included) and talent pool postings.
    public var hideGhost = false
    /// Low-energy mode: show only quick, easy applications.
    public var lowEnergy = false
    /// Your own answers to common application questions (empty = JobPerch's draft).
    public var answers: [String: String] = [:]
    /// Hide jobs that need a degree.
    public var hideDegreeRequired = false
    /// Interface: show one-line summaries, compact rows, group by job type.
    public var showSummaries = true
    public var compactRows = false
    public var accent = "ocean"
    /// Job boards you switched off.
    public var disabledBoards: [String] = []
    /// Only show these job types (Full-time, Part-time…); empty = all.
    public var jobTypesShown: [String] = []
    /// Never show jobs from these companies.
    public var blockedCompanies: [String] = []
    /// Only show jobs whose title has one of these words; empty = all.
    public var mustIncludeWords: [String] = []
    /// Hide jobs limited to certain states, even if yours is included.
    public var onlyUSWide: Bool = false
    /// Hide jobs that take longer than this to apply for (0 = any).
    public var maxApplyMinutes: Int = 0
    /// Hide jobs whose type (full-time, part-time…) isn't stated.
    public var hideUnknownType: Bool = false
    /// Show pay as listed, per hour, or per year.
    public var payDisplay: String = "listed"
    /// How many checks run at once: gentle, normal or fast.
    public var searchSpeed: String = "normal"
    public var pullSearchSensitivity: PullSearchSensitivity = .deliberate
    public var autoHidePageHeader = true
    /// Check every company on every search, even ones that had no matching jobs a few hours ago.
    public var recheckAll = false
    /// The last version whose What's new you saw.
    public var lastSeenVersion = ""
    /// Only notify when at least this many new jobs are found.
    public var notifyMinNew: Int = 1
    /// Only notify about new jobs with at least this many stars.
    public var notifyMinStars: Double = 0.0
    /// Play a sound with notifications.
    public var notifySound: Bool = true
    /// Mark a job as applied when you click Apply.
    public var markAppliedOnApply: Bool = false
    /// Browser for Apply links: default, Safari, Chrome, Firefox, Edge, Brave or Arc.
    public var openLinksWith: String = "safari"
    /// Optional embedded application browser; external links remain in the selected browser.
    public var useApplicationBrowser: Bool = true
    public var rememberBrowserSessions: Bool = true
    public var rememberBrowserHistory: Bool = true
    public var browserShowJobDetails: Bool = true
    public var browserBlockTrackers: Bool = false
    public var browserConfirmReload: Bool = true
    public var browserConfirmClose: Bool = false
    /// Page shown when the app opens.
    public var startPage: String = "today"
    /// Hide jobs you applied to this many days ago from the job list (0 = never).
    public var autoHideAppliedDays: Int = 0
    /// Text size: small, normal, large or extra large.
    public var textSize: String = "normal"
    /// Light, dark or follow the system.
    public var appearance: String = "dark"
    /// Background behind the pages: deep (dark ocean) or soft (light tint).
    public var backdrop: String = "midnight"
    /// Solid cards instead of glass.
    public var reduceGlass: Bool = false
    /// Colored initials badge next to each company.
    public var showCompanyBadges: Bool = true
    /// Show star ratings on each job.
    public var showStars: Bool = true
    /// Show pay on each job.
    public var showPay: Bool = true
    /// Show location and who can apply.
    public var showLocation: Bool = true
    /// Show how long applying takes.
    public var showApplyTime: Bool = true
    /// Show matching skills from your resume.
    public var showSkills: Bool = true
    /// Celebrate new achievements.
    public var showCelebrations: Bool = true
    /// Treat jobs first seen within this many hours as new in the counts.
    public var highlightNewHours: Int = 24
    /// Show call & contact center jobs first within the same star rating.
    public var callCenterFirst: Bool = true
    /// Jobs at your favorite companies go first.
    public var favoritesFirst: Bool = true
    /// Show the estimated competition on each job.
    public var showCompetition: Bool = true
    /// Show the Top picks card above the job list.
    public var showTopPicks: Bool = true
    /// Show repeat postings (same title at the same company) as one row.
    public var collapseRepeats: Bool = true
    /// Your details for copying into application forms (kept only on this Mac).
    public var myDetails: [String: String] = [:]
    /// Applications you aim for each day (0 = no goal), and an evening reminder if you're short.
    public var dailyGoal: Int = 5
    public var goalReminder: Bool = true
    public var goalReminderHour: Int = 18
    /// A "Your week" notification on Sunday evenings.
    public var weeklyReport: Bool = true
    /// Saved searches that notify you about new matching jobs.
    public var alerts: [JobAlert] = defaultAlerts
    /// The alert being used to filter the job list (its id), or "".
    public var activeAlert: String = ""
    /// Saved topics on More Job Sites.
    public var quickTopics: [String] = ["remote", "call center", "customer service", "chat support", "data entry", "virtual assistant", "medical billing", "insurance", "bank", "work from home"]
    /// Only show jobs whose employer could be verified.
    public var onlyVerified: Bool = false
    /// Show the Verified employer tag.
    public var showVerified: Bool = true
    /// Keep sorting, grouping and filters between launches.
    public var rememberView: Bool = true
    /// Job list: only new jobs.
    public var viewOnlyNew: Bool = false
    /// Job list: only my companies.
    public var viewOnlyMine: Bool = false
    /// Job list: include jobs I applied to.
    public var viewShowApplied: Bool = true
    /// Job list: the filter text.
    public var viewQuery: String = ""
    /// Only show jobs at favorite companies.
    public var onlyFavorites: Bool = false
    /// Group the job list: none, type, industry, company or employment.
    public var groupBy: String = "none"
    /// Only show these industries; empty = all.
    public var filterIndustries: [String] = []
    /// Only show these job types in the list; empty = all.
    public var filterCategories: [String] = []
    public var resultFilters = ResultFilters()
    /// Show the number of new jobs on the Dock icon.
    public var dockBadge: Bool = true
    /// Play a sound when a search finishes.
    public var searchDoneSound: Bool = false
    /// Keywords for the job sites opened in your browser.
    public var siteKeywords: String = "call center"
    /// Posted within (days) for those sites.
    public var siteDays: Int = 3
    /// Find new companies and job boards on this Mac after searches.
    public var discoverOnDevice: Bool = true
    /// Sound when a search finishes ("off" for none).
    public var searchSound: String = "Glass"
    /// Sound when you earn an achievement ("off" for none).
    public var unlockSound: String = "Hero"
    /// Notify about new achievements when the app is in the background.
    public var notifyAchievements: Bool = true
    /// Report full search totals independently of top-job thresholds.
    public var notifySearchDone: Bool = true
    /// Volume for JobPerch's sounds.
    public var soundVolume: Double = 0.8
    /// Keep the Mac from sleeping during a search.
    public var keepAwake: Bool = true
    /// Skip automatic searches in Low Power Mode.
    public var skipAutoOnLowPower: Bool = true

    public init() {}

    /// Sorting, grouping and list filters back to how they start.
    public mutating func resetView() {
        let d = Settings()
        sortBy = d.sortBy; groupBy = d.groupBy; filterIndustries = []; filterCategories = []; onlyFavorites = false
        viewOnlyNew = false; viewOnlyMine = false; viewShowApplied = true; viewQuery = ""; activeAlert = ""; resultFilters = ResultFilters()
    }
    /// Whether sorting, grouping or list filters differ from how they start.
    public var viewIsCustom: Bool {
        var x = self; x.resetView(); return x != self
    }

    enum CodingKeys: String, CodingKey {
        case days, categories, useSaved, useFeeds, usajobsKey, usajobsEmail, requirePay, autoUpdate, excludeWords, extraKeywords,
             workModes, minPayHourly, notify, includeSenior, adzunaId, adzunaKey, joobleKey, trustCompanies, homeState, selectedStates, openSearchHours,
             autoAddCompanies, useCatalog, dailySearchTime, sortBy, v20, v202, scamLevel, requireDirectLink, autoAddMinJobs, minReputation,
             weightCompany, weightPay, weightDegree, weightReal, weightFit, minStars, minMatch, hideNoMac, onlyHealthInsurance, hideNights, hideOddHours, myWPM, myKPH, hideFasterTyping, hideWeekends, hide1099, hideGhost, lowEnergy, answers, hideDegreeRequired, showSummaries, compactRows, accent, disabledBoards
        case jobTypesShown, blockedCompanies, mustIncludeWords, onlyUSWide, maxApplyMinutes, hideUnknownType, payDisplay, searchSpeed, recheckAll, lastSeenVersion, notifyMinNew, notifyMinStars, notifySound, markAppliedOnApply, openLinksWith, startPage, autoHideAppliedDays, textSize, appearance, backdrop, v208, v238, v2310, v2313, reduceGlass, showCompanyBadges, showStars, showPay, showLocation, showApplyTime, showSkills, showCelebrations, highlightNewHours, callCenterFirst, favoritesFirst, onlyFavorites, showCompetition, showTopPicks, collapseRepeats, myDetails, dailyGoal, goalReminder, goalReminderHour, weeklyReport, alerts, activeAlert, quickTopics, onlyVerified, showVerified, rememberView, viewOnlyNew, viewOnlyMine, viewShowApplied, viewQuery, groupBy, filterIndustries, filterCategories, dockBadge, searchDoneSound, siteKeywords, siteDays, discoverOnDevice, searchSound, unlockSound, notifyAchievements, notifySearchDone, soundVolume, keepAwake, skipAutoOnLowPower
        case requirePostingDate, requiredPostingPhrases, excludedPostingPhrases, matchAllPostingPhrases
        case searchEmploymentTypes, searchRequiredBenefits, searchSchedules, searchEntryLevelOnly, searchEquipmentProvided, searchNoInPerson
        case resultFilters, pullSearchSensitivity, autoHidePageHeader
        case notifySearchTotals
        case autoSearch, autoTime, useApplicationBrowser, v240, v243, rememberBrowserSessions, rememberBrowserHistory, browserShowJobDetails, browserBlockTrackers, browserConfirmReload, browserConfirmClose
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
        requirePostingDate = v(.requirePostingDate, false)
        requiredPostingPhrases = v(.requiredPostingPhrases, "")
        excludedPostingPhrases = v(.excludedPostingPhrases, "")
        matchAllPostingPhrases = v(.matchAllPostingPhrases, true)
        searchEmploymentTypes = v(.searchEmploymentTypes, [])
        searchRequiredBenefits = v(.searchRequiredBenefits, [])
        searchSchedules = v(.searchSchedules, [])
        searchEntryLevelOnly = v(.searchEntryLevelOnly, false)
        searchEquipmentProvided = v(.searchEquipmentProvided, false)
        searchNoInPerson = v(.searchNoInPerson, false)
        excludeWords = v(.excludeWords, []); extraKeywords = v(.extraKeywords, [])
        workModes = v(.workModes, base.workModes)
        if workModes.isEmpty { workModes = base.workModes }
        minPayHourly = v(.minPayHourly, 0); notify = v(.notify, true); includeSenior = v(.includeSenior, false)
        adzunaId = v(.adzunaId, ""); adzunaKey = v(.adzunaKey, ""); joobleKey = v(.joobleKey, "")
        trustCompanies = v(.trustCompanies, []); homeState = v(.homeState, "GA")
        if homeState.isEmpty { homeState = "GA" }
        selectedStates = v(.selectedStates, [])
        if !selectedStates.isEmpty { setSearchStates(selectedStates) }
        openSearchHours = v(.openSearchHours, base.openSearchHours)
        autoAddCompanies = v(.autoAddCompanies, true); useCatalog = v(.useCatalog, true)
        sortBy = v(.sortBy, "stars")
        scamLevel = v(.scamLevel, "normal"); requireDirectLink = v(.requireDirectLink, true)
        autoAddMinJobs = v(.autoAddMinJobs, 1); minReputation = v(.minReputation, 50)
        weightCompany = v(.weightCompany, 1.0); weightPay = v(.weightPay, 1.0); weightDegree = v(.weightDegree, 1.0)
        weightReal = v(.weightReal, 1.0); weightFit = v(.weightFit, 1.0)
        minStars = v(.minStars, 0.0); minMatch = v(.minMatch, 0)
        hideNoMac = v(.hideNoMac, true); onlyHealthInsurance = v(.onlyHealthInsurance, false)
        hideNights = v(.hideNights, false); hideOddHours = v(.hideOddHours, false); myWPM = v(.myWPM, 0); myKPH = v(.myKPH, 0); hideFasterTyping = v(.hideFasterTyping, false); hideWeekends = v(.hideWeekends, false); hide1099 = v(.hide1099, false); hideGhost = v(.hideGhost, false); lowEnergy = v(.lowEnergy, false); answers = v(.answers, [:])
        hideDegreeRequired = v(.hideDegreeRequired, false)
        showSummaries = v(.showSummaries, true); compactRows = v(.compactRows, false); accent = v(.accent, "ocean")
        if ["pink", "purple", "orange"].contains(accent) { accent = "ocean" }   // 2.0.2: blue and green only
        disabledBoards = v(.disabledBoards, [])
        jobTypesShown = v(.jobTypesShown, base.jobTypesShown)
        blockedCompanies = v(.blockedCompanies, base.blockedCompanies)
        mustIncludeWords = v(.mustIncludeWords, base.mustIncludeWords)
        onlyUSWide = v(.onlyUSWide, base.onlyUSWide)
        maxApplyMinutes = v(.maxApplyMinutes, base.maxApplyMinutes)
        hideUnknownType = v(.hideUnknownType, base.hideUnknownType)
        payDisplay = v(.payDisplay, base.payDisplay)
        searchSpeed = v(.searchSpeed, base.searchSpeed); recheckAll = v(.recheckAll, false); lastSeenVersion = v(.lastSeenVersion, "")
        pullSearchSensitivity = v(.pullSearchSensitivity, base.pullSearchSensitivity)
        autoHidePageHeader = v(.autoHidePageHeader, base.autoHidePageHeader)
        notifyMinNew = v(.notifyMinNew, base.notifyMinNew)
        notifyMinStars = v(.notifyMinStars, base.notifyMinStars)
        notifySound = v(.notifySound, base.notifySound)
        markAppliedOnApply = v(.markAppliedOnApply, base.markAppliedOnApply)
        openLinksWith = v(.openLinksWith, base.openLinksWith)
        if !v(.v240, false) && openLinksWith == "default" { openLinksWith = "safari" }
        useApplicationBrowser = v(.useApplicationBrowser, base.useApplicationBrowser)
        if !v(.v243, false) {
            useApplicationBrowser = openLinksWith == "safari" || openLinksWith == "default"
                || v(.useApplicationBrowser, false)
        }
        rememberBrowserSessions = v(.rememberBrowserSessions, true)
        rememberBrowserHistory = v(.rememberBrowserHistory, true)
        browserShowJobDetails = v(.browserShowJobDetails, true)
        browserBlockTrackers = v(.browserBlockTrackers, false)
        browserConfirmReload = v(.browserConfirmReload, true)
        browserConfirmClose = v(.browserConfirmClose, false)
        startPage = v(.startPage, base.startPage)
        if !v(.v2313, false) && startPage == "jobs" { startPage = "today" }   // 2.3.13: the app opens to Today
        autoHideAppliedDays = v(.autoHideAppliedDays, base.autoHideAppliedDays)
        textSize = v(.textSize, base.textSize)
        appearance = v(.appearance, base.appearance)
        backdrop = v(.backdrop, base.backdrop)
        // 2.0.8 makes the darker look the default once (you can switch back in Appearance).
        if !v(.v208, false) && appearance == "system" { appearance = "dark" }
        if !v(.v238, false) && backdrop == "deep" { backdrop = "midnight" }   // 2.3.8: Midnight black became the standard look
        reduceGlass = v(.reduceGlass, base.reduceGlass)
        showCompanyBadges = v(.showCompanyBadges, base.showCompanyBadges)
        showStars = v(.showStars, base.showStars)
        showPay = v(.showPay, base.showPay)
        showLocation = v(.showLocation, base.showLocation)
        showApplyTime = v(.showApplyTime, base.showApplyTime)
        showSkills = v(.showSkills, base.showSkills)
        showCelebrations = v(.showCelebrations, base.showCelebrations)
        if !v(.v2310, false) { showCelebrations = true }   // 2.3.10: achievement popups for everyone
        highlightNewHours = v(.highlightNewHours, base.highlightNewHours)
        callCenterFirst = v(.callCenterFirst, base.callCenterFirst)
        favoritesFirst = v(.favoritesFirst, true); onlyFavorites = v(.onlyFavorites, false); showCompetition = v(.showCompetition, true)
        showTopPicks = v(.showTopPicks, true); collapseRepeats = v(.collapseRepeats, true)
        myDetails = v(.myDetails, [:])
        dailyGoal = v(.dailyGoal, base.dailyGoal); goalReminder = v(.goalReminder, true); goalReminderHour = v(.goalReminderHour, 18)
        weeklyReport = v(.weeklyReport, true)
        alerts = v(.alerts, base.alerts); activeAlert = v(.activeAlert, "")
        quickTopics = v(.quickTopics, base.quickTopics)
        onlyVerified = v(.onlyVerified, false); showVerified = v(.showVerified, true)
        rememberView = v(.rememberView, base.rememberView)
        viewOnlyNew = v(.viewOnlyNew, base.viewOnlyNew)
        viewOnlyMine = v(.viewOnlyMine, base.viewOnlyMine)
        viewShowApplied = v(.viewShowApplied, base.viewShowApplied)
        viewQuery = v(.viewQuery, base.viewQuery)
        groupBy = v(.groupBy, base.groupBy)
        filterIndustries = v(.filterIndustries, base.filterIndustries)
        filterCategories = v(.filterCategories, base.filterCategories)
        resultFilters = v(.resultFilters, ResultFilters())
        dockBadge = v(.dockBadge, base.dockBadge)
        searchDoneSound = v(.searchDoneSound, base.searchDoneSound)
        siteKeywords = v(.siteKeywords, base.siteKeywords)
        siteDays = v(.siteDays, base.siteDays)
        discoverOnDevice = v(.discoverOnDevice, base.discoverOnDevice)
        searchSound = v(.searchSound, base.searchSound)
        unlockSound = v(.unlockSound, base.unlockSound)
        notifyAchievements = v(.notifyAchievements, base.notifyAchievements)
        notifySearchDone = v(.notifySearchTotals, base.notifySearchDone)
        soundVolume = v(.soundVolume, base.soundVolume)
        keepAwake = v(.keepAwake, base.keepAwake)
        skipAutoOnLowPower = v(.skipAutoOnLowPower, base.skipAutoOnLowPower)
        if let t: String = try? c.decodeIfPresent(String.self, forKey: .dailySearchTime) { dailySearchTime = t }
        else {
            // Carry over the earlier version's morning search.
            let mode: String = v(.autoSearch, "off"), time: String = v(.autoTime, "08:00")
            dailySearchTime = (mode == "off" || mode.isEmpty) ? "off" : time
        }
        // 2.0 adds Call & contact center: switch it on once.
        if !v(.v20, false) && !categories.contains(Cat.callCenter) { categories.append(Cat.callCenter) }
        // 2.0.2 adds Chat & email support: switch it on once.
        if !v(.v202, false) && !categories.contains(Cat.chat) { categories.append(Cat.chat) }
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(days, forKey: .days); try c.encode(categories, forKey: .categories)
        try c.encode(useSaved, forKey: .useSaved); try c.encode(useFeeds, forKey: .useFeeds)
        try c.encode(usajobsKey, forKey: .usajobsKey); try c.encode(usajobsEmail, forKey: .usajobsEmail)
        try c.encode(requirePay, forKey: .requirePay); try c.encode(autoUpdate, forKey: .autoUpdate)
        try c.encode(requirePostingDate, forKey: .requirePostingDate)
        try c.encode(requiredPostingPhrases, forKey: .requiredPostingPhrases)
        try c.encode(excludedPostingPhrases, forKey: .excludedPostingPhrases)
        try c.encode(matchAllPostingPhrases, forKey: .matchAllPostingPhrases)
        try c.encode(searchEmploymentTypes, forKey: .searchEmploymentTypes)
        try c.encode(searchRequiredBenefits, forKey: .searchRequiredBenefits)
        try c.encode(searchSchedules, forKey: .searchSchedules)
        try c.encode(searchEntryLevelOnly, forKey: .searchEntryLevelOnly)
        try c.encode(searchEquipmentProvided, forKey: .searchEquipmentProvided)
        try c.encode(searchNoInPerson, forKey: .searchNoInPerson)
        try c.encode(excludeWords, forKey: .excludeWords); try c.encode(extraKeywords, forKey: .extraKeywords)
        try c.encode(workModes, forKey: .workModes)
        try c.encode(minPayHourly, forKey: .minPayHourly); try c.encode(notify, forKey: .notify)
        try c.encode(includeSenior, forKey: .includeSenior)
        try c.encode(adzunaId, forKey: .adzunaId); try c.encode(adzunaKey, forKey: .adzunaKey); try c.encode(joobleKey, forKey: .joobleKey)
        try c.encode(trustCompanies, forKey: .trustCompanies); try c.encode(homeState, forKey: .homeState)
        try c.encode(selectedStates, forKey: .selectedStates)
        try c.encode(openSearchHours, forKey: .openSearchHours); try c.encode(autoAddCompanies, forKey: .autoAddCompanies)
        try c.encode(useCatalog, forKey: .useCatalog); try c.encode(dailySearchTime, forKey: .dailySearchTime)
        try c.encode(sortBy, forKey: .sortBy); try c.encode(true, forKey: .v20); try c.encode(true, forKey: .v202)
        try c.encode(scamLevel, forKey: .scamLevel); try c.encode(requireDirectLink, forKey: .requireDirectLink)
        try c.encode(autoAddMinJobs, forKey: .autoAddMinJobs); try c.encode(minReputation, forKey: .minReputation)
        try c.encode(weightCompany, forKey: .weightCompany); try c.encode(weightPay, forKey: .weightPay)
        try c.encode(weightDegree, forKey: .weightDegree); try c.encode(weightReal, forKey: .weightReal); try c.encode(weightFit, forKey: .weightFit)
        try c.encode(minStars, forKey: .minStars); try c.encode(minMatch, forKey: .minMatch)
        try c.encode(hideNoMac, forKey: .hideNoMac); try c.encode(onlyHealthInsurance, forKey: .onlyHealthInsurance)
        try c.encode(hideNights, forKey: .hideNights); try c.encode(hideOddHours, forKey: .hideOddHours); try c.encode(myWPM, forKey: .myWPM); try c.encode(myKPH, forKey: .myKPH); try c.encode(hideFasterTyping, forKey: .hideFasterTyping); try c.encode(hideWeekends, forKey: .hideWeekends); try c.encode(hide1099, forKey: .hide1099); try c.encode(hideGhost, forKey: .hideGhost); try c.encode(lowEnergy, forKey: .lowEnergy); try c.encode(answers, forKey: .answers); try c.encode(hideDegreeRequired, forKey: .hideDegreeRequired)
        try c.encode(showSummaries, forKey: .showSummaries); try c.encode(compactRows, forKey: .compactRows); try c.encode(accent, forKey: .accent)
        try c.encode(disabledBoards, forKey: .disabledBoards)
        try c.encode(jobTypesShown, forKey: .jobTypesShown)
        try c.encode(blockedCompanies, forKey: .blockedCompanies)
        try c.encode(mustIncludeWords, forKey: .mustIncludeWords)
        try c.encode(onlyUSWide, forKey: .onlyUSWide)
        try c.encode(maxApplyMinutes, forKey: .maxApplyMinutes)
        try c.encode(hideUnknownType, forKey: .hideUnknownType)
        try c.encode(payDisplay, forKey: .payDisplay)
        try c.encode(searchSpeed, forKey: .searchSpeed); try c.encode(recheckAll, forKey: .recheckAll); try c.encode(lastSeenVersion, forKey: .lastSeenVersion)
        try c.encode(pullSearchSensitivity, forKey: .pullSearchSensitivity)
        try c.encode(autoHidePageHeader, forKey: .autoHidePageHeader)
        try c.encode(notifyMinNew, forKey: .notifyMinNew)
        try c.encode(notifyMinStars, forKey: .notifyMinStars)
        try c.encode(notifySound, forKey: .notifySound)
        try c.encode(markAppliedOnApply, forKey: .markAppliedOnApply)
        try c.encode(openLinksWith, forKey: .openLinksWith)
        try c.encode(useApplicationBrowser, forKey: .useApplicationBrowser)
        try c.encode(rememberBrowserSessions, forKey: .rememberBrowserSessions)
        try c.encode(rememberBrowserHistory, forKey: .rememberBrowserHistory)
        try c.encode(browserShowJobDetails, forKey: .browserShowJobDetails)
        try c.encode(browserBlockTrackers, forKey: .browserBlockTrackers)
        try c.encode(browserConfirmReload, forKey: .browserConfirmReload)
        try c.encode(browserConfirmClose, forKey: .browserConfirmClose)
        try c.encode(true, forKey: .v240)
        try c.encode(true, forKey: .v243)
        try c.encode(startPage, forKey: .startPage)
        try c.encode(autoHideAppliedDays, forKey: .autoHideAppliedDays)
        try c.encode(textSize, forKey: .textSize)
        try c.encode(appearance, forKey: .appearance)
        try c.encode(backdrop, forKey: .backdrop); try c.encode(true, forKey: .v208); try c.encode(true, forKey: .v238); try c.encode(true, forKey: .v2310); try c.encode(true, forKey: .v2313)
        try c.encode(reduceGlass, forKey: .reduceGlass)
        try c.encode(showCompanyBadges, forKey: .showCompanyBadges)
        try c.encode(showStars, forKey: .showStars)
        try c.encode(showPay, forKey: .showPay)
        try c.encode(showLocation, forKey: .showLocation)
        try c.encode(showApplyTime, forKey: .showApplyTime)
        try c.encode(showSkills, forKey: .showSkills)
        try c.encode(showCelebrations, forKey: .showCelebrations)
        try c.encode(highlightNewHours, forKey: .highlightNewHours)
        try c.encode(callCenterFirst, forKey: .callCenterFirst)
        try c.encode(favoritesFirst, forKey: .favoritesFirst); try c.encode(onlyFavorites, forKey: .onlyFavorites); try c.encode(showCompetition, forKey: .showCompetition)
        try c.encode(showTopPicks, forKey: .showTopPicks); try c.encode(collapseRepeats, forKey: .collapseRepeats)
        try c.encode(myDetails, forKey: .myDetails)
        try c.encode(dailyGoal, forKey: .dailyGoal); try c.encode(goalReminder, forKey: .goalReminder); try c.encode(goalReminderHour, forKey: .goalReminderHour)
        try c.encode(weeklyReport, forKey: .weeklyReport)
        try c.encode(alerts, forKey: .alerts); try c.encode(activeAlert, forKey: .activeAlert)
        try c.encode(quickTopics, forKey: .quickTopics)
        try c.encode(onlyVerified, forKey: .onlyVerified); try c.encode(showVerified, forKey: .showVerified)
        try c.encode(rememberView, forKey: .rememberView)
        try c.encode(viewOnlyNew, forKey: .viewOnlyNew)
        try c.encode(viewOnlyMine, forKey: .viewOnlyMine)
        try c.encode(viewShowApplied, forKey: .viewShowApplied)
        try c.encode(viewQuery, forKey: .viewQuery)
        try c.encode(groupBy, forKey: .groupBy)
        try c.encode(filterIndustries, forKey: .filterIndustries)
        try c.encode(filterCategories, forKey: .filterCategories)
        try c.encode(resultFilters, forKey: .resultFilters)
        try c.encode(dockBadge, forKey: .dockBadge)
        try c.encode(searchDoneSound, forKey: .searchDoneSound)
        try c.encode(siteKeywords, forKey: .siteKeywords)
        try c.encode(siteDays, forKey: .siteDays)
        try c.encode(discoverOnDevice, forKey: .discoverOnDevice)
        try c.encode(searchSound, forKey: .searchSound)
        try c.encode(unlockSound, forKey: .unlockSound)
        try c.encode(notifyAchievements, forKey: .notifyAchievements)
        try c.encode(notifySearchDone, forKey: .notifySearchTotals)
        try c.encode(soundVolume, forKey: .soundVolume)
        try c.encode(keepAwake, forKey: .keepAwake)
        try c.encode(skipAutoOnLowPower, forKey: .skipAutoOnLowPower)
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
    // Date coding runs for every posting, application and seen-history entry.
    // Keep immutable formatter configurations per thread: no shared mutable
    // formatter and no repeated creation/format-option changes in the hot path.
    private static func formatter(fractional: Bool) -> ISO8601DateFormatter {
        let key = fractional ? "JobPerch.GoDate.fractional" : "JobPerch.GoDate.whole"
        let cache = Thread.current.threadDictionary
        if let existing = cache[key] as? ISO8601DateFormatter { return existing }
        let f = ISO8601DateFormatter()
        f.formatOptions = fractional ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        cache[key] = f
        return f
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
        // Whole-second timestamps are common in older saved files.
        if !t.contains("."), let d = formatter(fractional: false).date(from: t) { return d }
        if let d = formatter(fractional: true).date(from: t) { return d }
        return formatter(fractional: false).date(from: t)
    }
    static func format(_ d: Date) -> String {
        formatter(fractional: true).string(from: d)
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
