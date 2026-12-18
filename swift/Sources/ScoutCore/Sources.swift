import Foundation

/// A job board described as data, so new boards can be added from the shared list without an app update.
///
/// `url` placeholders: `{q}` a search word, `{page}` a page number, `{days}` your date range,
/// `{setting:name}` a key from Settings (e.g. `{setting:adzunaKey}`).
/// Field values are dotted paths into each item (`company.display_name`, `locations.*.name`),
/// or `=text` for a fixed value. For RSS, item fields are the tag names.
public struct SourceSpec: Codable, Hashable, Sendable {
    public var name: String
    public var kind: String?                  // json (default) | rss | post-json
    public var url: String
    public var queries: [String]?             // values for {q}; "@terms" = your job types' search words
    public var termsMax: Int?                 // how many search words when using @terms
    public var queryPrefix: String?           // e.g. "remote " in front of each word
    public var rawQueries: Bool?              // queries are already URL-encoded (e.g. "search=data%20entry")
    public var pages: [Int]?                  // values for {page}
    public var body: String?                  // JSON body template for post-json
    public var headers: [String: String]?
    public var items: String?                 // dotted path to the list of jobs (none = the reply itself)
    public var skip: Int?                     // skip the first n items (e.g. a notice)
    public var fields: [String: String]
    public var requires: [String]?            // settings that must be filled in (e.g. "adzunaKey")
    public var remote: Bool?                  // listings are all remote (default true)
    public var locationPrefix: String?        // e.g. "Remote - "
    public var defaultLocation: String?
    public var companyFromTitle: Bool?        // RSS titles like "Company: Job title"
    public var titleFormat: String?           // "title at company" for titles like "Support Rep at Acme"
    public var payPeriod: String?             // period for payMin/payMax when the item has none
    public var ignorePayIf: String?           // field that, when true/1, means pay is only an estimate
    public var isEmployerSite: Bool?          // links already go to the employer's own application (e.g. USAJOBS)
    public var enabled: Bool?
    public var note: String?

    public var localOnly: Bool?
    public var remoteQueryOnly: Bool?
    public func credentialsConfigured(_ settings: Settings) -> Bool {
        let values = settingsValues(settings)
        return (requires ?? []).allSatisfy { !(values[$0] ?? "").isEmpty }
    }

    public func supports(_ modes: Set<WorkMode>) -> Bool {
        if localOnly == true { return modes.contains(.office) || modes.contains(.hybrid) }
        if remoteQueryOnly == true { return modes.contains(.remote) }
        return !isRemote || modes.contains(.remote)
    }
    var isRemote: Bool { remote ?? true }
}

/// One listing from a job board.
public struct BoardJob: Sendable, Hashable {
    public var raw: Raw
    public var company: String
    public var source: String
    public var retrievedAt: Date? = nil
}

/// Compile the catalog's field paths once per board, not once per posting.
struct BoardFieldPath: Sendable {
    private enum Part: Sendable { case key(String), index(Int), wildcard }
    private let parts: [Part]
    private let expands: Bool
    init(_ path: String) {
        parts = path.split(separator: ".").map { part in
            if part == "*" { return .wildcard }
            if let index = Int(part) { return .index(index) }
            return .key(String(part))
        }
        expands = parts.contains { if case .wildcard = $0 { return true }; return false }
    }
    func value(in item: J) -> J {
        if !expands {
            var current = item
            for part in parts {
                switch part {
                case .key(let key): current = current[key]
                case .index(let index): current = current[index]
                case .wildcard: break
                }
            }
            return current
        }
        var nodes = [item]
        for part in parts {
            switch part {
            case .wildcard: nodes = nodes.flatMap { $0.array }
            case .index(let index): nodes = nodes.map { $0[index] }
            case .key(let key): nodes = nodes.map { $0[key] }
            }
        }
        if nodes.count == 1 { return nodes[0] }
        return J(nodes.map { str($0) }.filter { !$0.isEmpty }.joined(separator: "; "))
    }
}

/// A valid empty array means no postings; a missing or malformed array means incomplete coverage.
func boardResponseItems(_ response: J, items: String) throws -> [J] {
    // Unlike scalar display fields, a posting collection must preserve JSON
    // objects when a catalog path traverses multiple nested arrays.
    var nodes = [response]
    for component in items.split(separator: ".").map(String.init) {
        if component == "*" {
            guard nodes.allSatisfy({ $0.isArray }) else { throw ReplyError() }
            nodes = nodes.flatMap { $0.array }
        } else if let index = Int(component) {
            guard index >= 0, nodes.allSatisfy({ $0.isArray && $0.array.indices.contains(index) }) else { throw ReplyError() }
            nodes = nodes.map { $0[index] }
        } else {
            nodes = nodes.map { $0[component] }
        }
    }
    guard nodes.allSatisfy({ $0.isArray }) else { throw ReplyError() }
    return nodes.flatMap { $0.array }
}

struct BoardFieldReader: Sendable {
    private enum Field: Sendable { case literal(String), alternatives([BoardFieldPath]) }
    private let fields: [String: Field]
    init(_ mappings: [String: String]) {
        fields = mappings.mapValues { path in
            if path.hasPrefix("=") { return .literal(String(path.dropFirst())) }
            return .alternatives(path.split(separator: "|").map { BoardFieldPath(String($0)) })
        }
    }
    func value(_ item: J, _ name: String) -> J {
        guard let field = fields[name] else { return J(nil) }
        switch field {
        case .literal(let text): return J(text)
        case .alternatives(let paths):
            for path in paths {
                let value = path.value(in: item)
                if !str(value).isEmpty { return value }
            }
            return J(nil)
        }
    }
}

private func fill(_ t: String, q: String, page: Int, settings: Settings, days: Int, encode: Bool = true, rawQ: Bool = false) -> String {
    let enc: (String) -> String = { encode ? ($0.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? $0) : $0 }
    var s = t.replacingOccurrences(of: "{state}", with: enc(settings.searchStateName))
    s = s.replacingOccurrences(of: "{q}", with: rawQ ? q : enc(q))
    s = s.replacingOccurrences(of: "{page}", with: String(page))
    s = s.replacingOccurrences(of: "{days}", with: String(days))
    let mirror = settingsValues(settings)
    for (k, v) in mirror { s = s.replacingOccurrences(of: "{setting:\(k)}", with: enc(v)) }
    return s
}

/// JSON body templates contain string placeholders. Escape the values without changing the JSON structure.
func boardBody(_ template: String, q: String, page: Int, settings: Settings, days: Int) throws -> Data {
    func escaped(_ value: String) throws -> String {
        let data = try JSONEncoder().encode(value)
        return String(String(decoding: data, as: UTF8.self).dropFirst().dropLast())
    }
    var values = ["q": q, "state": settings.searchStateName, "page": String(page), "days": String(days)]
    for (key, value) in settingsValues(settings) { values["setting:" + key] = value }
    // Split the original template into placeholders so substituted text is never interpreted again.
    let pattern = try NSRegularExpression(pattern: #"\{(q|state|page|days|setting:[A-Za-z0-9]+)\}"#)
    var result = ""
    var cursor = template.startIndex
    for match in pattern.matches(in: template, range: NSRange(template.startIndex..., in: template)) {
        guard let whole = Range(match.range, in: template), let key = Range(match.range(at: 1), in: template) else { continue }
        result += String(template[cursor..<whole.lowerBound])
        result += try escaped(values[String(template[key])] ?? "")
        cursor = whole.upperBound
    }
    result += String(template[cursor...])
    let data = Data(result.utf8)
    guard (try JSONSerialization.jsonObject(with: data)) is [String: Any] else { throw ReplyError() }
    return data
}

func settingsValues(_ st: Settings) -> [String: String] {
    ["usajobsKey": st.usajobsKey, "usajobsEmail": st.usajobsEmail, "adzunaId": st.adzunaId, "adzunaKey": st.adzunaKey, "joobleKey": st.joobleKey]
}

private let reTextRemote = Rx(#"(?i)\b(remote|work from home|wfh|telecommute|telework|virtual)\b"#)

/// Visit shallow pages across all unique queries before deeper pages.
func boardSearchPlan(queries: [String], pages: [Int]) -> [(String, Int)] {
    var seenQueries = Set<String>()
    let uniqueQueries = queries.filter { seenQueries.insert($0).inserted }
    var seenPages = Set<Int>()
    let uniquePages = pages.filter { seenPages.insert($0).inserted }
    return uniquePages.flatMap { page in uniqueQueries.map { ($0, page) } }
}

/// Keep the primary state first, and rotate the other states on each UTC day
/// so a time-limited board does not always favor the same alphabetical prefix.
func prioritizedSearchStates(_ settings: Settings, now: Date) -> [String] {
    let states = settings.searchStates
    let primary = states.contains(settings.homeState) ? settings.homeState : states.sorted().first
    let others = states.sorted().filter { $0 != primary }
    guard !others.isEmpty else { return primary.map { [$0] } ?? [] }
    let day = Int(floor(now.timeIntervalSince1970 / 86400))
    let offset = ((day % others.count) + others.count) % others.count
    return (primary.map { [$0] } ?? []) + Array(others.dropFirst(offset)) + Array(others.prefix(offset))
}

/// Interleave state searches so every selected state gets the first query/page
/// before deeper pages or additional keywords consume the board budget.
func stateBoardSearchPlan(queries: [String], pages: [Int], states: [String]) -> [(String, Int, String)] {
    boardSearchPlan(queries: queries, pages: pages).flatMap { q, page in
        states.map { (q, page, $0) }
    }
}

/// Upgrade old copies of these built-in catalog specs only when they match the
/// documented original endpoints. Full feeds cover every category in one request.
func fullFeedSource(_ spec: SourceSpec) -> SourceSpec {
    var result = spec
    if spec.name == "Remotive", spec.url == "https://remotive.com/api/remote-jobs?{q}", spec.rawQueries == true {
        result.url = "https://remotive.com/api/remote-jobs"
        result.queries = nil
        result.rawQueries = nil
        result.pages = nil
    }
    if spec.name == "We Work Remotely", spec.url == "https://weworkremotely.com/categories/{q}.rss", spec.kind == "rss" {
        result.url = "https://weworkremotely.com/remote-jobs.rss"
        result.queries = nil
        result.pages = nil
    }
    return result
}

/// Free-text keyword endpoints can search the user's categories directly.
/// Keep category/industry slugs on other boards intact. Match both source name
/// and URL so a catalog override cannot send free text to a different endpoint.
func sourceSearchQueries(_ input: SourceSpec, _ sc: ScanContext) -> [String] {
    let spec = fullFeedSource(input)
    let fixed = spec.queries ?? [""]
    if fixed == ["@terms"] {
        return sc.boardTerms(spec.termsMax ?? 10, source: spec.name, local: spec.localOnly == true)
    }
    let isFederal = (spec.name == "USAJOBS" || spec.name == "USAJOBS (local)") &&
        spec.url.hasPrefix("https://data.usajobs.gov/api/search?") && spec.url.contains("Keyword={q}")
    let isHimalayas = spec.name == "Himalayas" &&
        spec.url.hasPrefix("https://himalayas.app/jobs/api/search?") && spec.url.contains("q={q}")
    guard isFederal || isHimalayas else { return fixed }
    let expanded = sc.boardTerms(spec.termsMax ?? 12, source: spec.name, local: true)
    var seen = Set<String>()
    return (expanded + fixed).filter { seen.insert($0.lowercased()).inserted }
}

/// Reads one job board described by `spec`.
public func readSource(_ input: SourceSpec, _ sc: ScanContext, _ st: Settings, onIncomplete: (@Sendable (String) -> Void)? = nil) async throws -> [BoardJob] {
    let spec = fullFeedSource(input)
    let vals = settingsValues(st)
    for r in spec.requires ?? [] where (vals[r] ?? "").isEmpty { throw SkipError() }
    var queries = sourceSearchQueries(spec, sc)
    let fields = BoardFieldReader(spec.fields)
    let ignorePayPath = spec.ignorePayIf.map(BoardFieldPath.init)
    let pages = spec.pages ?? [1]
    let days = sc.cutoff.map { max(1, Int(sc.now.timeIntervalSince($0) / 86400)) } ?? 30
    var out: [BoardJob] = []
    var firstErr: Error?
    var successfulPages = 0
    var attemptedPages = 0
    var answeredStates = Set<String>()
    var budgetReached = false
    var seen: [String: [Int]] = [:]
    if spec.name == "Jobs Every Hour" && !st.workModes.contains(.remote) { queries.removeAll { $0 == "remote" } }
    let deadline = Date().addingTimeInterval(60)
    // Give every query a first-page opportunity before spending the time budget on deeper pages.
    var finishedQueries = Set<String>()
    let geographic = spec.url.contains("{state}") || (spec.body ?? "").contains("{state}")
    let states = geographic ? prioritizedSearchStates(st, now: sc.now) : [st.homeState]
    queryLoop: for (q0, page, state) in stateBoardSearchPlan(queries: queries, pages: pages, states: states) {
        let queryKey = state + "|" + q0
        if finishedQueries.contains(queryKey) { continue }
        var regional = st
        regional.homeState = state
        let requestSettings = regional
        if Task.isCancelled { throw CancellationError() }
        let prefix = spec.queryPrefix ?? ""
        let broaden = spec.remoteQueryOnly != true && !spec.isRemote && st.workModes != [.remote] && prefix.trimmed.lowercased() == "remote"
        let q = broaden ? q0 : prefix + q0
        do {
            if Task.isCancelled { throw CancellationError() }
            let u = fill(spec.url, q: q, page: page, settings: requestSettings, days: days, rawQ: spec.rawQueries ?? false)
            let headers = (spec.headers ?? [:]).mapValues { fill($0, q: q, page: page, settings: requestSettings, days: days, encode: false) }
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 { budgetReached = true; break queryLoop }
            attemptedPages += 1
            let response: (items: [J], complete: Bool, retrievedAt: Date?)
            do {
                // Bound each request by the remaining board budget. Completed pages survive
                // a slow final request instead of losing the whole board to the outer timeout.
                response = try await withTimeout(min(20, remaining)) {
                    switch spec.kind ?? "json" {
                    case "rss":
                        let report = parseRSSReport(try await Net.data(u, headers: headers.merging(["Accept": "application/rss+xml, text/xml"]) { a, _ in a }))
                        if !report.complete && report.items.isEmpty { throw ReplyError() }
                        return (report.items, report.complete, nil)
                    case "post-json":
                        let body = try boardBody(spec.body ?? "{}", q: q, page: page, settings: requestSettings, days: days)
                        let obj = try JSONSerialization.jsonObject(with: body)
                        return (try boardResponseItems(await Net.postJSON(u, body: obj, headers: headers), items: spec.items ?? ""), true, nil)
                    default:
                        if spec.name == "Remotive", u == "https://remotive.com/api/remote-jobs" {
                            // Provider recommends at most four requests/day. Preserve
                            // actual retrieval time and never persist malformed data.
                            let (data, date) = try await Net.validatedCachedData(u, headers: headers, ttl: 6 * 3600) { data in
                                guard let json = J(data: data),
                                      (try? boardResponseItems(json, items: spec.items ?? "")) != nil else { return false }
                                return true
                            }
                            guard let json = J(data: data) else { throw ReplyError() }
                            return (try boardResponseItems(json, items: spec.items ?? ""), true, date)
                        }
                        if URL(string: u)?.host == "jobseveryhour.com" {
                            let data = try await Net.cachedData(u, ttl: 3600)
                            guard let json = J(data: data) else { throw ReplyError() }
                            return (try boardResponseItems(json, items: spec.items ?? ""), true, nil)
                        }
                        return (try boardResponseItems(await Net.json(u, headers: headers), items: spec.items ?? ""), true, nil)
                    }
                }
            } catch {
                if Task.isCancelled { throw CancellationError() }
                if firstErr == nil { firstErr = error }
                if deadline.timeIntervalSinceNow <= 0 { budgetReached = true; break queryLoop }
                // Do not keep hammering a rate-limited or unauthorized board.
                if let http = error as? HTTPError, [401, 403, 429].contains(http.code) { break queryLoop }
                finishedQueries.insert(queryKey)
                continue queryLoop
            }
            let items = response.items
            if response.complete {
                successfulPages += 1
                answeredStates.insert(state)
            } else {
                if firstErr == nil { firstErr = ReplyError() }
                finishedQueries.insert(queryKey)
            }
            if items.isEmpty { finishedQueries.insert(queryKey); continue queryLoop }
            for item in items.dropFirst(max(0, spec.skip ?? 0)) {
                var title = stripHTML(str(fields.value(item, "title")))
                var company = str(fields.value(item, "company"))
                if spec.companyFromTitle == true, let r = title.range(of: ": ") {
                    company = String(title[..<r.lowerBound]); title = String(title[r.upperBound...])
                } else if spec.titleFormat == "title at company", let r = title.range(of: " at ", options: .backwards) {
                    company = String(title[r.upperBound...]); title = String(title[..<r.lowerBound])
                }
                title = title.trimmed; company = company.trimmed
                guard !title.isEmpty, !company.isEmpty, sc.wantTitle(title) else { continue }
                let apply = str(fields.value(item, "applyUrl")).trimmed
                let link = apply.isEmpty ? str(fields.value(item, "url")).trimmed : apply
                var id = str(fields.value(item, "id"))
                if id.isEmpty { id = link }
                guard !id.isEmpty, !link.isEmpty else { continue }
                let key = spec.name + ":" + id
                let desc = stripHTML(str(fields.value(item, "desc")))
                var loc = str(fields.value(item, "location"))
                if loc.isEmpty { loc = spec.defaultLocation ?? (spec.isRemote ? "Remote" : "") }
                var remote = spec.isRemote
                if !remote {
                    // Boards that mix office and remote jobs: decide from the listing.
                    remote = reTextRemote.matches(title + " " + loc + " " + String(desc.prefix(1500)))
                }
                if let p = spec.locationPrefix, !reRemote.matches(loc) { loc = p + loc }
                var pay = ""
                let cur = str(fields.value(item, "currency"))
                let estimate = ignorePayPath?.value(in: item).bool ?? false
                if (cur.isEmpty || cur.uppercased() == "USD") && !estimate {
                    let lo = fields.value(item, "payMin").double, hi = fields.value(item, "payMax").double
                    if lo > 0 || hi > 0 {
                        var period = str(fields.value(item, "payPeriod"))
                        if period.isEmpty { period = spec.payPeriod ?? "" }
                        if period == "PH" { period = "hour" } else if period == "PA" { period = "year" }
                        pay = formatPeriodRange(lo, hi, period: period)
                    }
                    if pay.isEmpty { pay = parsePay(str(fields.value(item, "pay"))) }
                }
                var r = Raw(id: key, title: title)
                r.workplace = str(fields.value(item, "workplace"))
                r.location = loc; r.remote = remote || fields.value(item, "remote").bool; r.desc = desc
                r.posted = parseAnyTime(str(fields.value(item, "posted")))
                r.url = link; r.pay = pay
                let candidate = BoardJob(raw: r, company: company, source: spec.name, retrievedAt: response.retrievedAt)
                // Some boards reuse an ID across state-specific results. Only
                // coalesce copies whose location and work arrangement agree.
                let duplicate = (seen[key] ?? []).first { index in
                    sameBoardPosting(out[index], candidate)
                }
                if let index = duplicate {
                    out[index] = preferredBoardPosting(out[index], candidate)
                } else {
                    // Preserve distinct location variants through final dedup.
                    if seen[key] != nil {
                        r.id = key + "|variant:" + boardLocationIdentity(r) + "|" + company.lowercased() + "|" + title.lowercased() + "|" + link
                    }
                    seen[key, default: []].append(out.count)
                    out.append(BoardJob(raw: r, company: company, source: spec.name))
                }
            }
        }
    }
    if successfulPages == 0, out.isEmpty, let e = firstErr { throw e }
    let reason = budgetReached ? "search time limit reached" : firstErr.map(boardFailureReason)
    if let reason {
        let coverage = geographic ? "; \(answeredStates.count)/\(states.count) states answered" : ""
        onIncomplete?("\(reason) [\(successfulPages)/\(attemptedPages) requests answered\(coverage)]")
    }
    return out
}

/// Keep state-specific copies separate when a board reuses a posting ID.
func boardLocationIdentity(_ raw: Raw) -> String {
    [raw.location, raw.workplace, raw.remote ? "remote" : ""]
        .map { $0.trimmed.lowercased() }.joined(separator: "|")
}

func sameBoardPosting(_ a: BoardJob, _ b: BoardJob) -> Bool {
    a.company.caseInsensitiveCompare(b.company) == .orderedSame &&
    a.raw.title.caseInsensitiveCompare(b.raw.title) == .orderedSame &&
    a.raw.url == b.raw.url &&
    boardLocationIdentity(a.raw) == boardLocationIdentity(b.raw)
}

/// Prefer a richer copy, but never replace substantive description text with
/// a shorter snippet. Retain the existing ID so saved job history stays stable.
func preferredBoardPosting(_ a: BoardJob, _ b: BoardJob) -> BoardJob {
    var result = a
    if b.raw.desc.count > a.raw.desc.count { result.raw.desc = b.raw.desc }
    if result.raw.pay.isEmpty { result.raw.pay = b.raw.pay }
    if result.raw.posted == nil { result.raw.posted = b.raw.posted }
    return result
}

public struct SkipError: Error {}

/// Safe diagnostic text: never include request URLs, API keys or raw server messages.
func boardFailureReason(_ error: Error) -> String {
    if error is SkipError { return "API credentials not configured" }
    if error is TimeoutError { return "timed out" }
    if let http = error as? HTTPError {
        switch http.code {
        case 401, 403: return "access denied"
        case 429: return "rate limited"
        case 500...599: return "server unavailable"
        default: return "HTTP " + String(http.code)
        }
    }
    if error is ReplyError { return "unexpected response" }
    return "connection or response error"
}


/// Items of an RSS feed as {tag: text} objects.
func parseRSS(_ data: Data) -> [J] { parseRSSReport(data).items }

func parseRSSReport(_ data: Data) -> (items: [J], complete: Bool) {
    final class P: NSObject, XMLParserDelegate {
        struct Frame {
            var name: String
            var text = ""
        }
        var items: [[String: String]] = []
        var cur: [String: String]?
        var stack: [Frame] = []
        var linkPriority = 0
        var rootName: String?

        private func local(_ name: String) -> String {
            String(name.split(separator: ":").last ?? Substring(name))
        }
        private func set(_ name: String, _ value: String) {
            let value = value.trimmed
            guard !value.isEmpty else { return }
            if (cur?[name] ?? "").isEmpty { cur?[name] = value }
            let plain = local(name)
            if (cur?[plain] ?? "").isEmpty { cur?[plain] = value }
        }
        private func setLink(_ value: String, priority: Int) {
            guard !value.trimmed.isEmpty, priority > linkPriority else { return }
            cur?["link"] = value.trimmed
            linkPriority = priority
        }
        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            let name = local(e)
            if rootName == nil { rootName = name.lowercased() }
            if cur == nil {
                guard name == "item" || name == "entry" else { return }
                cur = [:]; stack = []; linkPriority = 0
            }
            if stack.count == 1, name == "link", let href = attributes["href"] {
                let rel = (attributes["rel"] ?? "alternate").lowercased()
                if rel == "alternate" { setLink(href, priority: 2) }
            }
            stack.append(Frame(name: e))
        }
        func parser(_ p: XMLParser, foundCharacters s: String) {
            if !stack.isEmpty { stack[stack.count - 1].text += s }
        }
        func parser(_ p: XMLParser, foundCDATA d: Data) {
            parser(p, foundCharacters: String(decoding: d, as: UTF8.self))
        }
        func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            guard let frame = stack.popLast() else { return }
            if stack.isEmpty {
                if let item = cur { items.append(item) }
                cur = nil
                return
            }
            if stack.count == 1 {
                if local(frame.name) == "link" {
                    setLink(frame.text, priority: 1)
                } else {
                    set(frame.name, frame.text)
                }
            } else if !frame.text.isEmpty {
                // Preserve nested XHTML text without fusing adjacent words or overwriting
                // top-level fields with a nested title, company name, or link.
                stack[stack.count - 1].text += " " + frame.text + " "
            }
        }
    }
    func run(_ d: Data) -> (items: [[String: String]], ok: Bool) {
        let p = P()
        let x = XMLParser(data: d)
        x.delegate = p
        x.shouldResolveExternalEntities = false
        // Some parsers report success after recovering only part of a malformed feed.
        let ok = x.parse() && x.parserError == nil
        let recognized = ["rss", "feed", "rdf"].contains(p.rootName ?? "")
        return (recognized ? p.items : [], ok && recognized)
    }
    // Many job feeds have small XML mistakes (a bare "&", an HTML entity like &nbsp;, a stray control character),
    // which make a strict parser stop partway. Clean those up and try again, then fall back to reading item by item.
    var best = run(data)
    if !best.ok {
        let cleaned = cleanXML(String(decoding: data, as: UTF8.self))
        let second = run(Data(cleaned.utf8))
        if second.ok || second.items.count > best.items.count { best = second }
        if !second.ok {
            let loose = looseRSSItems(cleaned)
            if loose.count > best.items.count { best = (loose, false) }
        }
    }
    let items = best.items.map { item in
        var fields = item
        // RSS and Atom publishers use different names for the same basic fields.
        // Keep original values and supply aliases only when a field is absent.
        for (target, alternatives) in [
            ("guid", ["id"]), ("description", ["content:encoded", "content", "summary"]),
            ("pubDate", ["published", "updated"]), ("company", ["companyName", "company_name"]),
            ("location", ["job_location", "region"])
        ] where (fields[target] ?? "").isEmpty {
            fields[target] = alternatives.compactMap { fields[$0] }.first { !$0.isEmpty }
        }
        return J(fields)
    }
    return (items, best.ok)
}

private let reBareAmp = Rx(#"&(?!(?:amp|lt|gt|quot|apos|#[0-9]+|#x[0-9A-Fa-f]+);)"#)
private let reControl = Rx("[\\x00-\\x08\\x0B\\x0C\\x0E-\\x1F]")
private let htmlEntities: [String: String] = [
    "nbsp": "#160", "rsquo": "#8217", "lsquo": "#8216", "rdquo": "#8221", "ldquo": "#8220", "ndash": "#8211", "mdash": "#8212",
    "hellip": "#8230", "bull": "#8226", "middot": "#183", "copy": "#169", "reg": "#174", "trade": "#8482", "eacute": "#233",
    "egrave": "#232", "aacute": "#225", "oacute": "#243", "iacute": "#237", "uacute": "#250", "ntilde": "#241", "uuml": "#252",
    "ouml": "#246", "auml": "#228", "ccedil": "#231", "deg": "#176", "euro": "#8364", "pound": "#163", "cent": "#162", "times": "#215",
]
private let reNamedEntity = Rx(#"&([A-Za-z][A-Za-z0-9]*);"#)

/// Fixes the XML mistakes job feeds most often make.
func cleanXML(_ s0: String) -> String {
    var s = reControl.replace(s0, with: "")
    // Turn HTML-only entities into numbers XML understands.
    var out = ""; var last = s.startIndex
    for m in reNamedEntity.re.matches(in: s, range: NSRange(s.startIndex..<s.endIndex, in: s)) {
        guard let r = Range(m.range, in: s), let nr = Range(m.range(at: 1), in: s) else { continue }
        let name = String(s[nr])
        out += s[last..<r.lowerBound]
        if let num = htmlEntities[name.lowercased()] { out += "&" + num + ";" } else { out += String(s[r]) }
        last = r.upperBound
    }
    out += s[last...]
    s = out
    return reBareAmp.replace(s, with: "&amp;")
}

private let reItemBlock = Rx(#"(?is)<(item|entry)\b[^>]*>(.*?)</\1\s*>"#)
private let reTag = Rx(#"(?is)<([A-Za-z][\w:.\-]*)\b([^>]*?)(?:/>|>(.*?)</\1\s*>)"#)
private let reHrefAttr = Rx(#"(?i)href\s*=\s*["']([^"']+)["']"#)
private let reCDATA = Rx(#"(?s)<!\[CDATA\[(.*?)\]\]>"#)

/// Reads items from a feed too broken for an XML parser: each <item> or <entry>, tag by tag.
func looseRSSItems(_ s: String) -> [[String: String]] {
    var items: [[String: String]] = []
    for g in reItemBlock.allGroups(s) {
        var cur: [String: String] = [:]
        for t in reTag.allGroups(g[2]) {
            let tag = t[1]
            var text = t[3]
            if let c = reCDATA.groups(text) { text = c[1] }
            text = text.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
                .replacingOccurrences(of: "&amp;", with: "&").trimmed
            if tag.lowercased() == "link", text.isEmpty, let h = reHrefAttr.groups(t[2]) { text = h[1] }
            guard !text.isEmpty else { continue }
            if (cur[tag] ?? "").isEmpty { cur[tag] = text }
            if let colon = tag.lastIndex(of: ":") {
                let local = String(tag[tag.index(after: colon)...])
                if (cur[local] ?? "").isEmpty { cur[local] = text }
            }
        }
        if !cur.isEmpty { items.append(cur) }
    }
    return items
}

/// The job boards built into the app (the shared list can add more and switch these off).
public func builtInSources() -> [SourceSpec] {
    guard let url = ResourceFiles.url("sources", "json"),
          let d = try? Data(contentsOf: url), let list = try? JSONDecoder().decode([SourceSpec].self, from: d) else { return [] }
    return list
}

/// Hosts of job boards: a listing whose link stays on one of these hasn't reached the employer yet.
public let jobBoardHosts: Set<String> = [
    "jobseveryhour.com", "remotive.com", "himalayas.app", "remoteok.com", "remoteok.io", "jobicy.com", "themuse.com", "weworkremotely.com",
    "workingnomads.com", "arbeitnow.com", "adzuna.com", "jooble.org", "indeed.com", "linkedin.com", "ziprecruiter.com",
    "glassdoor.com", "simplyhired.com", "monster.com", "careerbuilder.com", "flexjobs.com", "dice.com", "snagajob.com",
    "talent.com", "lensa.com", "jobgether.com", "remote.co", "dynamitejobs.com", "nodesk.co", "jobspresso.co", "justremote.co",
    "jobs.aapc.com", "jobs.acm.org", "jobs.shrm.org", "wellfound.com", "builtin.com", "jobleads.com", "jobright.ai", "learn4good.com", "virtualvocations.com",
]

public func isJobBoard(_ link: String) -> Bool {
    guard var host = URL(string: link)?.host?.lowercased() else { return true }
    if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
    // Check the exact domain and each parent domain without scanning every board.
    if jobBoardHosts.contains(host) { return true }
    while let dot = host.firstIndex(of: ".") {
        host = String(host[host.index(after: dot)...])
        if jobBoardHosts.contains(host) { return true }
    }
    return false
}

private let reApplyAnchor = Rx(#"(?is)<a\b[^>]*href\s*=\s*["']([^"'#]+)["'][^>]*>(?:(?!</a>).){0,200}?\bapply\b"#)
private let socialHosts = ["facebook.com", "twitter.com", "x.com", "instagram.com", "youtube.com", "tiktok.com", "google.com", "apple.com"]

/// Bounded, scan-local cache of successful resolutions. Concurrent requests
/// for the exact same URL share work; failures are never cached.
final class DirectLinkMemo: @unchecked Sendable {
    typealias Link = (ats: String, url: String)
    private struct Flight {
        let id: UUID
        let task: Task<Link?, Never>
        var waiters: Set<UUID>
    }
    private enum Resolution {
        case cached(Link)
        case pending(UUID, Task<Link?, Never>)
        case cancelled
    }
    private let lock = NSLock()
    private var links: [String: Link] = [:]
    private var flights: [String: Flight] = [:]
    private let capacity: Int
    private let resolver: @Sendable (String) async -> Link?
    init(capacity: Int = 2048, resolver: @escaping @Sendable (String) async -> Link? = { await directApplyLink($0) }) {
        self.capacity = max(0, capacity)
        self.resolver = resolver
    }
    func lookup(_ url: String) -> Link? {
        lock.withLock { links[url] }
    }
    func remember(_ result: Link, for url: String) {
        lock.withLock {
            if links.count < capacity || links[url] != nil { links[url] = result }
        }
    }
    private func acquire(_ url: String, waiter: UUID) -> Resolution {
        lock.withLock {
            guard !Task.isCancelled else { return .cancelled }
            if let hit = links[url] { return .cached(hit) }
            if var flight = flights[url] {
                flight.waiters.insert(waiter)
                flights[url] = flight
                return .pending(flight.id, flight.task)
            }
            let id = UUID()
            let resolve = resolver
            let task = Task { await resolve(url) }
            flights[url] = Flight(id: id, task: task, waiters: [waiter])
            return .pending(id, task)
        }
    }
    private func cancelWaiter(_ url: String, id: UUID, waiter: UUID) {
        let abandoned: Task<Link?, Never>? = lock.withLock {
            guard var flight = flights[url], flight.id == id else { return nil }
            flight.waiters.remove(waiter)
            if flight.waiters.isEmpty {
                flights.removeValue(forKey: url)
                return flight.task
            }
            flights[url] = flight
            return nil
        }
        abandoned?.cancel()
    }
    private func finish(_ url: String, id: UUID, result: Link?) {
        lock.withLock {
            guard flights[url]?.id == id else { return }
            flights.removeValue(forKey: url)
            if let result, links.count < capacity || links[url] != nil { links[url] = result }
        }
    }
    func resolve(_ url: String) async -> Link? {
        let waiter = UUID()
        switch acquire(url, waiter: waiter) {
        case .cancelled: return nil
        case .cached(let hit): return Task.isCancelled ? nil : hit
        case .pending(let id, let task):
            return await withTaskCancellationHandler {
                let result = await task.value
                finish(url, id: id, result: result)
                return Task.isCancelled ? nil : result
            } onCancel: {
                self.cancelWaiter(url, id: id, waiter: waiter)
            }
        }
    }
}

/// Traces a job-board listing to the employer's own application page.
/// Returns (hiring system or "", link) or nil when the listing can't be traced.
public func directApplyLink(_ listing: String) async -> (ats: String, url: String)? {
    if let a = followLink(listing) { return a }
    if !isJobBoard(listing) { return ("", listing) }      // already on the employer's site
    guard let page = try? await Net.cachedText(listing) else { return nil }
    if let a = scanPageForATS(page) { return followLink(a.1) ?? (a.0, a.1) }
    for g in reApplyAnchor.allGroups(page) {
        guard let u = URL(string: unescapeHTML(g[1]), relativeTo: URL(string: listing))?.absoluteURL.absoluteString else { continue }
        let host = URL(string: u)?.host?.lowercased() ?? ""
        if u.hasPrefix("http"), !isJobBoard(u), !socialHosts.contains(where: { host.hasSuffix($0) }) { return followLink(u) ?? ("", u) }
    }
    return nil
}

/// A job link that is on a known hiring system → (system, link to the employer's job board).
public func followLink(_ jobURL: String) -> (ats: String, url: String)? {
    for p in detectPatterns {
        guard p.re.first(jobURL) != nil else { continue }
        return (p.ats, jobURL)
    }
    return nil
}

/// The employer's job board (not the single job) for a link on a hiring system, for adding the company.
public func companyBoardLink(_ jobURL: String) -> (ats: String, url: String)? {
    for p in detectPatterns {
        guard let m = p.re.first(jobURL) else { continue }
        if p.ats == "Workday", let w = try? parseWorkday(m) { return (p.ats, w.publicBase) }
        return (p.ats, m)
    }
    return nil
}
