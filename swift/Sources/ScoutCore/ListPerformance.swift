import Foundation

/// Stable top-N selection without sorting or retaining the entire candidate set.
public func bestJobs(_ jobs: [Job], limit: Int, include: (Job) -> Bool = { _ in true },
                     score: (Job) -> Double) -> [Job] {
    guard limit > 0 else { return [] }
    // Very large goals are better served by the standard stable sort.
    if limit > 32 {
        return Array(jobs.filter(include).map { ($0, score($0)) }.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0))
    }
    var best: [(Job, Double)] = []
    best.reserveCapacity(min(limit, jobs.count))
    for job in jobs where include(job) {
        let value = score(job)
        if best.count == limit, let last = best.last, value <= last.1 { continue }
        // Insert after equal scores to retain input order.
        var low = 0, high = best.count
        while low < high {
            let middle = low + (high - low) / 2
            if value > best[middle].1 { high = middle } else { low = middle + 1 }
        }
        best.insert((job, value), at: low)
        if best.count > limit { best.removeLast() }
    }
    return best.map(\.0)
}

/// Sorted unique suggestions, prepared once per result snapshot, not per keystroke.
public struct JobSuggestionIndex: Sendable {
    private struct Entry: Sendable {
        let label: String
        let lower: String
    }
    private let companies: [Entry]
    private let titles: [Entry]

    public init(jobs: [Job]) {
        func entries(_ values: [String]) -> [Entry] {
            Set(values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                .sorted().map { Entry(label: $0, lower: Self.normalized($0)) }
        }
        companies = entries(jobs.map(\.company))
        titles = entries(jobs.map(\.title))
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    public func matches(_ query: String, limit: Int = 4) -> (companies: [String], titles: [String]) {
        let term = Self.normalized(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard term.count >= 2, limit > 0 else { return ([], []) }
        func find(_ entries: [Entry]) -> [String] {
            // Prefer prefixes without sorting every possible match. Keep a
            // bounded fallback list and stop as soon as the prefix list is full.
            var prefixes: [String] = [], partial: [String] = []
            for entry in entries where entry.lower != term {
                if entry.lower.hasPrefix(term) {
                    prefixes.append(entry.label)
                    if prefixes.count == limit { return prefixes }
                } else if partial.count < limit && entry.lower.contains(term) {
                    partial.append(entry.label)
                }
            }
            return prefixes + partial.prefix(limit - prefixes.count)
        }
        return (find(companies), find(titles))
    }
}

public enum ListingOrder: String, CaseIterable, Sendable {
    case original = "Original order"
    case newest = "Newest first"
    case pay = "Highest hourly pay"
    case quick = "Quickest to apply"
    case closing = "Closing soonest"
    case stars = "Highest rated"
    case company = "Company A–Z"
    case match = "Best résumé match"
}

/// Bound retained normalized posting text per result snapshot. Cache misses still
/// compute the complete text, so memory pressure never changes search matches.
struct SearchTextCache {
    private var values: [Int: String] = [:]
    private(set) var estimatedBytes = 0
    let byteLimit: Int
    var count: Int { values.count }

    init(byteLimit: Int = 8 * 1024 * 1024) {
        self.byteLimit = max(0, byteLimit)
    }

    func value(at index: Int) -> String? { values[index] }

    mutating func insert(_ value: String, at index: Int) {
        guard values[index] == nil else { return }
        // Include an allowance for dictionary and String storage per entry.
        let cost = 64 + value.utf8.count
        guard cost <= byteLimit - estimatedBytes else { return }
        values[index] = value
        estimatedBytes += cost
    }
}

/// Appending plain text can only narrow positive literal clauses. This also
/// covers structured searches such as "title:bill" → "title:billing" and
/// "company:acme analyst" → "company:acme analyst support".
func canRefineJobQuery(_ query: String, from previous: String) -> Bool {
    guard !previous.isEmpty, query.hasPrefix(previous) else { return false }
    func isPlain(_ byte: UInt8) -> Bool {
        byte == 32 || (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte)
    }
    // Do not assume that typing extends a choice when it can finish an
    // operator, alter an exclusion, or change a semantic alias.
    guard query.utf8.dropFirst(previous.utf8.count).allSatisfy(isPlain) else { return false }
    let words = previous.split(separator: " ", omittingEmptySubsequences: true)
    for word in words {
        if word.utf8.allSatisfy(isPlain) { continue }
        guard let colon = word.firstIndex(of: ":") else { return false }
        // These scoped clauses use literal substring matching only. Remaining
        // operators and quotes are conservatively handled by a full pass.
        switch word[..<colon].lowercased() {
        case "title", "company", "location", "source", "skill", "benefit", "schedule", "setup", "experience", "type":
            let value = word[word.index(after: colon)...]
            guard !value.isEmpty, value.utf8.allSatisfy(isPlain) else { return false }
        default: return false
        }
    }
    return true
}

/// An immutable result snapshot with lazy caches. Positions distinguish saved
/// and refreshed versions of the same posting, even when their IDs coincide.
public actor JobResultIndex {
    public struct Row: Identifiable, Sendable {
        public let job: Job
        public let percent: Int?
        public var id: String { job.id }
    }
    private let jobs: [Job]
    private let matcher: ResumeMatcher?
    private var texts = SearchTextCache()
    private var scores: [Int: Int] = [:]
    private var lastQuery: String?
    private var previous: (query: String, indices: [Int])?
    private var positions: [Int] = []
    private(set) var filterPasses = 0
    private(set) var lastExamined = 0
    var cachedCounts: (texts: Int, scores: Int) { (texts.count, scores.count) }

    public init(_ jobs: [Job], profile: ResumeProfile?) {
        self.jobs = jobs
        matcher = profile.map(ResumeMatcher.init)
    }

    public func results(query: String, bestFirst: Bool, minimum: Int = 0,
                        order: ListingOrder = .original, filters: ResultFilters = ResultFilters(),
                        newOnly: Bool = false, hideClosed: Bool = false,
                        savedIDs: Set<String> = [], hiddenIDs: Set<String> = [],
                        hiddenOnly: Bool = false, favorites: Set<String>? = nil, now: Date = Date()) throws -> [Row] {
        try Task.checkCancellation()
        // Reuse the prior selection on backspace or when toggling a shortcut.
        // Date-dependent queries never enter either cache.
        if lastQuery != query, let hit = previous, hit.query == query {
            previous = lastQuery.map { ($0, positions) }
            positions = hit.indices
            lastQuery = query
            lastExamined = 0
        }
        if lastQuery != query {
            let filter = JobQuery(query, now: now)
            let narrow = lastQuery.map { canRefineJobQuery(query, from: $0) } ?? false
            let count = narrow ? positions.count : jobs.count
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if let old = lastQuery { previous = (old, positions) }
                positions = Array(jobs.indices)
                lastQuery = query
                lastExamined = 0
                filterPasses += 1
            } else {
                var found: [Int] = []
                // Sparse queries should not reserve space for every listing or
                // retain that unused capacity in the previous-selection cache.
                found.reserveCapacity(min(count, 256))
                for offset in 0..<count {
                    try Task.checkCancellation()
                    let i = narrow ? positions[offset] : offset
                    let job = jobs[i]
                    if filter.matches(job, text: {
                        if let cached = texts.value(at: i) { return cached }
                        let value = jobSearchText(job)
                        texts.insert(value, at: i)
                        return value
                    }) { found.append(i) }
                }
                lastExamined = count
                if let old = lastQuery { previous = (old, positions) }
                positions = found
                lastQuery = filter.timeSensitive ? nil : query
                filterPasses += 1
            }
        }
        let refining = filters != ResultFilters()
        var rows: [Row] = []
        if minimum == 0 { rows.reserveCapacity(positions.count) }
        for i in positions {
            try Task.checkCancellation()
            let job = jobs[i]
            if hiddenIDs.contains(job.id) != hiddenOnly { continue }
            if let favorites, !favorites.contains(job.company.trimmingCharacters(in: .whitespaces).lowercased()) { continue }
            if newOnly && !job.isNew { continue }
            if hideClosed && (job.closes ?? .distantFuture) < now { continue }
            if refining && !filters.matches(job, isSaved: filters.savedOnly && savedIDs.contains(job.id), now: now) { continue }
            if let matcher, scores[i] == nil { scores[i] = matcher.match(job).percent }
            if let value = scores[i], value < minimum { continue }
            rows.append(Row(job: job, percent: scores[i]))
        }
        // Stable ties retain the scan ranking. Unknown dates and times sort last.
        switch bestFirst ? ListingOrder.match : order {
        case .original: break
        case .match:
            if matcher != nil { rows.sort { ($0.percent ?? 0) > ($1.percent ?? 0) } }
        case .newest:
            rows.sort { ($0.job.posted ?? $0.job.firstSeen ?? .distantPast) > ($1.job.posted ?? $1.job.firstSeen ?? .distantPast) }
        case .pay: rows.sort { $0.job.payHourly > $1.job.payHourly }
        case .stars: rows.sort { $0.job.stars > $1.job.stars }
        case .quick:
            rows.sort { ($0.job.applyMins > 0 ? $0.job.applyMins : Int.max) < ($1.job.applyMins > 0 ? $1.job.applyMins : Int.max) }
        case .closing: rows.sort { ($0.job.closes ?? .distantFuture) < ($1.job.closes ?? .distantFuture) }
        case .company: rows.sort { $0.job.company.localizedCaseInsensitiveCompare($1.job.company) == .orderedAscending }
        }
        try Task.checkCancellation()
        return rows
    }
}

/// Main-thread list snapshot. Cache both positive and negative eligibility
/// checks by position so updated listings or duplicate IDs never share text.
public final class JobScopeIndex {
    private let source: [Job]
    private let states: Set<String>
    private enum Scope {
        case unchecked, excluded, original, adjusted(String)
    }
    private var scopes: [Scope]
    private var texts = SearchTextCache()
    private(set) var evaluatedCount = 0

    public init(jobs: [Job], selected: Set<String>) {
        source = jobs
        states = selected
        scopes = Array(repeating: .unchecked, count: jobs.count)
    }

    public func represents(_ jobs: [Job], selected: Set<String>) -> Bool {
        guard selected == states, source.count == jobs.count else { return false }
        // Retaining source keeps its buffer alive across copy-on-write mutations.
        return jobs.isEmpty || source.withUnsafeBufferPointer { original in
            jobs.withUnsafeBufferPointer { original.baseAddress == $0.baseAddress }
        }
    }

    public func scopedJob(at index: Int) -> Job? {
        if case .unchecked = scopes[index] {
            evaluatedCount += 1
            guard let value = matchingSearchScope(source[index], selected: states) else {
                scopes[index] = .excluded
                return nil
            }
            scopes[index] = value == source[index].scope ? .original : .adjusted(value)
        }
        switch scopes[index] {
        case .unchecked, .excluded: return nil
        case .original: return source[index]
        case .adjusted(let scope):
            var job = source[index]
            job.scope = scope
            return job
        }
    }

    public func searchText(at index: Int) -> String {
        if let text = texts.value(at: index) { return text }
        guard let job = scopedJob(at: index) else { return "" }
        let text = jobSearchText(job)
        texts.insert(text, at: index)
        return text
    }
}

public func dailyPickEligible(_ job: Job, quickOnly: Bool, now: Date) -> Bool {
    (job.closes ?? .distantFuture) >= now && (!quickOnly || effortOf(job).level == 1) && ghostHint(job, now: now) == nil
}

public func dailyPickScore(_ job: Job, verified: Bool, favorite: Bool, match: Int?, resumeSkills: [String]) -> Double {
    var score = job.stars * 2
    if job.isNew { score += 2 }
    if verified { score += 2 }
    if favorite { score += 2 }
    switch competition(job).level {
    case "Low": score += 2
    case "Medium": score += 1
    default: break
    }
    if ghostHint(job) != nil { score -= 4 }
    if let match { score += Double(match) / 10 }
    else if !resumeSkills.isEmpty {
        let skills = Set(resumeSkills)
        for skill in job.skills where skills.contains(skill) { score += 0.5 }
    }
    return score
}
