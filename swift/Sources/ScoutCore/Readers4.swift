import Foundation

// MARK: - iCIMS

private let reICIMSLink = Rx(#"(?s)href="(https://[a-z0-9\-]+\.icims\.com/jobs/(\d+)/[^"/?]+/job)[^"]*"[^>]*>(.*?)</a>"#)
private let reICIMSLoc = Rx(#"(?i)Job Locations?\s*:?\s*(.{2,160}?)\s*(?:ID|Posted|Category|Job ID|Overview|Type)"#)
private let reICIMSPosted = Rx(#"(?i)Posted Date\s*:?\s*(?:(\d+)\+?\s*(hour|day|week|month)s?\s*ago|(\d{1,2}/\d{1,2}/\d{4}))"#)

@Sendable func readICIMS(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    guard let host = URL(string: link)?.host else { throw ReplyError() }
    let base = "https://" + host
    let rows = try await employerKeywordPages(sc.employerTerms(16), concurrency: sc.keywordQueryConcurrency,
                                              deadline: Date().addingTimeInterval(22)) { q in
        let page = try await Net.text(base + "/jobs/search?ss=1&in_iframe=1&searchKeyword=" + esc(q))
        return reICIMSLink.allGroups(page)
    }
    var seen: [String: (url: String, title: String)] = [:]
    for g in rows {
        var title = stripHTML(g[3])
        if title.hasPrefix("Title") { title = String(title.dropFirst(5)).trimmed }
        if !title.isEmpty { seen[g[2]] = (g[1], title) }
    }
    let cands = seen.filter { sc.wantTitle($0.value.title) }.map { ($0.key, $0.value) }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let (id, h) = cands[i]
        progress(h.title)
        guard let page = try? await Net.cachedText(h.url + "?in_iframe=1") else { return }
        let text = stripHTML(page)
        let loc = reICIMSLoc.groups(text)?[1] ?? ""
        var posted: Date?
        if let g = reICIMSPosted.groups(text) {
            if !g[3].isEmpty {
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "M/d/yyyy"
                posted = f.date(from: g[3])
            } else {
                let n = Int(g[1]) ?? 0
                let cal = Calendar.current
                switch g[2].lowercased() {
                case "hour": posted = sc.now
                case "day": posted = cal.date(byAdding: .day, value: -n, to: sc.now)
                case "week": posted = cal.date(byAdding: .day, value: -7 * n, to: sc.now)
                default: posted = cal.date(byAdding: .month, value: -n, to: sc.now)
                }
            }
        }
        guard sc.recent(posted) else { return }
        var r = Raw(id: "ic:\(host):\(id)", title: h.title)
        r.location = loc; r.remote = reStrongRemote.matches(text); r.desc = text; r.posted = posted; r.url = h.url
        out.with { $0.append(r) }
    }
    return out.get
}

// MARK: - Phenom career sites

func phenomBase(_ link: String) -> String {
    guard let u = URL(string: link), let host = u.host else { return link }
    var p = u.path
    if let r = p.range(of: "/search-results") { p = String(p[..<r.lowerBound]) }
    else if let r = p.range(of: "/job/") { p = String(p[..<r.lowerBound]) }
    else {
        while p.hasSuffix("/") { p.removeLast() }
        p = Rx(#"^(/[a-z]{2,6}/[a-z]{2})"#).first(p) ?? "/us/en"
    }
    return "\(u.scheme ?? "https")://\(host)\(p)"
}

/// The first complete JSON object starting at `from` (balanced braces, strings respected).
func firstJSONObject(_ s: Substring) -> Any? {
    guard let start = s.firstIndex(of: "{") else { return nil }
    var depth = 0, inStr = false, escaped = false
    var i = start
    while i < s.endIndex {
        let c = s[i]
        if inStr {
            if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { inStr = false }
        } else if c == "\"" { inStr = true }
        else if c == "{" { depth += 1 }
        else if c == "}" {
            depth -= 1
            if depth == 0 {
                return try? JSONSerialization.jsonObject(with: Data(s[start...i].utf8))
            }
        }
        i = s.index(after: i)
    }
    return nil
}

func phenomDDO(_ page: String) -> J? {
    guard let r = page.range(of: "phApp.ddo"), let o = firstJSONObject(page[r.upperBound...]) else { return nil }
    return J(o)
}

/// Text from a value that may be a string, number or list.
func str(_ j: J) -> String {
    if let a = j.v as? [Any] { return a.map { str(J($0)) }.joined(separator: "; ") }
    return j.string
}

@Sendable func readPhenom(_ sc: ScanContext, _ base: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let rows = try await employerKeywordPages(sc.employerTerms(16), concurrency: sc.keywordQueryConcurrency,
                                              deadline: Date().addingTimeInterval(22)) { q in
        let page = try await Net.text(base + "/search-results?keywords=\(esc(q))&sortBy=Most%20recent")
        guard let jobs = phenomDDO(page)?["eagerLoadRefineSearch"]["data"]["jobs"], jobs.isArray else { throw ReplyError() }
        return jobs.array
    }
    var seen: [String: J] = [:]
    for j in rows {
        let id = [str(j["jobSeqNo"]), str(j["jobId"]), str(j["reqId"])].first { !$0.isEmpty } ?? ""
        if !id.isEmpty { seen[id] = j }
    }
    let cands: [(id: String, job: J, title: String, posted: Date?)] = seen.compactMap { id, job in
        let title = str(job["title"])
        guard sc.wantTitle(title) else { return nil }
        let date = str(job["postedDate"])
        let posted = parseAnyTime(date.isEmpty ? str(job["dateCreated"]) : date)
        guard sc.recent(posted) else { return nil }
        return (id, job, title, posted)
    }.sorted {
        let a = $0.posted ?? .distantPast, b = $1.posted ?? .distantPast
        return a == b ? $0.id < $1.id : a > b
    }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let (id, j, title, posted) = cands[i]
        progress(title)
        let loc = [str(j["multi_location"]), str(j["location"]), str(j["cityStateCountry"])].first { !$0.isEmpty } ?? ""
        let wp = [str(j["workplaceType"]), str(j["locationType"]), str(j["remote"])].first { !$0.isEmpty } ?? ""
        let link = base + "/job/" + id
        var desc = str(j["descriptionTeaser"])
        if let page = try? await Net.cachedText(link) {
            if let ddo = phenomDDO(page) {
                let jd = ddo["jobDetail"]["data"]["job"]
                if jd.exists { desc = stripHTML(str(jd["description"]) + " " + str(jd["structureData"]["description"])) }
            } else { desc = stripHTML(page) }
        }
        var r = Raw(id: "ph:\(base):\(id)", title: title)
        r.location = loc; r.workplace = wp
        r.remote = wp.lowercased().contains("remote") || reStrongRemote.matches(desc)
        r.desc = desc; r.posted = posted; r.url = link
        out.with { $0.append(r) }
    }
    return out.get
}

// MARK: - Radancy (TalentBrew) career sites

private let reRadancyItem = Rx(#"(?s)<a[^>]+href="(/job/[^"]+)"[^>]*>(.*?)</a>"#)
private let reH2 = Rx(#"(?s)<h2[^>]*>(.*?)</h2>"#)
private let reJobLoc = Rx(#"(?s)class="job-location"[^>]*>(.*?)<"#)
private let reDatePosted = Rx(#""datePosted"\s*:\s*"([^"]+)""#)

@Sendable func readRadancy(_ sc: ScanContext, _ base: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let rows = try await employerKeywordPages(sc.employerTerms(16), concurrency: sc.keywordQueryConcurrency,
                                              deadline: Date().addingTimeInterval(22)) { q in
        let api = base + "/search-jobs/results?ActiveFacetID=0&CurrentPage=1&RecordsPerPage=50&Distance=50&RadiusUnitType=0&Keywords=" + esc(q)
            + "&Location=&ShowRadius=False&IsPagination=False&FacetType=0&SearchResultsModuleName=Search+Results&SearchFiltersModuleName=Search+Filters&SortCriteria=0&SortDirection=0&SearchType=5"
        let res = try await Net.json(api, headers: ["X-Requested-With": "XMLHttpRequest"])
        guard res["results"].exists else { throw ReplyError() }
        return reRadancyItem.allGroups(res["results"].string)
    }
    var seen: [String: String] = [:]
    for g in rows { seen[g[1]] = g[2] }
    let cands: [(String, String, String)] = seen.compactMap { path, inner in
        let h2 = reH2.groups(inner)?[1] ?? ""
        let title = stripHTML(h2.isEmpty ? inner : h2)
        let listLoc = reJobLoc.groups(inner).map { stripHTML($0[1]) } ?? ""
        return sc.wantTitle(title) ? (path, title, listLoc) : nil
    }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let (path, title, listLoc) = cands[i]
        progress(title)
        guard let page = try? await Net.cachedText(base + path) else { return }
        let text = stripHTML(page)
        let posted = reDatePosted.groups(page).flatMap { parseAnyTime($0[1]) }
        guard sc.recent(posted) else { return }
        var loc = listLoc
        if page.range(of: #""jobLocationType"\s*:\s*"TELECOMMUTE""#, options: .regularExpression) != nil { loc = (loc + " Remote").trimmed }
        var r = Raw(id: "rd:\(base)\(path)", title: title)
        r.location = loc; r.remote = reStrongRemote.matches(text) || loc.contains("Remote")
        r.desc = text; r.posted = posted; r.url = base + path
        out.with { $0.append(r) }
    }
    return out.get
}
