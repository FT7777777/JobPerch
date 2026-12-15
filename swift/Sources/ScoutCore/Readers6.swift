import Foundation

// MARK: - Any careers site (schema.org JobPosting)
//
// Careers sites put a standard description of each job in their pages (schema.org "JobPosting") so Google can list
// it. That standard has been stable for over a decade and is used whatever hiring system a site runs, so reading it
// lets WFH Scout search employers whose system it has never heard of, including systems that don't exist yet.

private let reLDJSON = Rx(#"(?is)<script[^>]+application/ld\+json[^>]*>(.*?)</script>"#)
private let reAnyHref = Rx(#"(?i)href\s*=\s*["']([^"'#]+)["']"#)
private let reJobPath = Rx(#"(?i)/(jobs?|careers?|positions?|openings?|opportunit(y|ies)|vacanc(y|ies)|requisitions?|postings?|job-details?|apply)/[^?#]*[a-z0-9][\w\-%.]{3,}"#)

/// Every JobPosting object in a page's structured data.
func jobPostings(in page: String) -> [J] {
    var out: [J] = []
    func walk(_ v: Any?) {
        if let a = v as? [Any] { a.forEach(walk); return }
        guard let o = v as? [String: Any] else { return }
        let t = o["@type"]
        let types = (t as? [String]) ?? [(t as? String) ?? ""]
        if types.contains("JobPosting") { out.append(J(o)) }
        if let g = o["@graph"] { walk(g) }
        if let items = o["itemListElement"] { walk(items) }
        if let item = o["item"] { walk(item) }
    }
    for g in reLDJSON.allGroups(page) {
        let text = g[1].trimmed
        if let o = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed]) { walk(o) }
    }
    return out
}

/// Links on a page that look like individual job pages on the same site.
func jobDetailLinks(_ page: String, base: URL, limit: Int = 80) -> [String] {
    let host = base.host?.lowercased() ?? ""
    var out: [String] = [], seen = Set<String>()
    for g in reAnyHref.allGroups(page) {
        guard let u = URL(string: unescapeHTML(g[1].trimmed), relativeTo: base)?.absoluteURL,
              let scheme = u.scheme, scheme == "https" || scheme == "http",
              (u.host?.lowercased() ?? "") == host, reJobPath.matches(u.path) else { continue }
        let s = u.absoluteString
        if s == base.absoluteString || !seen.insert(s).inserted { continue }
        out.append(s)
        if out.count >= limit { break }
    }
    return out
}

/// Turns one JobPosting into a listing.
func rawFromPosting(_ o: J, pageURL: String) -> Raw? {
    let title = stripHTML(o["title"].string)
    guard !title.isEmpty else { return nil }
    if let until = parseAnyTime(o["validThrough"].string), until < Date() { return nil }   // closed
    let locType = (o["jobLocationType"].array.map(\.string) + [o["jobLocationType"].string]).joined(separator: " ").uppercased()
    let remote = locType.contains("TELECOMMUTE")
    // Who can apply (for remote jobs) and where the job is.
    var places: [String] = []
    for req in o["applicantLocationRequirements"].array + [o["applicantLocationRequirements"]] {
        let n = req["name"].string; if !n.isEmpty { places.append(n) }
    }
    for loc in o["jobLocation"].array + [o["jobLocation"]] {
        let a = loc["address"]
        let parts = [a["addressLocality"].string, a["addressRegion"].string, a["addressCountry"].string + a["addressCountry"]["name"].string]
            .filter { !$0.isEmpty }
        if !parts.isEmpty { places.append(parts.joined(separator: ", ")) }
    }
    var location = Array(NSOrderedSet(array: places)).compactMap { $0 as? String }.joined(separator: "; ")
    if remote { location = location.isEmpty ? "Remote - US" : "Remote - " + location }
    var r = Raw(id: "jp:" + (o["url"].string.isEmpty ? pageURL : o["url"].string), title: title)
    r.location = location
    r.remote = remote
    r.desc = stripHTML(unescapeHTML(o["description"].string))
    r.posted = parseAnyTime(o["datePosted"].string)
    r.url = o["url"].string.hasPrefix("http") ? o["url"].string : pageURL
    // Pay, when it's given in US dollars.
    let s = o["baseSalary"], v = s["value"]
    let cur = (s["currency"].string + v["currency"].string).uppercased()
    if cur.isEmpty || cur == "USD" {
        let lo = v["minValue"].double > 0 ? v["minValue"].double : v["value"].double
        let hi = v["maxValue"].double > 0 ? v["maxValue"].double : lo
        if lo > 0 { r.pay = formatPeriodRange(lo, hi, period: v["unitText"].string + s["unitText"].string) }
    }
    return r
}

@Sendable func readCareersPage(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    guard let base = URL(string: link) else { return [] }
    let page = try await Net.text(link)
    var out: [String: Raw] = [:]
    for o in jobPostings(in: page) { if let r = rawFromPosting(o, pageURL: link) { out[r.id] = r } }
    var links = jobDetailLinks(page, base: base)
    // A job page rather than the list: look for the list it belongs to.
    if links.count < 3 {
        for next in jobPageLinks(page, base: base).prefix(2) {
            if let sub = try? await Net.text(next), let u = URL(string: next) { links += jobDetailLinks(sub, base: u) }
        }
    }
    let found = Locked(out)
    let todo = Array(NSOrderedSet(array: links)).compactMap { $0 as? String }.prefix(80)
    await parallel(6, todo.count) { i in
        let l = Array(todo)[i]
        guard let p = try? await Net.cachedText(l) else { return }
        for o in jobPostings(in: p) {
            guard let r = rawFromPosting(o, pageURL: l), sc.wantTitle(r.title), sc.recent(r.posted) else { continue }
            progress(r.title)
            found.with { $0[r.id] = r }
        }
    }
    return Array(found.get.values).filter { sc.wantTitle($0.title) }
}

/// Whether a careers site describes its jobs with the standard JobPosting data (so readCareersPage can read it).
/// Returns the page to read: the job list when it can find one.
func careersPageLink(_ link: String, page: String) async -> String? {
    guard let base = URL(string: link) else { return nil }
    let lists = [link] + jobPageLinks(page, base: base).prefix(2)
    for list in lists {
        let p = list == link ? page : ((try? await Net.text(list)) ?? "")
        if !jobPostings(in: p).isEmpty && jobDetailLinks(p, base: URL(string: list) ?? base).count >= 3 { return list }
        guard let u = URL(string: list) else { continue }
        let sample = jobDetailLinks(p, base: u).prefix(4)
        guard sample.count >= 2 else { continue }
        for s in sample {
            if let sp = try? await Net.cachedText(s), !jobPostings(in: sp).isEmpty { return list }
        }
    }
    // A single job page with the data but no list we could find: read from the site's own careers address.
    if !jobPostings(in: page).isEmpty, let scheme = base.scheme, let host = base.host {
        for path in ["/careers", "/jobs", "/careers/jobs", "/about/careers"] {
            let l = "\(scheme)://\(host)\(path)"
            if let p = try? await Net.text(l), let u = URL(string: l), jobDetailLinks(p, base: u).count >= 3 { return l }
        }
    }
    return nil
}
