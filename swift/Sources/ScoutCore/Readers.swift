import Foundation

/// One posting as read from a hiring system or job board, before filtering.
public struct Raw: Sendable, Hashable {
    public var id: String
    public var title: String
    public var location = ""
    public var workplace = ""
    public var remote = false
    public var desc = ""
    public var posted: Date?
    public var url = ""
    public var pay = ""
    public init(id: String, title: String) { self.id = id; self.title = title }
}

/// Keep the first four selected categories stable, and rotate the remainder
/// on a UTC-day schedule so bounded API searches do not always omit the same
/// job types. Small selections retain their original ordering.
func prioritizedCategoryNames(_ selected: Set<String>, now: Date) -> [String] {
    let ordered = Categories.all.filter { selected.contains($0) }
    guard ordered.count > 8 else { return ordered }
    let primary = Array(ordered.prefix(4))
    let secondary = Array(ordered.dropFirst(4))
    let day = Int(floor(now.timeIntervalSince1970 / 86400))
    // Advance a whole four-category window, not just one slot per day.
    let shift = ((day % secondary.count + secondary.count) % secondary.count * 4) % secondary.count
    return primary + Array(secondary.dropFirst(shift)) + Array(secondary.prefix(shift))
}

/// What one search is looking for.
public final class ScanContext: @unchecked Sendable {
    public let cutoff: Date?
    public let cats: Set<String>
    public let now: Date
    let extra: Rx?
    let exclude: Rx?
    let senior: Bool
    let workModes: Set<WorkMode>
    let searchStateTerms: [String]
    let selectedStates: Set<String>
    let advancedFilters: AdvancedSearchFilters
    let words: [String]
    private let generalTerms: [String]
    private let localTerms: [String]
    private let targetedSourceTerms: [String]
    private let customTerms: Set<String>
    private let arrangementTerms: Set<String>
    let trustedEmployerNames: Set<String>
    let directLinks = DirectLinkMemo()
    // Detail requests are bounded separately from source discovery and the shared per-host network cap.
    let detailConcurrency: Int
    let boardLinkConcurrency: Int
    var workdayQueryConcurrency: Int { detailConcurrency }
    var keywordQueryConcurrency: Int { detailConcurrency == 4 ? 1 : detailConcurrency == 8 ? 4 : 3 }
    private let employerTermCache = Locked([Int: [String]]())
    private let titleMemo = TitleCategoryMemo()
    private let cleanTitleMemo = Locked([String: String]())
    private let latestPosting: Date
    let requiredPosting: [Rx]
    let excludedPosting: Rx?
    let matchAllPosting: Bool
    let requirePostingDate: Bool

    public init(settings st: Settings, now: Date = Date()) {
        Home.set(st.homeState)
        detailConcurrency = st.searchSpeed == "gentle" ? 4 : st.searchSpeed == "fast" ? 8 : 6
        // Board links often span different employer domains. Net retains its per-host cap.
        boardLinkConcurrency = st.searchSpeed == "fast" ? 24 : 16
        workModes = st.workModes
        selectedStates = st.searchStates
        advancedFilters = AdvancedSearchFilters(st)
        trustedEmployerNames = Set(st.trustCompanies.map { $0.trimmed.lowercased() })
        let orderedStates = prioritizedSearchStates(st, now: now)
        // Give distinct states a chance before spending more requests on aliases.
        searchStateTerms = orderedStates.map { Home.nameOf($0) } + orderedStates
        self.now = now
        latestPosting = now.addingTimeInterval(2 * 86400)
        let selectedCats = Set(st.categories)
        cats = selectedCats
        cutoff = (st.days >= 365 || st.days <= 0) ? nil : Calendar.current.date(byAdding: .day, value: -st.days, to: now)
        extra = wordsRegex(st.extraKeywords)
        exclude = wordsRegex(st.excludeWords)
        senior = st.includeSenior
        requiredPosting = postingPhrases(st.requiredPostingPhrases).compactMap { wordsRegex([$0]) }
        excludedPosting = wordsRegex(postingPhrases(st.excludedPostingPhrases))
        matchAllPosting = st.matchAllPostingPhrases
        requirePostingDate = st.requirePostingDate
        // Explicit keywords deserve priority. Interleave category terms in display order,
        // rather than letting the category classifier's specificity order dominate API searches.
        let categoryOrder = prioritizedCategoryNames(selectedCats, now: now)
        let selected = categoryOrder.compactMap { name in catDefs.first { $0.name == name } }
        let depth = selected.map { $0.terms.count }.max() ?? 0
        var ordered = st.extraKeywords.map { $0.trimmed }.filter { !$0.isEmpty }
        customTerms = Set(ordered.map { $0.lowercased() })
        // Preserve the canonical first term for the four core occupations.
        // For broad searches, rotate the aliases of other selected categories
        // so a capped API can discover alternate employer wording over time.
        let day = Int(floor(now.timeIntervalSince1970 / 86400))
        for i in 0..<depth {
            for (index, def) in selected.enumerated() where i < def.terms.count {
                let count = def.terms.count
                let offset = selected.count > 8 && index >= 4 ? (day % count + count) % count : 0
                ordered.append(def.terms[(i + offset) % count])
            }
        }
        var seen = Set<String>()
        let roleWords = ordered.filter { seen.insert($0.lowercased()).inserted }
        words = roleWords
        var arrangements: [String] = []
        if st.workModes.contains(.remote) { arrangements.append("remote") }
        if st.workModes.contains(.hybrid) { arrangements.append("hybrid") }
        if st.workModes.contains(.office) { arrangements.append("on-site") }
        var generalSeen = Set<String>()
        let general = (arrangements + roleWords + (st.workModes.contains(.remote) ? ["work from home"] : []))
            .filter { generalSeen.insert($0.lowercased()).inserted }
        let generic = Set(["remote", "hybrid", "on-site", "onsite", "work from home"])
        arrangementTerms = generic
        let local = roleWords.filter { !generic.contains($0.lowercased()) }
        generalTerms = general
        localTerms = local
        if selectedCats.count <= 8, !local.isEmpty {
            let first = Array(local.prefix(2))
            targetedSourceTerms = first + general.filter { generic.contains($0.lowercased()) } + Array(local.dropFirst(first.count))
        } else {
            targetedSourceTerms = general
        }
    }

    func terms(_ max: Int) -> [String] {
        guard max > 0 else { return [] }
        return Array(generalTerms.prefix(max))
    }

    /// Keyword-only terms for boards that already apply a geographic filter.
    /// Do not spend local search slots on generic arrangement labels.
    func localBoardTerms(_ max: Int) -> [String] {
        guard max > 0 else { return [] }
        return Array(localTerms.prefix(max))
    }

     /// Distribute secondary role keywords across nonlocal boards (and broad local selections)
    /// instead of using the same truncated prefix on every endpoint. Explicit
    /// keywords and the first two ordinary role terms remain prioritized.
    func boardTerms(_ max: Int, source: String, local: Bool) -> [String] {
        guard max > 0 else { return [] }
        let all = local ? localTerms : targetedSourceTerms
        guard all.count > max, cats.count > 8 || (!local && !localTerms.isEmpty) else { return Array(all.prefix(max)) }
        var anchorEnd = 0
        var roles = 0
        for term in all {
            let lower = term.lowercased()
            if customTerms.contains(lower) || arrangementTerms.contains(lower) {
                anchorEnd += 1
            } else if roles < 2 {
                roles += 1
                anchorEnd += 1
            } else { break }
        }
        let prefix = all.prefix(anchorEnd)
        guard prefix.count < max else { return Array(prefix.prefix(max)) }
        let tailCount = all.count - anchorEnd
        guard tailCount > 0 else { return Array(prefix) }
        // Stable across processes; Swift's randomized hashValue is unsuitable.
        let seed = source.lowercased().utf8.reduce(UInt64(14695981039346656037)) {
            ($0 ^ UInt64($1)) &* 1099511628211
        }
        let offset = Int(seed % UInt64(tailCount))
        var result = Array(prefix)
        result.reserveCapacity(max)
        // Materialize only the requested rotated terms, not the entire tail.
        for index in 0..<min(max - prefix.count, tailCount) {
            result.append(all[anchorEnd + (offset + index) % tailCount])
        }
        return result
    }

    /// Employer APIs often have no separate state filter. Supplement ordinary
    /// role terms with the selected state without replacing the ordinary search.
    func employerTerms(_ max: Int) -> [String] {
        if let hit = employerTermCache.with({ $0[max] }) { return hit }
        let terms = makeEmployerTerms(max)
        employerTermCache.with { if $0.count < 32 { $0[max] = terms } }
        return terms
    }

    private func makeEmployerTerms(_ max: Int) -> [String] {
        guard max > 0 else { return [] }
        let general = Array(targetedSourceTerms.prefix(max))
        guard workModes.contains(.hybrid) || workModes.contains(.office), max >= 4 else { return general }
        // Interleave geography with role queries rather than spending a large
        // consecutive block of the request budget on location-only searches.
        let stateBudget = Swift.max(2, max / 3)
        let stateTerms = searchStateTerms.prefix(stateBudget)
        var merged: [String] = []
        var seen = Set<String>()
        func append(_ term: String) {
            if !term.isEmpty && seen.insert(term.lowercased()).inserted { merged.append(term) }
        }
        // The leading role term (including custom terms) must survive even
        // when all three work arrangements are selected.
        if let first = localTerms.first { append(first) }
        let initial = min(3, general.count)
        for term in general.prefix(initial) { append(term) }
        var nextRole = initial
        for state in stateTerms {
            if merged.count >= max { break }
            append(state)
            if merged.count >= max { break }
            while nextRole < general.count {
                let count = merged.count
                append(general[nextRole])
                nextRole += 1
                if merged.count > count { break }
            }
        }
        for term in general.dropFirst(nextRole) {
            if merged.count >= max { break }
            append(term)
        }
        return Array(merged.prefix(max))
    }

    /// Reuse title normalization across duplicate postings in the same scan.
    func cleanedTitle(_ title: String) -> String {
        if let hit = cleanTitleMemo.with({ $0[title] }) { return hit }
        let value = cleanTitle(title)
        cleanTitleMemo.with { if $0.count < 8192 { $0[title] = value } }
        return value
    }

    /// A title's job type using the built-in rules plus your own words.
    func category(_ t: String) -> String? {
        titleMemo.value(for: t) { classifyTitle(t) }
    }

    private func classifyTitle(_ t: String) -> String? {
        let normalized = normalizedCategoryTitle(t)
        if let ex = exclude, ex.matches(t) || (normalized != t && ex.matches(normalized)) { return nil }
        guard titleAllowedForSearch(normalized, includeSenior: senior) else { return nil }
        if cats.contains(Cat.callCenter), explicitContactCenterTitle.matches(normalized) { return Cat.callCenter }
        func matches(_ def: CatDef) -> Bool {
            def.re.matches(normalized) || (normalized != t && def.re.matches(t))
        }
        if let c = catDefs.first(where: matches)?.name {
            if cats.contains(c) { return c }
            // Newly added opt-in specialties must not remove roles that previously
            // matched a selected legacy category.
            // Search the earlier category tiers when a new specialized match
            // is not enabled, without changing legacy first-match semantics.
            if specializedCatDefs.contains(where: { $0.name == c }),
               let expanded = expandedCatDefs.first(where: matches), cats.contains(expanded.name) {
                return expanded.name
            }
            if specializedCatDefs.contains(where: { $0.name == c }) || expandedCatDefs.contains(where: { $0.name == c }) {
                if let legacy = legacyCatDefs.first(where: matches), cats.contains(legacy.name) {
                    return legacy.name
                }
            }
            // Only recover explicit overlapping legacy roles. Licensed and
            // specialized/local occupations retain their established behavior.
            if c != Cat.clinical, legacyCatDefs.contains(where: { $0.name == c }),
               let alternative = explicitSecondaryRoles.first(where: {
                   cats.contains($0.name) && $0.re.matches(normalized)
               }) {
                return alternative.name
            }
        }
        // A custom keyword can match a title belonging to an unselected built-in category.
        // Exclusions, senior preferences and unpaid/intern filters still take precedence.
        if let x = extra, x.matches(t) || (normalized != t && x.matches(normalized)) { return Cat.extra }
        return nil
    }

    /// Cheap check before fetching a job's details.
    func wantTitle(_ t: String) -> Bool {
        guard let c = category(t) else { return false }
        return cats.contains(c) || c == Cat.extra
    }

    func postingFilterReason(title: String, description: String, posted: Date?) -> String? {
        if requirePostingDate && posted == nil { return "posting date not stated" }
        guard !requiredPosting.isEmpty || excludedPosting != nil else { return nil }
        let text = title + " " + description
        if excludedPosting?.matches(text) == true { return "excluded posting phrase" }
        if !requiredPosting.isEmpty {
            let matches = matchAllPosting ? requiredPosting.allSatisfy { $0.matches(text) } : requiredPosting.contains { $0.matches(text) }
            if !matches { return "required posting phrase not found" }
        }
        return nil
    }

    func recent(_ d: Date?) -> Bool {
        guard let d else { return true }
        // Tolerate time-zone and feed clock differences, but not impossible future postings.
        guard d <= latestPosting else { return false }
        guard let cutoff else { return true }
        return d >= cutoff
    }
}

/// A bounded, per-search title cache. Both accepted and rejected titles are
/// deterministic under a ScanContext's immutable settings. Compute misses
/// outside the lock, so unrelated titles never block on regular expressions.
final class TitleCategoryMemo: @unchecked Sendable {
    private enum Entry { case match(String), rejected }
    private let lock = NSLock()
    private var entries: [String: Entry] = [:]
    private let capacity: Int
    init(capacity: Int = 8192) { self.capacity = max(0, capacity) }

    func value(for title: String, compute: () -> String?) -> String? {
        if let entry = lock.withLock({ entries[title] }) {
            switch entry {
            case .match(let category): return category
            case .rejected: return nil
            }
        }
        let result = compute()
        lock.withLock {
            if entries.count < capacity {
                entries[title] = result.map { .match($0) } ?? .rejected
            }
        }
        return result
    }
}

func postingPhrases(_ text: String) -> [String] {
    text.components(separatedBy: CharacterSet(charactersIn: ",;\n")).map { $0.trimmed }.filter { !$0.isEmpty }
}

/// Match literal custom phrases, including punctuation-bearing skills such as
/// C++, C# and .NET. Allow spaces and common hyphens between words without
/// treating user-provided punctuation as executable regular expressions.
func wordsRegex(_ words: [String]) -> Rx? {
    let parts = words.map { $0.trimmed }.filter { !$0.isEmpty }.map { word in
        let tokens = word.split(whereSeparator: { $0.isWhitespace || "-–—‑".contains($0) })
        guard !tokens.isEmpty else { return NSRegularExpression.escapedPattern(for: word) }
        // Preserve punctuation at the ends of a literal term (e.g. "-").
        if word.first.map({ "-–—‑".contains($0) }) == true || word.last.map({ "-–—‑".contains($0) }) == true {
            return NSRegularExpression.escapedPattern(for: word)
        }
        return tokens.map { NSRegularExpression.escapedPattern(for: String($0)) }
            .joined(separator: #"[\s\-–—‑]+"#)
    }
    return parts.isEmpty ? nil : Rx(#"(?i)(?<![\p{L}\p{N}_])(?:"# + parts.joined(separator: "|") + #")(?![\p{L}\p{N}_])"#)
}

let reStrongRemote = Rx(#"(?i)(fully remote|100% remote|remote position|remote role|remote opportunity|work remotely from anywhere|this (role|position|job) is (a )?(fully )?remote|work[- ]from[- ]home (position|role|opportunity)|remote work from home|position is remote|telecommute)"#)

public typealias Progress = @Sendable (String) -> Void
public typealias Reader = @Sendable (ScanContext, String, @escaping Progress) async throws -> [Raw]

/// Every hiring system JobPerch can read.
public let readers: [String: Reader] = [
    "Workday": readWorkday, "Greenhouse": readGreenhouse, "Lever": readLever, "Ashby": readAshby,
    "SmartRecruiters": readSmartRecruiters, "Oracle": readOracle, "Eightfold": readEightfold, "UKG": readUKG,
    "Paylocity": readPaylocity, "Rippling": readRippling, "iCIMS": readICIMS, "Phenom": readPhenom, "Radancy": readRadancy,
    "Workable": readWorkable, "Jobvite": readJobvite, "BambooHR": readBambooHR, "Breezy": readBreezy, "Recruitee": readRecruitee,
    "Careers page": readCareersPage,   // any site with standard JobPosting data, whatever system it runs
]

/// Runs `body` for 0..<n with at most `limit` at a time.
func parallel(_ limit: Int, _ n: Int, _ body: @escaping @Sendable (Int) async -> Void) async {
    guard limit > 0, n > 0, !Task.isCancelled else { return }
    await withTaskGroup(of: Void.self) { g in
        var next = 0
        for _ in 0..<min(limit, n) {
            if Task.isCancelled { break }
            let i = next; next += 1
            g.addTask { if !Task.isCancelled { await body(i) } }
        }
        while await g.next() != nil {
            if next < n && !Task.isCancelled { let i = next; next += 1; g.addTask { if !Task.isCancelled { await body(i) } } }
        }
    }
}

/// A small thread-safe box for collecting results from parallel tasks.
final class Locked<T>: @unchecked Sendable {
    private var value: T
    private let lock = NSLock()
    init(_ v: T) { value = v }
    func with<R>(_ f: (inout T) -> R) -> R { lock.lock(); defer { lock.unlock() }; return f(&value) }
    var get: T { with { $0 } }
}

// MARK: - Detection

let detectPatterns: [(ats: String, re: Rx)] = [
    ("Workday", Rx(#"https?://[a-z0-9-]+\.wd\d+\.myworkdayjobs\.com/[A-Za-z0-9_\-/]+|https?://wd\d+\.myworkdaysite\.com/[a-z]{2}-[A-Z]{2}/recruiting/[A-Za-z0-9_\-]+/[A-Za-z0-9_\-]+"#)),
    ("Greenhouse", Rx(#"https?://(?:job-)?boards(?:-api)?\.greenhouse\.io/(?:v1/boards/|embed/job_board\?for=)?[A-Za-z0-9_\-]+"#)),
    ("Lever", Rx(#"https?://jobs\.lever\.co/[A-Za-z0-9_\-.]+"#)),
    ("Ashby", Rx(#"https?://jobs\.ashbyhq\.com/[A-Za-z0-9_\-.%]+"#)),
    ("SmartRecruiters", Rx(#"https?://(?:jobs|careers)\.smartrecruiters\.com/[A-Za-z0-9_\-]+"#)),
    ("Oracle", Rx(#"https?://[a-z0-9.\-]+\.oraclecloud\.com/hcmUI/CandidateExperience/[a-z]{2}/sites/[A-Za-z0-9_]+"#)),
    ("Eightfold", Rx(#"https?://[a-z0-9.\-]+\.eightfold\.ai/careers\?[^"' ]*domain=[a-z0-9.\-]+"#)),
    ("UKG", Rx(#"https?://(?:recruiting\d*\.ultipro\.com|[a-z0-9\-]+\.rec\.pro\.ukg\.net)/[A-Z0-9]+/JobBoard/[a-f0-9\-]{36}"#)),
    ("Paylocity", Rx(#"https?://(?:[a-z0-9]+)?recruiting\.paylocity\.com/recruiting/jobs/All/[a-f0-9\-]{36}"#)),
    ("Rippling", Rx(#"https?://ats\.rippling\.com/[A-Za-z0-9_\-]+"#)),
    ("iCIMS", Rx(#"https?://[a-z0-9\-]+\.icims\.com"#)),
] + moreDetectPatterns

/// Which hiring system a careers link uses: (system, link to read, problem).
public func detectATS(_ link: String) async -> (ats: String, url: String, problem: String) {
    for p in detectPatterns { if let m = p.re.first(link) { return (p.ats, m, "") } }
    guard let u = URL(string: link), let host = u.host else { return ("", "", "link isn't a web address") }
    let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
    if host.contains("eightfold") || (q.contains { $0.name == "domain" && !($0.value ?? "").isEmpty } && u.path.contains("/careers")) {
        return ("Eightfold", link, "")
    }
    let page: String
    do { page = try await Net.text(link) } catch { return ("", "", "careers page didn't load (\(error.localizedDescription))") }
    if page.contains("phApp.ddo") || page.contains("phenompeople") { return ("Phenom", phenomBase(link), "") }
    if u.path.contains("search-jobs") || page.contains("/search-jobs/results") || page.contains("tmpwebeng") || page.contains("radancy") {
        return ("Radancy", "\(u.scheme ?? "https")://\(host)", "")
    }
    if let a = scanPageForATS(page) { return (a.0, a.1, "") }
    // One level deeper: careers home pages often link to a "search jobs" page or embed the list in a frame.
    for next in jobPageLinks(page, base: u) {
        guard let sub = try? await Net.text(next) else { continue }
        if sub.contains("phApp.ddo") { return ("Phenom", phenomBase(next), "") }
        if let a = scanPageForATS(sub) { return (a.0, a.1, "") }
    }
    // Any other system: read the standard job data careers sites publish for Google, if this one does.
    if let list = await careersPageLink(link, page: page) { return ("Careers page", list, "") }
    return ("", "", "uses a careers system this app can't read yet")
}

func scanPageForATS(_ page: String) -> (String, String)? {
    for p in detectPatterns { if let m = p.re.first(page) { return (p.ats, m) } }
    return nil
}

private let reHref = Rx(#"(?i)(?:href|src)\s*=\s*["']([^"'#]+)["']"#)
private let reJobWords = Rx(#"(?i)(search[-_]?jobs|job[-_]?search|jobs?/search|open[-_]?(positions|roles|jobs)|current[-_]?openings|all[-_]?jobs|view[-_]?jobs|/jobs/?$|/careers/?(jobs|search|openings)|join[-_]?us|opportunities)"#)

/// Up to 4 links on a careers page that probably lead to the job list.
func jobPageLinks(_ page: String, base: URL) -> [String] {
    var out: [String] = [], seen = Set<String>()
    for g in reHref.allGroups(page) {
        guard let abs = URL(string: unescapeHTML(g[1].trimmed), relativeTo: base)?.absoluteURL,
              let scheme = abs.scheme, scheme == "https" || scheme == "http" else { continue }
        if !reJobWords.matches(abs.path) && !(abs.host ?? "").lowercased().contains("jobs") { continue }
        let s = abs.absoluteString
        if seen.contains(s) || s == base.absoluteString || [".css", ".js", ".png"].contains(where: { abs.path.hasSuffix($0) }) { continue }
        seen.insert(s); out.append(s)
        if out.count == 4 { break }
    }
    return out
}

func pathParts(_ link: String) -> [String] {
    (URL(string: link)?.path ?? "").split(separator: "/").map(String.init)
}

func queryValue(_ link: String, _ name: String) -> String {
    URLComponents(string: link)?.queryItems?.first { $0.name == name }?.value ?? ""
}

/// The part of a link's path after `after` (or the first part), or a ?for= value.
func lastPathPart(_ link: String, after: String = "") -> String {
    let f = queryValue(link, "for")
    if !f.isEmpty { return f }
    let parts = pathParts(link)
    if !after.isEmpty, let i = parts.firstIndex(of: after), i + 1 < parts.count { return parts[i + 1] }
    return parts.first ?? ""
}

// MARK: - Workday

struct WorkdaySite { let host, tenant, site, publicBase: String }

func parseWorkday(_ link: String) throws -> WorkdaySite {
    guard let u = URL(string: link), let host = u.host else { throw ReplyError() }
    let parts = pathParts(link)
    if host.contains("myworkdaysite.com") {
        if let i = parts.firstIndex(of: "recruiting"), i + 2 < parts.count {
            return WorkdaySite(host: host, tenant: parts[i + 1], site: parts[i + 2], publicBase: "https://\(host)/en-US/recruiting/\(parts[i + 1])/\(parts[i + 2])")
        }
        throw ReplyError()
    }
    let tenant = String(host.split(separator: ".").first ?? "")
    let isLang = Rx(#"^[a-z]{2}-[A-Z]{2}$"#)
    guard let site = parts.first(where: { !isLang.matches($0) }) else { throw ReplyError() }
    return WorkdaySite(host: host, tenant: tenant, site: site, publicBase: "https://\(host)/en-US/\(site)")
}

/// Authorization and rate-limit responses apply to the endpoint, not a keyword.
func shouldStopEmployerQueries(_ error: Error) -> Bool {
    guard let http = error as? HTTPError else { return false }
    return [401, 403, 429].contains(http.code)
}

/// Probe the endpoint first, then fetch independent keyword pages in bounded
/// batches. Merge in query order so duplicate posting precedence stays stable.
func employerKeywordPages<T: Sendable>(_ queries: [String], concurrency: Int, deadline: Date,
                                        onStop: (@Sendable () -> Void)? = nil,
                                        fetch: @escaping @Sendable (String) async throws -> [T]) async throws -> [T] {
    var pages: [Int: [T]] = [:]
    var firstError: Error?
    var next = 0
    var successful = false
    // Probe the endpoint sequentially before opening a bounded sliding window.
    @Sendable func request(_ index: Int) async -> (Int, Result<[T], Error>) {
        do {
            try Task.checkCancellation()
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { throw TimeoutError() }
            let page = try await withTimeout(min(8, remaining)) { try await fetch(queries[index]) }
            return (index, .success(page))
        } catch { return (index, .failure(error)) }
    }
    while next < queries.count && !successful && deadline.timeIntervalSinceNow > 0 {
        try Task.checkCancellation()
        let (index, reply) = await request(next)
        next += 1
        switch reply {
        case .success(let rows): pages[index] = rows; successful = true
        case .failure(let error):
            if firstError == nil { firstError = error }
            if shouldStopEmployerQueries(error) { onStop?(); throw error }
        }
    }
    if successful {
        await withTaskGroup(of: (Int, Result<[T], Error>).self) { group in
            var halted = false
            for _ in 0..<min(max(1, concurrency), queries.count - next) {
                guard deadline.timeIntervalSinceNow > 0, !Task.isCancelled else { break }
                let index = next
                next += 1
                group.addTask { await request(index) }
            }
            while let (index, reply) = await group.next() {
                switch reply {
                case .success(let rows): pages[index] = rows
                case .failure(let error):
                    if shouldStopEmployerQueries(error), !halted {
                        halted = true
                        onStop?()
                        group.cancelAll()
                    }
                }
                if !halted, !Task.isCancelled, next < queries.count, deadline.timeIntervalSinceNow > 0 {
                    let index = next
                    next += 1
                    group.addTask { await request(index) }
                }
            }
        }
    }
    try Task.checkCancellation()
    if !successful, let firstError { throw firstError }
    return pages.keys.sorted().flatMap { pages[$0] ?? [] }
}

/// Preserve query priority while paging only searches whose previous page was full.
func workdayNextQueries(_ queries: [String], full: Set<String>) -> [String] {
    queries.filter { full.contains($0) }
}

@Sendable func readWorkday(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let w = try parseWorkday(link)
    let api = "https://\(w.host)/wday/cxs/\(w.tenant)/\(w.site)"
    let seen = Locked([String: J]())
    let pagingDeadline = Date().addingTimeInterval(22)
    let haltQueries = Locked(false)
    @Sendable func search(_ q: String, _ pg: Int) async throws -> Int {
        let body: [String: Any] = ["appliedFacets": [String: Any](), "limit": 20, "offset": pg * 20, "searchText": q]
        let remaining = pagingDeadline.timeIntervalSinceNow
        guard remaining > 0, !haltQueries.get else { throw TimeoutError() }
        let res: J
        do {
            res = try await withTimeout(min(8, remaining)) {
                try await Net.postJSON(api + "/jobs", body: body, headers: ["Accept": "application/json"])
            }
        } catch {
            if shouldStopEmployerQueries(error) { haltQueries.with { $0 = true } }
            throw error
        }
        guard res["jobPostings"].isArray else { throw ReplyError() }
        let posts = res["jobPostings"].array
        let keyed = posts.compactMap { p -> (String, J)? in
            let path = p["externalPath"].string
            return path.isEmpty ? nil : (path, p)
        }
        seen.with { s in for (path, p) in keyed { s[path] = p } }
        return posts.count
    }
    // A failed keyword should not prevent every other keyword from being searched.
    // First establish that the employer endpoint responds, with bounded fallback.
    let queries = sc.employerTerms(24)
    guard !queries.isEmpty else { return [] }
    var firstPage: (String, Int)?
    var firstError: Error?
    var attempted = Set<String>()
    for q in queries.prefix(3) {
        try Task.checkCancellation()
        attempted.insert(q)
        do {
            let count = try await search(q, 0)
            firstPage = (q, count)
            break
        } catch {
            try Task.checkCancellation()
            if shouldStopEmployerQueries(error) { throw error }
            if firstError == nil { firstError = error }
        }
    }
    guard let (first, n) = firstPage else { throw firstError ?? ReplyError() }
    let firstPageCounts = Locked([first: n])
    let remaining = queries.filter { !attempted.contains($0) }
    let queryConcurrency = sc.workdayQueryConcurrency
    await parallel(queryConcurrency, remaining.count) { i in
        if Task.isCancelled { return }
        let q = remaining[i]
        if let count = try? await search(q, 0) {
            firstPageCounts.with { $0[q] = count }
        }
    }
    // A full first page can hide more matches for ANY keyword, not just "remote".
    // Bound additional requests per employer and favor breadth over depth.
    let pageCounts = firstPageCounts.get
    var active = queries.filter { (pageCounts[$0] ?? 0) >= 20 }
    var budget = 24
    for page in 1..<8 {
        if active.isEmpty || budget <= 0 || Date() >= pagingDeadline || haltQueries.get || Task.isCancelled { break }
        let batch = Array(active.prefix(budget))
        budget -= batch.count
        let full = Locked(Set<String>())
        await parallel(queryConcurrency, batch.count) { i in
            let q = batch[i]
            if let count = try? await search(q, page), count >= 20 {
                full.with { $0.insert(q) }
            }
        }
        active = workdayNextQueries(batch, full: full.get)
    }

    var cands: [(String, J, Date?)] = []
    for (path, p) in seen.get where sc.wantTitle(p["title"].string) {
        let posted = parseWorkdayPosted(p["postedOn"].string, now: sc.now)
        if sc.recent(posted) { cands.append((path, p, posted)) }
    }
    let out = Locked([Raw]())
    let fixedCands = cands.sorted { a, b in
        let aDate = a.2 ?? .distantPast, bDate = b.2 ?? .distantPast
        if aDate != bDate { return aDate > bDate }
        return a.0 < b.0
    }
    await parallel(sc.detailConcurrency, fixedCands.count) { i in
        let (path, p, postedOn) = fixedCands[i]
        progress(p["title"].string)
        guard let d = try? await Net.cachedJSON(api + path, headers: ["Accept": "application/json"]) else { return }
        let info = d["jobPostingInfo"]
        var loc = combinedPostingLocations(info["location"].string, info["additionalLocations"].array.map { $0.string })
        if loc.isEmpty { loc = p["locationsText"].string }
        let desc = stripHTML(info["jobDescription"].string)
        guard !desc.trimmed.isEmpty else { return }
        var posted = postedOn
        if posted == nil { posted = parseAnyTime(info["startDate"].string) }
        let ext = info["externalUrl"].string
        var r = Raw(id: "wd:\(w.tenant):\(path)", title: p["title"].string)
        r.location = loc
        r.workplace = info["remoteType"].string.isEmpty ? p["remoteType"].string : info["remoteType"].string
        r.remote = reStrongRemote.matches(desc) || r.workplace.lowercased().contains("remote")
        r.desc = desc; r.posted = posted
        r.url = ext.isEmpty ? w.publicBase + path : ext
        out.with { $0.append(r) }
    }
    return out.get
}
