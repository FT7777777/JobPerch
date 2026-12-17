import Foundation

// MARK: - Discovery on this Mac
//
// After searches, JobPerch looks for new employers and job boards by itself, with no help from GitHub:
//  • Employers seen on job boards whose listings couldn't be traced: it guesses their hiring-system name
//    (Greenhouse, Lever, Ashby, Workable, SmartRecruiters, Recruitee, Breezy), and adds the company if that system
//    has several openings including one matching your work arrangements and state.
//  • Employers whose listings lead to their own careers site: it opens the site to see which hiring system runs it
//    (Workday, iCIMS, Phenom, UKG and the others JobPerch reads) and adds the company, so all its jobs get searched.
//  • Job boards: it reads the feed a job site announces on its home page or tries the usual feed addresses (on job
//    sites it comes across and a starter list), and keeps a feed only if it really lists jobs with a company for each.
// What it has tried is remembered (discovery.json) and tried again after 30 days, since things change.

struct DiscoveryState: Codable {
    var triedTokens: [String: Date] = [:]
    var triedHosts: [String: Date] = [:]
    var sources: [SourceSpec] = []
    var lastRun: Date?
    /// When each thing it added started failing ("board:Name" or a company id), to clean up what has died.
    var failingSince: [String: Date]?
    /// Job sites it found that have no feed it can read (shown as quick links), and ones you removed.
    var sites: [String: Date]?
    var removedSites: [String]?
    var lastHealthCheck: Date?
    var searchScope: String?
}

public enum Discovery {
    static func file(_ store: Store) -> URL { store.dir.appendingPathComponent("discovery.json") }

    static func load(_ store: Store) -> DiscoveryState {
        guard let d = try? Data(contentsOf: file(store)), let s = try? JSONDecoder().decode(DiscoveryState.self, from: d) else { return DiscoveryState() }
        return s
    }
    static func save(_ s: DiscoveryState, _ store: Store) {
        if let d = try? JSONEncoder().encode(s) { try? d.write(to: file(store), options: .atomic) }
    }

    /// What discovery has done so far, for the Discovery panel.
    public struct Summary: Sendable { public let lastRun: Date?; public let boards: [String]; public let checkedCompanies: Int; public let checkedSites: Int }
    public static func summary(_ store: Store) -> Summary {
        let s = load(store)
        return Summary(lastRun: s.lastRun, boards: s.sources.map(\.name), checkedCompanies: s.triedTokens.count, checkedSites: s.triedHosts.count)
    }

    /// Job sites it found but can't read, newest first, for quick links.
    public static func foundSites(_ store: Store) -> [String] {
        (load(store).sites ?? [:]).sorted { $0.value > $1.value }.map(\.key)
    }
    public static func removeSite(_ host: String, _ store: Store) {
        var s = load(store)
        s.sites?[host] = nil
        s.removedSites = Array(Set((s.removedSites ?? []) + [host]))
        save(s, store)
    }
    private static let reJobbyHost = Rx(#"(?i)(job|career|remote|hire|hiring|talent|work|gig|vacanc)"#)
    private static let reEmployerSub = Rx(#"(?i)^(careers?|jobs?|apply|recruiting|talent|hr|workforce)\."#)

    /// Job boards found on this Mac (added to the search alongside the built-in and shared ones).
    public static func sources(_ store: Store) -> [SourceSpec] { load(store).sources }

    /// Starter job sites to look for feeds on.
    static let seedSites = ["https://www.randstadusa.com", "https://www.roberthalf.com", "https://jobs.aarp.org",
        "https://www.schoolspring.com", "https://www.idealist.org", "https://www.builtin.com",
        "https://www.dice.com", "https://www.governmentjobs.com", "https://www.snagajob.com",
        "https://jobspresso.co", "https://nodesk.co", "https://remotefirstjobs.com", "https://authenticjobs.com",
        "https://remoteleaf.com", "https://justremote.co", "https://www.remotehub.com", "https://jobgether.com", "https://remoteyeah.com",
        "https://www.skipthedrive.com", "https://www.remotejobs.org", "https://4dayweek.io", "https://workew.com", "https://www.hireremote.io",
        "https://remote.io", "https://www.remotewoman.com", "https://www.workremotely.io", "https://remotejobs.io", "https://www.wfh.io",
        "https://www.ratracerebellion.com", "https://www.workathomewoman.com", "https://www.virtualassistantjobs.com", "https://www.remotecrew.io",
        "https://www.dynamitejobs.com", "https://www.realworkfromanywhere.com", "https://www.remotesource.com", "https://www.outerjoin.us",
        "https://www.callcenterjobs.com", "https://www.customerservicejobs.com", "https://www.chatsupportjobs.com", "https://www.dataentryjobs.org",
        "https://www.remotejobs.com", "https://www.flexhired.com", "https://www.insurancejobs.com", "https://www.healthecareers.com",
        "https://www.workforgood.org", "https://www.higheredjobs.com", "https://www.remotehunt.com", "https://www.jobsinremote.com",
        "https://www.careeronestop.org", "https://careers.georgia.gov", "https://www.worksourcegaportal.com", "https://www.usajobs.gov"]
    private static let reFeedLink = Rx(#"(?i)<link[^>]+type=["']application/(?:rss|atom)\+xml["'][^>]*href=["']([^"']+)["']"#)
    static let feedPaths = ["/feed", "/feed/", "/rss", "/rss.xml", "/jobs/feed", "/jobs.rss", "/jobs/rss", "/remote-jobs/feed/", "/?feed=job_feed", "/index.xml", "/feed.xml", "/atom.xml"]
    private static let jobTitle = Rx(#"(?i)\b(representative|specialist|agent|assistant|coordinator|manager|analyst|engineer|developer|designer|writer|support|associate|clerk|nurse|recruiter|accountant|sales|advisor|technician|administrator)\b"#)

    /// Runs after searches, at most every 3 hours (or when forced). Returns (companies added, boards added).
    @discardableResult
    public static func run(_ store: Store, force: Bool = false, log: (@Sendable (String) -> Void)? = nil) async -> (companies: [String], boards: [String]) {
        guard store.settings.discoverOnDevice else { return ([], []) }
        var st = load(store)
        let settings = store.settings
        let scope = settings.searchStates.sorted().joined(separator: ",") + "|" + settings.workModes.map(\.rawValue).sorted().joined(separator: ",")
        if st.searchScope != scope {
            st.triedTokens.removeAll()
            st.lastRun = nil
            st.searchScope = scope
        }
        if !force, let last = st.lastRun, Date().timeIntervalSince(last) < 3 * 3600 { return ([], []) }
        st.lastRun = Date()
        // Forget attempts older than 30 days (they're due again anyway), so this file stays small for years.
        let month = Date().addingTimeInterval(-30 * 86400)
        st.triedTokens = st.triedTokens.filter { $0.value > month }
        st.triedHosts = st.triedHosts.filter { $0.value > month }
        save(st, store)

        let (companies, results) = store.read { c, _, r in (c, r) }
        var have = Set(companies.map { $0.name.lowercased() })
        for k in store.state.removed { have.insert(k) }

        // 1. Employers on job boards that aren't in your list yet.
        var names: [String: Int] = [:]
        for j in results where settings.workModes.contains(j.workMode) && j.scamPts == 0 && readers[j.source] == nil && !j.company.isEmpty && !have.contains(j.company.lowercased()) {
            names[j.company, default: 0] += 1
        }
        let candidates = names.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map(\.key).filter { due(st.triedTokens[$0.lowercased()]) }.prefix(80)
        let found = Locked([Company]())
        await parallel(8, candidates.count) { i in
            let name = Array(candidates)[i]
            guard !Task.isCancelled else { return }
            if let c = await findHiringSystem(name, settings: settings) { found.with { $0.append(c) } }
        }
        for n in candidates { st.triedTokens[n.lowercased()] = Date() }

        // 1b. Listings that lead to an employer's own careers site: open it and see which hiring system it runs on
        //     (Workday, iCIMS, Phenom, UKG and the rest JobPerch can read), so all their jobs can be searched directly.
        // A failed ATS-name guess must not block a verified employer career link.
        let discovered = Set(found.get.map { $0.name.lowercased() })
        var sites: [String: String] = [:]   // company -> careers link
        for j in results where settings.workModes.contains(j.workMode) && j.scamPts == 0 && readers[j.source] == nil && !j.company.isEmpty && !j.followUrl.isEmpty && j.applyVia.isEmpty {
            let k = j.company.lowercased()
            guard !have.contains(k), !discovered.contains(k), sites[k] == nil, due(st.triedTokens["site:" + k]),
                  !isJobBoard(j.followUrl), linkMatchesCompany(j.followUrl, j.company) else { continue }
            sites[k] = j.followUrl
        }
        let siteList = Array(sites.sorted { $0.key < $1.key }.prefix(30))
        await parallel(6, siteList.count) { i in
            let (key, link) = siteList[i]
            guard let name = results.first(where: { $0.company.lowercased() == key && $0.followUrl == link })?.company else { return }
            let d = await detectATS(link)
            guard !d.ats.isEmpty, readers[d.ats] != nil, !d.url.isEmpty else { return }
            // Retain the tenant-specific board address rather than collapsing shared ATS hosts.
            let c = company(name, d.ats, d.url)
            found.with { $0.append(c) }
        }
        for (n, _) in siteList { st.triedTokens["site:" + n.lowercased()] = Date() }

        var added: [String] = []
        let newOnes = found.get
        if !newOnes.isEmpty {
            store.write { cs, state, _ in
                for c in newOnes where !state.removed.contains(c.name.lowercased()) && !state.removed.contains(normURL(c.url)) && !cs.contains(where: { $0.name.lowercased() == c.name.lowercased() || normURL($0.url) == normURL(c.url) }) {
                    cs.append(c); added.append(c.name)
                }
                state.bump(Counter.discovered, by: added.count)
            }
        }

        // 2. Job boards.
        var hosts = seedSites
        for j in results {
            for link in [j.url, j.followUrl] where !link.isEmpty {
                if let u = URL(string: link), let h = u.host, isJobBoard(link) == false, companyBoardLink(link) == nil {
                    hosts.append("https://" + h)
                }
            }
        }
        let known = Set((builtInSources() + st.sources + (Catalog.cachedSources(store))).compactMap { URL(string: $0.url)?.host?.replacingOccurrences(of: "www.", with: "") })
        var seen = Set<String>()
        let todo = hosts.filter { h in
            let key = (URL(string: h)?.host ?? h).replacingOccurrences(of: "www.", with: "")
            guard !known.contains(key), due(st.triedHosts[key]), seen.insert(key).inserted else { return false }
            return true
        }.prefix(40)
        let boards = Locked([SourceSpec]())
        let noFeed = Locked([String]())
        let seeds = Set(seedSites)
        await parallel(6, todo.count) { i in
            let home = Array(todo)[i]
            let r = await findFeed(home)
            if let s = r.spec { boards.with { $0.append(s) } }
            else if r.loaded {
                // A live job site with nothing to read: keep it as a quick link (job sites only, not employers' careers pages).
                let host = (URL(string: home)?.host ?? "").replacingOccurrences(of: "www.", with: "")
                if !host.isEmpty, seeds.contains(home) || (reJobbyHost.matches(host) && !reEmployerSub.matches(host)) { noFeed.with { $0.append(host) } }
            }
        }
        var quickSites: [String: Date] = st.sites ?? [:]
        let removed = Set(st.removedSites ?? [])
        for h in noFeed.get where !removed.contains(h) { quickSites[h] = quickSites[h] ?? Date() }
        for spec in boards.get { if let h = URL(string: spec.url)?.host?.replacingOccurrences(of: "www.", with: "") { quickSites[h] = nil } }
        if quickSites.count > 40 {
            let newest = quickSites.sorted { $0.value > $1.value }.prefix(40)
            quickSites = Dictionary(uniqueKeysWithValues: newest.map { ($0.key, $0.value) })
        }
        st.sites = quickSites
        for h in todo { st.triedHosts[(URL(string: h)?.host ?? h).replacingOccurrences(of: "www.", with: "")] = Date() }
        let newBoards = boards.get
        st.sources += newBoards
        await cleanUp(&st, store, log: log)
        save(st, store)
        if !newBoards.isEmpty { store.write { _, state, _ in state.bump(Counter.boardsFound, by: newBoards.count) } }
        store.persist()
        log?("discovery: \(added.count) companies, \(newBoards.count) boards")
        return (added, newBoards.map(\.name))
    }

    /// Weekly: drops job boards it found whose feeds have been dead for 6 weeks, and switches off companies it
    /// found that have failed every check for 2 months. Sites come and go; this keeps searches fast and clean.
    static func cleanUp(_ st: inout DiscoveryState, _ store: Store, log: (@Sendable (String) -> Void)?) async {
        if let last = st.lastHealthCheck, Date().timeIntervalSince(last) < 7 * 86400 { return }
        st.lastHealthCheck = Date()
        var failing = st.failingSince ?? [:]
        let now = Date()
        // Boards found on this Mac.
        let specs = st.sources
        let alive = Locked([String: Bool]())
        await parallel(6, specs.count) { i in
            let spec = specs[i]
            var ok = true   // only plain feed addresses are checked here
            if spec.kind == "rss" && !spec.url.contains("{") {
                ok = ((try? await Net.data(spec.url)).map { parseRSS($0).count >= 3 }) ?? false
            }
            alive.with { $0[spec.name] = ok }
        }
        var dropped: [String] = []
        st.sources = specs.filter { spec in
            let key = "board:" + spec.name
            if alive.get[spec.name] ?? true { failing[key] = nil; return true }
            let since = failing[key] ?? now
            failing[key] = since
            if now.timeIntervalSince(since) > 42 * 86400 {
                dropped.append(spec.name)
                failing[key] = nil
                return false
            }
            return true
        }
        // Companies found on this Mac or from the shared list.
        var off: [String] = []
        store.write { cs, _, _ in
            for i in cs.indices where (cs[i].origin == "auto" || cs[i].origin == "catalog") && cs[i].enabled {
                let bad = cs[i].lastStatus == "error" || cs[i].lastStatus == "unsupported"
                if !bad { if cs[i].lastStatus == "ok" || cs[i].lastStatus == "nomatch" { failing[cs[i].id] = nil }; continue }
                let since = failing[cs[i].id] ?? now
                failing[cs[i].id] = since
                if now.timeIntervalSince(since) > 60 * 86400 {
                    cs[i].enabled = false
                    cs[i].lastNote = "Switched off by JobPerch: its careers site stopped working for 2 months. Turn it back on any time."
                    off.append(cs[i].name)
                    failing[cs[i].id] = nil
                }
            }
        }
        st.failingSince = failing
        if !dropped.isEmpty || !off.isEmpty { log?("cleanup: dropped boards \(dropped), switched off \(off)") }
    }

    /// Not tried yet, or last tried over 30 days ago (companies start hiring remotely, sites add feeds).
    static func due(_ last: Date?) -> Bool { last.map { Date().timeIntervalSince($0) > 30 * 86400 } ?? true }

    static func matchesOpening(_ item: J, settings: Settings) -> Bool {
        let loc = item["location"]
        let title = [item["title"], item["text"], item["name"]].map { $0.string }.first { !$0.isEmpty } ?? ""
        var raw = Raw(id: "", title: title)
        let country = [item["country_code"], loc["country"]["id"], loc["country"]]
            .map { $0.string.uppercased() }.first { $0.count == 2 } ?? ""
        if !country.isEmpty && country != "US" { return false }
        let places = [loc["name"], loc["fullLocation"], loc, item["categories"]["location"],
                      item["city"], item["state"], item["region"], loc["city"], loc["region"], item["country"]]
        raw.location = places.map { $0.string }.filter { !$0.isEmpty }.joined(separator: ", ")
        raw.remote = item["isRemote"].bool || item["telecommuting"].bool || item["remote"].bool
            || loc["remote"].bool || loc["is_remote"].bool
        raw.workplace = [item["workplaceType"], item["workplace"], item["workplace_type"], loc["workplaceType"]]
            .map { $0.string }.joined(separator: " ")
        raw.desc = stripHTML(item["description"].string)
        guard let mode = postingMode(raw), settings.workModes.contains(mode),
              !foreignOnly(location: raw.location, desc: raw.desc, pay: "") else { return false }
        if mode != .remote { return !localPostingStates(location: raw.location, title: raw.title, description: raw.desc).isDisjoint(with: settings.searchStates) }
        return !Set(eligibleRemoteStateCodes(location: raw.location, workplace: raw.workplace, title: raw.title, description: raw.desc)).isDisjoint(with: settings.searchStates)
    }

    static func findHiringSystem(_ name: String, settings: Settings) async -> Company? {
        let words = name.lowercased().replacingOccurrences(of: "&", with: "and")
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty && !["inc", "llc", "corp", "co", "ltd", "the"].contains($0) }
        guard !words.isEmpty else { return nil }
        var tokens = Array(Set([words.joined(), words.joined(separator: "-")])).filter { $0.count >= 4 }
        // Many hiring-site names are just the first word ("Acme Health Services" → "acme"). Only systems that
        // report the company's name (Greenhouse, Workable, SmartRecruiters, Breezy) can confirm it, which they do below.
        if words.count >= 2, words[0].count >= 5, !tokens.contains(words[0]) { tokens.append(words[0]) }
        for t in tokens {
            if Task.isCancelled { return nil }
            let firstOnly = words.count >= 2 && t == words[0]   // a guess that needs the name confirmed
            // Greenhouse (its board name must match the company).
            if let meta = try? await Net.json("https://boards-api.greenhouse.io/v1/boards/\(t)"),
               meta["name"].string.lowercased().filter(\.isLetter).hasPrefix(words.joined().prefix(5)),
               let jobs = try? await Net.json("https://boards-api.greenhouse.io/v1/boards/\(t)/jobs") {
                let list = jobs["jobs"].array
                if list.count >= 3 && list.contains(where: { matchesOpening($0, settings: settings) }) { return company(name, "Greenhouse", "https://boards.greenhouse.io/\(t)") }
            }
            if !firstOnly, let jobs = try? await Net.json("https://api.lever.co/v0/postings/\(t)?mode=json") {
                let list = jobs.array
                if list.count >= 3 && list.contains(where: { matchesOpening($0, settings: settings) }) { return company(name, "Lever", "https://jobs.lever.co/\(t)") }
            }
            if let w = try? await Net.json("https://apply.workable.com/api/v1/widget/accounts/\(t)"),
               w["name"].string.lowercased().filter(\.isLetter).hasPrefix(words.joined().prefix(5)) {
                let list = w["jobs"].array
                if list.count >= 3 && list.contains(where: { matchesOpening($0, settings: settings) }) { return company(name, "Workable", "https://apply.workable.com/\(t)") }
            }
            if let sr = try? await Net.json("https://api.smartrecruiters.com/v1/companies/\(t)/postings?limit=100") {
                let list = sr["content"].array
                let ok = list.first.map { squash($0["company"]["name"].string).hasPrefix(squash(words.joined()).prefix(5)) } ?? false
                if ok && list.count >= 3 && list.contains(where: { matchesOpening($0, settings: settings) }) { return company(name, "SmartRecruiters", "https://jobs.smartrecruiters.com/\(t)") }
            }
            if let rc = try? await Net.json("https://\(t).recruitee.com/api/offers/") {
                let list = rc["offers"].array
                let ok = (!firstOnly && t.count >= 6) || (list.first.map { squash($0["company_name"].string).hasPrefix(squash(words.joined()).prefix(5)) } ?? false)
                if ok && list.count >= 3 && list.contains(where: { matchesOpening($0, settings: settings) }) { return company(name, "Recruitee", "https://\(t).recruitee.com") }
            }
            if let bz = try? await Net.json("https://\(t).breezy.hr/json") {
                let list = bz.array
                let ok = list.first.map { squash($0["company"]["name"].string).hasPrefix(squash(words.joined()).prefix(5)) } ?? false
                if ok && list.count >= 3 && list.contains(where: { matchesOpening($0, settings: settings) }) { return company(name, "Breezy", "https://\(t).breezy.hr") }
            }
            if !firstOnly, let board = try? await Net.json("https://api.ashbyhq.com/posting-api/job-board/\(t)") {
                let list = board["jobs"].array
                if list.count >= 3 && list.contains(where: { matchesOpening($0, settings: settings) }) { return company(name, "Ashby", "https://jobs.ashbyhq.com/\(t)") }
            }
        }
        return nil
    }

    static func company(_ name: String, _ ats: String, _ url: String) -> Company {
        var c = Company(id: slug(name) + "-found", name: name, group: "Found on this Mac", url: url, enabled: true, origin: "auto")
        c.ats = ats; c.atsUrl = url
        return c
    }

    /// Looks for a job feed on a site; keeps it only if it lists real jobs with a company for each.
    static func findFeed(_ home: String) async -> (spec: SourceSpec?, loaded: Bool) {
        let base = home.hasSuffix("/") ? String(home.dropLast()) : home
        // Feeds the site announces on its home page come first, then the usual addresses.
        var links: [String] = []
        var loaded = false
        if let page = try? await Net.text(base) {
            loaded = true
            for g in reFeedLink.allGroups(page) {
                let href = g[1].replacingOccurrences(of: "&amp;", with: "&")
                if let u = URL(string: href, relativeTo: URL(string: base + "/")) { links.append(u.absoluteString) }
            }
        }
        links += feedPaths.map { base + $0 }
        var seen = Set<String>()
        for link in links where seen.insert(link).inserted {
            guard let data = try? await Net.data(link), data.count > 500 else { continue }
            let items = parseRSS(data)
            guard items.count >= 10 else { continue }
            let titles = items.map { $0["title"].string }
            guard titles.filter({ jobTitle.matches($0) }).count * 10 >= titles.count * 6 else { continue }
            var spec: [String: Any] = ["kind": "rss", "url": link, "remote": false, "note": "found on this Mac",
                                       "fields": ["id": "guid|link", "title": "title", "desc": "content:encoded|description", "posted": "pubDate|published|updated", "url": "link"]]
            var fields = spec["fields"] as! [String: String]
            if let name = ["company", "companyName", "company_name"].first(where: { k in items.prefix(10).filter({ !$0[k].string.isEmpty }).count >= 7 }) {
                fields["company"] = name
            }
            else if titles.filter({ $0.contains(": ") }).count * 10 >= titles.count * 6 { spec["companyFromTitle"] = true }
            else if titles.filter({ $0.contains(" at ") }).count * 10 >= titles.count * 6 { spec["titleFormat"] = "title at company" }
            else { return (nil, loaded) }   // can't tell who's hiring
            fields["location"] = "location|job_location|job:location|city"
            fields["workplace"] = "workplaceType|workplace_type|workplace|job:workplace"
            fields["remote"] = "remote|isRemote"
            spec["fields"] = fields
            let host = (URL(string: base)?.host ?? base).replacingOccurrences(of: "www.", with: "")
            spec["name"] = host.split(separator: ".").first.map { $0.replacingOccurrences(of: "-", with: " ").capitalized } ?? host
            guard let d = try? JSONSerialization.data(withJSONObject: spec), let s = try? JSONDecoder().decode(SourceSpec.self, from: d) else { return (nil, loaded) }
            return (s, loaded)
        }
        return (nil, loaded)
    }
}
