import Foundation

// Grows JobPerch's shared list (catalog/catalog.json). Runs every 6 hours on GitHub Actions.
//
// 1. Reads free remote job boards and traces each listing to the employer's own hiring system.
// 2. Keeps employers whose hiring system answers, that have several openings, and evidence of US hiring across work arrangements.
// 3. Tests candidate job boards and lists only the ones that return jobs.
// 4. Re-checks catalog companies and drops ones whose hiring system stopped working.

// MARK: Industry, website and reputation

/// Industry from what a company hires for (group names match the app's industry filters).
private let industryWords: [(String, Rx)] = [
    ("Call & contact centers", Rx("call cent|contact cent|customer service rep|customer care|chat (agent|support)|inbound|csr\\b|bpo")),
    ("Health insurance & healthcare", Rx("nurse|\\brn\\b|lpn|clinical|patient|medical|health|pharm|therap|care coordinator|physician|dental")),
    ("Insurance", Rx("insurance|claims|underwrit|actuar|adjuster|policy (service|holder)|agency")),
    ("Finance & banking", Rx("bank|teller|loan|mortgage|credit|lending|financial|collections|accountant|payroll|tax")),
    ("Education", Rx("teacher|tutor|instructor|curriculum|academic|admissions|student|faculty")),
    ("Retail & e-commerce", Rx("store|merchandis|retail|e-?commerce|fulfillment|warehouse")),
    ("Travel & hospitality", Rx("travel|hotel|reservation|hospitality|airline|guest")),
    ("Tech & SaaS (support, sales, ops)", Rx("engineer|developer|software|devops|data scien|product manager|saas|it support|technical support")),
]

func industryGroup(_ titles: [String]) -> String {
    let t = titles.map { $0.lowercased() }
    guard !t.isEmpty else { return "Shared list" }
    var best = "Shared list", hits = 0
    for (group, rx) in industryWords {
        let n = t.filter { rx.matches($0) }.count
        if n > hits { best = group; hits = n }
    }
    return hits >= 3 && Double(hits) >= 0.15 * Double(t.count) ? best : "Shared list"
}

private let reHref = Rx("href=\"(https?://[^\"/]+)/?[\"?]")
private let notEmployerSites = ["greenhouse", "lever.co", "ashbyhq", "workable", "smartrecruiters", "recruitee", "breezy",
                                "google", "facebook", "twitter", "linkedin", "instagram", "youtube", "cloudflare", "jsdelivr", "gstatic", "x.com"]

/// The employer's own website, from the logo/home link on its job board page.
func website(_ board: String) -> String? {
    guard let page = try? get(board, timeout: 15) else { return nil }
    for m in reHref.all(page) {
        let host = (URL(string: m[1])?.host ?? "").lowercased()
        if !notEmployerSites.contains(where: { host.contains($0) }) { return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host }
    }
    return nil
}

/// Days since the domain was registered (public RDAP records), or nil.
func domainAgeDays(_ host: String) -> Int? {
    let parts = host.split(separator: ".")
    let dom = parts.count >= 2 ? parts.suffix(2).joined(separator: ".") : host
    for e in dicts(dict(jget("https://rdap.org/domain/" + dom))["events"]) where str(e["eventAction"]) == "registration" {
        let s = str(e["eventDate"])
        let f = ISO8601DateFormatter()
        var d = f.date(from: s)
        if d == nil { f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; d = f.date(from: s) }
        guard let d else { return nil }
        return Int(Date().timeIntervalSince(d) / 86400)
    }
    return nil
}

final class Signals { var boards = Set<String>(); var listings = 0; var paid = 0; var scams = 0 }

/// 0–100 from public signals. Listings with scam signs or brand-new websites are left out.
func reputation(_ board: String, _ openings: Int, _ sig: Signals, _ prev: J) -> (Int, [String], String?) {
    var score = 40
    var why: [String] = []
    if sig.scams > 0 { return (0, ["listings with scam warning signs"], nil) }
    if sig.boards.count >= 2 { score += 15; why.append("posts on \(sig.boards.count) job boards") }
    if openings >= 10 { score += 15; why.append("\(openings) openings") }
    else if openings >= 3 { score += 8; why.append("\(openings) openings") }
    if sig.paid > 0 { score += 10; why.append("lists pay") }
    let host: String? = truthy(prev["website"]) ? str(prev["website"]) : website(board)
    if let host, let age = domainAgeDays(host) {
        if age < 365 { return (0, ["website \(host) is under a year old"], host) }
        score += age >= 3 * 365 ? 15 : 8
        why.append("website \(host) registered \(age / 365)+ years ago")
    }
    if truthy(prev["firstSeen"]) { score += 5; why.append("seen on earlier days") }
    return (min(score, 100), why, host)
}

let reGeneric = Rx("(?i)^(remote|work from home|wfh|online|data entry|hiring|jobs?|careers?|staffing|confidential|private|stealth|undisclosed)\\b")

// MARK: 1. Listings from job boards

private let scamPatterns: [Rx] = [
    "(interview|recruiter|hiring manager|contact|reach out|message)[^.]{0,60}\\b(telegram|whatsapp|signal app|google hangouts|wire app)\\b",
    "(send (you )?a check|deposit (the|a|your) check|cashier'?s check|mobile deposit)",
    "(purchase|buy) (your own |the |necessary )?(equipment|software|laptop|supplies|gift cards?)",
    "(starter kit|training fee|registration fee|application fee|processing fee)",
    "(reship|package (handler|forwarding|inspector)|parcel forwarding)",
    "(no interview( required| needed)?|hired (on the spot|immediately))",
    "(commission[- ]only|unlimited (earning|income)|be your own boss|network marketing|\\bmlm\\b)",
    "(mystery shopper|envelope stuffing|typing captchas?|onlyfans|fan chat)",
    "\\b[\\w.+-]+@(gmail|yahoo|outlook|hotmail|aol|icloud)\\.com\\b",
].map { Rx($0, .caseInsensitive) }
private let rePay = Rx("\\$\\s?\\d")

struct Listing { let company: String; let title: String; let link: String; let board: String; let text: String }

func boardListings() -> [Listing] {
    var out: [Listing] = []
    func add(_ c: Any?, _ t: Any?, _ l: Any?, _ board: String, _ text: String) {
        let link = str(l).trimmingCharacters(in: .whitespaces)
        if !link.isEmpty {
            out.append(Listing(company: str(c).trimmingCharacters(in: .whitespaces), title: str(t).trimmingCharacters(in: .whitespaces), link: link, board: board, text: text))
        }
    }
    for j in dicts(dict(jget("https://remotive.com/api/remote-jobs"))["jobs"]) {
        add(j["company_name"], j["title"], j["url"], "Remotive", str(j["salary"]) + " " + str(j["description"]))
    }
    for j in dicts(jget("https://remoteok.com/api")).dropFirst() {
        add(j["company"], j["position"], or(j["apply_url"], j["url"]), "RemoteOK", (truthy(j["salary_min"]) ? "$1" : "") + " " + str(j["description"]))
    }
    for q in ["customer service", "call center", "data entry", "medical billing", "claims", "support", "sales", "administrative", "billing", "recruiter", "operations"] {
        for j in dicts(dict(jget("https://himalayas.app/jobs/api/search?country=US&q=" + encode(q)))["jobs"]) {
            add(j["companyName"], j["title"], or(j["applicationLink"], j["guid"]), "Himalayas", (truthy(j["minSalary"]) ? "$1" : "") + " " + str(j["description"]))
        }
    }
    for ind in ["supporting", "admin", "healthcare", "accounting-finance", "insurance", "marketing", "sales", "hr"] {
        for j in dicts(dict(jget("https://jobicy.com/api/v2/remote-jobs?count=50&geo=usa&industry=" + ind))["jobs"]) {
            add(j["companyName"], j["jobTitle"], j["url"], "Jobicy", (truthy(or(j["salaryMin"], j["annualSalaryMin"])) ? "$1" : "") + " " + str(j["jobDescription"]))
        }
    }
    for j in dicts(jget("https://www.workingnomads.com/api/exposed_jobs/")) {
        add(j["company_name"], j["title"], j["url"], "Working Nomads", str(j["description"]))
    }
    for cat in ["remote-customer-support-jobs", "remote-sales-and-marketing-jobs", "all-other-remote-jobs", "remote-management-and-finance-jobs"] {
        guard let raw = try? get("https://weworkremotely.com/categories/\(cat).rss") else { continue }
        for it in feedItems(cleanXML(raw)) {
            let t = unescape(it["title"] ?? "")
            let parts = t.components(separatedBy: ": ")
            let (c, t2) = parts.count > 1 ? (parts[0], parts.dropFirst().joined(separator: ": ")) : (t, "")
            add(c, t2.isEmpty ? t : t2, it["link"], "We Work Remotely", it["description"] ?? "")
        }
    }
    return out
}

// MARK: 2. Careers sites from the Common Crawl web index

/// Careers sites on hiring systems, from the public Common Crawl web index (free, no key).
/// Big wildcard queries time out, so this asks one result page at a time, works through different pages
/// each run (remembered in `state`), retries, and falls back to older crawls.
func commonCrawlTokens(_ state: inout J, pagesPerPattern: Int = 8) -> [Hit] {
    var info: [J] = []
    for attempt in 0..<5 {          // the index is often slow to answer; keep trying
        info = dicts(jget("https://index.commoncrawl.org/collinfo.json", timeout: 90))
        if !info.isEmpty { break }
        Thread.sleep(forTimeInterval: Double(15 * (attempt + 1)))
    }
    if info.isEmpty { log("common crawl: index list unavailable this run"); return [] }
    var offsets = dict(state["ccPages"])
    var out: [Hit] = []
    let patterns: [(String, String?)] = [("boards.greenhouse.io/*", nil), ("job-boards.greenhouse.io/*", nil), ("jobs.lever.co/*", nil), ("jobs.ashbyhq.com/*", nil),
                                         ("apply.workable.com/*", nil), ("jobs.smartrecruiters.com/*", nil), ("myworkdayjobs.com", "domain"),
                                         ("recruitee.com", "domain"), ("breezy.hr", "domain")]
    func fetch(_ url: String) throws -> String {
        var last: Error = WebError(description: "no answer")
        for attempt in 0..<3 {
            do { return try get(url, timeout: 90) } catch { last = error; Thread.sleep(forTimeInterval: Double(4 * (attempt + 1))) }
        }
        throw last
    }
    for (pattern, match) in patterns {
        var got = false
        for crawl in info.prefix(3) {          // newest crawl first, then older ones
            let api = str(crawl["cdx-api"]), id = str(crawl["id"])
            var base = ["url": pattern, "output": "json", "fl": "url", "collapse": "urlkey"]
            if let match { base["matchType"] = match }
            var n = 0
            do {
                var q = base; q["showNumPages"] = "true"
                n = int(dict(try JSONSerialization.jsonObject(with: Data(try fetch(api + query(q)).utf8)))["pages"])
            } catch { log("common crawl pages: \(pattern) \(id) \(error)"); continue }
            if n <= 0 { continue }
            let key = id + "|" + pattern
            let start = offsets[key] != nil ? int(offsets[key]) : Int.random(in: 0..<n)
            for i in 0..<min(pagesPerPattern, n) {
                let page = (start + i) % n
                var q = base; q["page"] = String(page)
                guard let text = try? fetch(api + query(q)) else { log("common crawl: \(pattern) page \(page) failed"); continue }
                got = true
                for line in text.split(separator: "\n") {
                    guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) else { continue }
                    out.append(contentsOf: detect(str(dict(obj)["url"])).prefix(1))
                }
            }
            offsets[key] = (start + pagesPerPattern) % n
            if got { break }
        }
        log("common crawl: \(pattern) -> \(out.count) so far")
    }
    state["ccPages"] = offsets
    return uniq(out)
}

/// Hiring systems a listing leads to: in its link, or on the page it opens.
func trace(_ link: String) -> [Hit] {
    let hits = detect(link)
    if !hits.isEmpty { return hits }
    guard let page = try? get(link, timeout: 15) else { return [] }
    return detect(page)
}

// MARK: 3. Candidate job boards

let candidateSources: [J] = [
    ["name": "Jobspresso", "kind": "rss", "url": "https://jobspresso.co/?feed=job_feed",
     "fields": ["id": "guid|link", "title": "title", "company": "job_listing:company", "location": "job_listing:location", "desc": "description", "posted": "pubDate", "url": "link"]],
    ["name": "Remote.co", "kind": "rss", "url": "https://remote.co/remote-jobs/feed/",
     "fields": ["id": "guid|link", "title": "title", "company": "job_listing:company", "desc": "description", "posted": "pubDate", "url": "link"]],
    ["name": "NoDesk", "kind": "rss", "url": "https://nodesk.co/remote-jobs/index.xml",
     "fields": ["id": "guid|link", "title": "title", "desc": "description", "posted": "pubDate", "url": "link"], "companyFromTitle": true],
    ["name": "Real Work From Anywhere", "kind": "rss", "url": "https://www.realworkfromanywhere.com/rss.xml",
     "fields": ["id": "guid|link", "title": "title", "desc": "description", "posted": "pubDate", "url": "link"], "companyFromTitle": true],
    ["name": "Remote First Jobs", "kind": "rss", "url": "https://remotefirstjobs.com/rss/jobs.rss",
     "fields": ["id": "guid|link", "title": "title", "desc": "description", "posted": "pubDate", "url": "link"], "companyFromTitle": true],
    ["name": "Dynamite Jobs", "kind": "rss", "url": "https://dynamitejobs.com/feed",
     "fields": ["id": "guid|link", "title": "title", "desc": "description", "posted": "pubDate", "url": "link"], "companyFromTitle": true],
    ["name": "Authentic Jobs", "kind": "rss", "url": "https://authenticjobs.com/feed/",
     "fields": ["id": "guid|link", "title": "title", "company": "job_listing:company", "desc": "description", "posted": "pubDate", "url": "link"]],
]

let seedBoards = ["https://www.governmentjobs.com", "https://www.roberthalf.com", "https://www.randstadusa.com",
    "https://jobs.aarp.org", "https://www.schoolspring.com", "https://joinhandshake.com",
    "https://www.insurancejobs.com", "https://www.workforgood.org",
    "https://jobspresso.co", "https://remote.co", "https://nodesk.co", "https://www.realworkfromanywhere.com",
    "https://remotefirstjobs.com", "https://dynamitejobs.com", "https://authenticjobs.com", "https://www.virtualvocations.com",
    "https://remoteleaf.com", "https://www.workingnomads.com", "https://justremote.co", "https://remotive.com", "https://www.remotehub.com",
    "https://jobgether.com", "https://www.flexjobs.com", "https://remoteyeah.com", "https://www.skipthedrive.com", "https://www.remotejobs.org",
    "https://4dayweek.io", "https://remotebase.com", "https://workew.com", "https://www.powertofly.com", "https://www.hireremote.io",
    "https://remote.io", "https://www.remotewoman.com", "https://jobsforher.com", "https://www.remoterocketship.com", "https://www.workremotely.io",
    "https://remotejobs.io", "https://www.remotecrew.io", "https://www.remotesource.com", "https://remoteafrica.io", "https://www.wfh.io",
    "https://www.hiringcafe.com", "https://hiring.cafe", "https://www.builtin.com", "https://www.themuse.com", "https://www.idealist.org",
    "https://www.workforgood.org", "https://www.higheredjobs.com", "https://www.schoolspring.com", "https://www.govtjobs.com",
    "https://www.governmentjobs.com", "https://www.healthecareers.com", "https://www.healthjobsnationwide.com", "https://www.insurancejobs.com",
    "https://www.greatinsurancejobs.com", "https://www.bankjobs.com", "https://www.efinancialcareers.com", "https://www.callcenterjobs.com",
    "https://www.customerservicejobs.com", "https://www.dataentryjobs.org", "https://www.ratracerebellion.com", "https://www.thepennyhoarder.com/jobs",
    "https://www.workathomewoman.com", "https://www.remotejobs.com", "https://www.jobspresso.co", "https://www.jobbatical.com",
    "https://www.wellfound.com", "https://www.ycombinator.com/jobs", "https://www.dice.com", "https://www.techjobsforgood.com",
    "https://www.otta.com", "https://welcometothejungle.com", "https://www.outerjoin.us", "https://www.remotive.io", "https://landing.jobs",
    "https://www.whoishiring.io", "https://www.remotepython.com", "https://larajobs.com", "https://vuejobs.com", "https://www.golangprojects.com",
    "https://www.flexhired.com", "https://www.virtualassistantjobs.com", "https://www.chatsupportjobs.com", "https://www.remoteok.io"]
private let reJobby = Rx("(?i)(job|remote|career|work|hire|hiring|talent)")
private let reNotBoards = Rx("(?i)(greenhouse|lever\\.co|ashbyhq|workable|smartrecruiters|recruitee|breezy|myworkday|icims|linkedin|indeed|glassdoor|facebook|twitter|google|apple|youtube|medium|github)")
private let reLinkInText = Rx("https?://[^\\s\"'<>]+")
private let reFeedLink = Rx("<link[^>]+type=\"application/(?:rss|atom)\\+xml\"[^>]+href=\"([^\"]+)\"")
private let reJobTitle = Rx("(?i)\\b(representative|specialist|agent|assistant|coordinator|manager|analyst|engineer|developer|designer|writer|support|associate|clerk|nurse|recruiter|accountant|sales)\\b")

/// Finds job boards on its own: hosts seen in listings plus a seed list, then feed autodiscovery on each home page.
func discoverFeeds(_ listings: [Listing]) -> [J] {
    var hosts = Set<String>()
    for l in listings {
        for u in [l.link] + reLinkInText.all(l.text).prefix(20).map({ $0[0] }) {
            let h = hostOf(u)
            if !h.isEmpty && reJobby.matches(h) && !reNotBoards.matches(h) { hosts.insert(h) }
        }
    }
    let homes = Array(uniq(seedBoards + hosts.sorted().map { "https://" + $0 }).prefix(400))
    return pmap(homes, 10) { home -> J? in
        guard let page = try? get(home, timeout: 12) else { return nil }
        var feeds = reFeedLink.all(page).map { $0[1] }
        feeds += ["/feed/", "/?feed=job_feed", "/jobs.rss", "/rss", "/remote-jobs/feed/", "/feed.xml", "/jobs/feed"].map { join(home, $0) }
        for f in uniq(feeds.map { join(home, $0) }) {
            if let spec = feedSpec(home, f) { return spec }
        }
        return nil
    }.compactMap { $0 }
}

/// A source description for a feed that really lists jobs, or nil.
func feedSpec(_ home: String, _ feed: String) -> J? {
    guard let raw = try? get(feed, headers: ["Accept": "application/rss+xml, text/xml"], timeout: 12) else { return nil }
    let (titles, tags, _) = feedTitles(raw)
    if titles.count < 10 || Double(titles.filter { reJobTitle.matches($0) }.count) < Double(titles.count) * 0.6 { return nil }   // not a job feed
    var fields: J = ["id": "guid|link", "title": "title", "desc": "content:encoded|description", "posted": "pubDate|published|updated", "url": "link"]
    var hostName = (URL(string: home)?.host ?? home)
    if hostName.hasPrefix("www.") { hostName = String(hostName.dropFirst(4)) }
    let name = (hostName.split(separator: ".").first.map(String.init) ?? hostName).replacingOccurrences(of: "-", with: " ").capitalized
    var spec: J = ["name": name, "kind": "rss", "url": feed, "remote": false, "note": "found automatically"]
    let local = Set(tags.map { $0.split(whereSeparator: { $0 == "}" || $0 == ":" }).last.map(String.init) ?? $0 })
    if let comp = ["company", "company_name", "companyName"].first(where: { local.contains($0) }) {
        fields["company"] = comp
        if local.contains("location") { fields["location"] = "location" }
    } else if Double(titles.filter { $0.contains(": ") }.count) > Double(titles.count) * 0.6 {
        spec["companyFromTitle"] = true
    } else if Double(titles.filter { $0.contains(" at ") }.count) > Double(titles.count) * 0.6 {
        spec["titleFormat"] = "title at company"
    } else {
        return nil   // can't tell which company posted it
    }
    spec["fields"] = fields
    return spec
}

func sourceWorks(_ spec: J) -> Bool {
    if str(spec["kind"]) == "rss" {
        guard let raw = try? get(str(spec["url"]), headers: ["Accept": "application/rss+xml, text/xml"]) else { return false }
        return feedTitles(raw).titles.count >= 3
    }
    return truthy(jget(str(spec["url"])))
}

// MARK: Putting it together

func discover() {
    let catalogPath = "catalog/catalog.json", candidatesPath = "catalog/candidates.json"
    let old = dict(readJSON(catalogPath))
    let oldCompanies = dicts(old["companies"])
    var known = Set<String>()
    let resources = root.appendingPathComponent("swift/Sources/ScoutCore/Resources")
    for f in (try? FileManager.default.contentsOfDirectory(atPath: resources.path)) ?? [] where f.hasPrefix("seed_") && f.hasSuffix(".json") {
        for c in dicts(readJSON("swift/Sources/ScoutCore/Resources/" + f)) {
            known.insert(str(c["name"]).lowercased())
            var u = str(c["url"]).lowercased()
            while u.hasSuffix("/") { u.removeLast() }
            known.insert(u)
        }
    }

    let listings = boardListings()
    log("\(listings.count) job board listings")
    var links: [String] = [], byLink: [String: String] = [:]
    var signals: [String: Signals] = [:]
    for l in listings where !l.company.isEmpty && !reGeneric.matches(l.company) {
        if byLink[l.link] == nil { byLink[l.link] = l.company; links.append(l.link) }
        let s = signals[l.company.lowercased()] ?? Signals()
        signals[l.company.lowercased()] = s
        s.boards.insert(l.board); s.listings += 1
        if rePay.matches(l.text) { s.paid += 1 }
        if scamPatterns.contains(where: { $0.matches(l.title + " " + l.text) }) { s.scams += 1 }
    }
    var foundOrder: [Hit] = [], found: [Hit: String] = [:]
    func note(_ h: Hit, _ company: String) { if found[h] == nil { found[h] = company; foundOrder.append(h) } }
    for l in listings where !l.company.isEmpty && !reGeneric.matches(l.company) {   // hiring-system links inside descriptions
        for h in detect(l.text).prefix(1) { note(h, l.company) }
    }
    let toTrace = Array(links.prefix(5000))
    for (link, hits) in zip(toTrace, pmap(toTrace, 24, trace)) {
        for h in hits.prefix(1) { note(h, byLink[link] ?? "") }
    }
    log("\(found.count) hiring systems found")

    // Careers sites from the web index: check a fresh batch each run (thousands over a few days).
    var cands = dict(readJSON(candidatesPath))
    if cands["checked"] == nil { cands["checked"] = J() }
    var checkedBefore = dict(cands["checked"])
    let pool = commonCrawlTokens(&cands).filter { checkedBefore[$0.key] == nil }
    log("\(pool.count) unchecked careers sites from the web index")
    for h in pool.prefix(4000) {
        note(h, "")
        checkedBefore[h.key] = today()
    }
    cands["checked"] = checkedBefore

    // Verify new candidates and re-check existing ones.
    var todo: [(Hit, String)] = foundOrder.map { ($0, found[$0] ?? "") }
    for c in oldCompanies where truthy(c["token"]) { todo.append((Hit(ats: str(c["ats"]), token: str(c["token"])), str(c["name"]))) }
    var seen = Set<Hit>()
    let checking = todo.filter { seen.insert($0.0).inserted }
    let results = pmap(checking, 32) { verify($0.0) }

    struct Eligible { let hit: Hit; let url: String; let name: String; let total: Int; let usr: Int; let sig: Signals; let prev: J }
    var eligible: [Eligible] = []
    for ((h, given), r) in zip(checking, results) {
        let url = boardURL(h)
        let fallback = h.ats == "Workday" ? (h.token.split(separator: ".").first.map(String.init) ?? h.token) : h.token
        let name = (r.name.flatMap { $0.isEmpty ? nil : $0 } ?? (given.isEmpty ? fallback : given)).trimmingCharacters(in: .whitespaces)
        if r.total < 3 || (r.usRemote < 1 && usOpenings.get(h) < 1) || reGeneric.matches(name) { continue }        // Keep the reputation checks for all work arrangements.
        if foreignOnly(name) || url.contains("-CA/") || url.hasSuffix("-CA") { continue }   // "Sodexo Canada Ltd", ".../fr-CA/NAV_Careers"
        if known.contains(name.lowercased()) || known.contains(url.lowercased()) { continue }   // already built into the app
        let sig = signals[name.lowercased()] ?? signals[(found[h] ?? "").lowercased()] ?? Signals()
        let prev = oldCompanies.first { str($0["atsUrl"]) == url } ?? [:]
        eligible.append(Eligible(hit: h, url: url, name: name, total: r.total, usr: r.usRemote, sig: sig, prev: prev))
    }

    var keep: [String: J] = [:]
    for (e, rep) in zip(eligible, pmap(eligible, 24) { reputation($0.url, $0.total, $0.sig, $0.prev) }) {
        let (score, why, host) = rep
        if score < 50 { continue }
        keep[e.url] = ["name": e.name, "group": industryGroup(sampleTitles.get(e.hit)), "url": e.url, "ats": e.hit.ats, "atsUrl": e.url, "token": e.hit.token,
                       "openings": e.total, "usRemote": e.usr, "usLocated": usOpenings.get(e.hit), "reputation": score, "signals": why, "website": null(host),
                       "firstSeen": truthy(e.prev["firstSeen"]) ? str(e.prev["firstSeen"]) : today(), "checked": today()]
    }
    log("\(keep.count) companies kept")

    var sources = zip(candidateSources, pmap(candidateSources, 8, sourceWorks)).filter { $0.1 }.map { $0.0 }
    let builtIn: Set<String> = ["remotive.com", "himalayas.app", "remoteok.com", "jobicy.com", "themuse.com", "weworkremotely.com",
                                "workingnomads.com", "arbeitnow.com", "usajobs.gov", "adzuna.com", "jooble.org"]
    var hosts = builtIn.union(sources.map { hostOf(str($0["url"])) })
    for spec in discoverFeeds(listings) {
        let h = hostOf(str(spec["url"]))
        if !h.isEmpty && !hosts.contains(h) { sources.append(spec); hosts.insert(h) }
    }
    log("working new boards: \(sources.map { str($0["name"]) })")

    // One entry per company: the same board spelled with different capitals ("AbbVie", "abbvie"), or a company with
    // several Workday sites, would otherwise be searched more than once. Keep the board with the most openings.
    var best: [String: J] = [:]
    for c in keep.values {
        let k = str(c["name"]).lowercased()
        if let b = best[k], int(b["openings"]) >= int(c["openings"]) { continue }
        best[k] = c
    }
    log("\(keep.count - best.count) duplicate boards left out")
    let companies = best.values.sorted { str($0["name"]).lowercased() < str($1["name"]).lowercased() }
    let catalog: J = ["version": 1, "updated": nowStamp(), "companies": companies, "sources": sources,
                      "disabledSources": old["disabledSources"] ?? [Any]()]
    writeJSON(catalog, catalogPath)
    writeJSON(cands, candidatesPath, pretty: false)
    print("Shared list: \(companies.count) companies, \(sources.count) extra boards")
}
