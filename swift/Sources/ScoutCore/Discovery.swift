import Foundation

// MARK: - Discovery on this Mac
//
// After searches, WFH Scout looks for new employers and job boards by itself, with no help from GitHub:
//  • Employers seen on job boards whose listings couldn't be traced: it guesses their hiring-system name
//    (Greenhouse, Lever, Ashby), and adds the company if that system has several openings including US-remote ones.
//  • Job boards: it tries the usual feed addresses on job sites it comes across (and a starter list), and keeps
//    a feed only if it really lists jobs with a company named for each one.
// What it has already tried is remembered (discovery.json) so each run looks at new things.

struct DiscoveryState: Codable {
    var triedTokens: [String: Date] = [:]
    var triedHosts: [String: Date] = [:]
    var sources: [SourceSpec] = []
    var lastRun: Date?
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

    /// Job boards found on this Mac (added to the search alongside the built-in and shared ones).
    public static func sources(_ store: Store) -> [SourceSpec] { load(store).sources }

    /// Starter job sites to look for feeds on.
    static let seedSites = ["https://jobspresso.co", "https://nodesk.co", "https://remotefirstjobs.com", "https://authenticjobs.com",
        "https://remoteleaf.com", "https://justremote.co", "https://www.remotehub.com", "https://jobgether.com", "https://remoteyeah.com",
        "https://www.skipthedrive.com", "https://www.remotejobs.org", "https://4dayweek.io", "https://workew.com", "https://www.hireremote.io",
        "https://remote.io", "https://www.remotewoman.com", "https://www.workremotely.io", "https://remotejobs.io", "https://www.wfh.io",
        "https://www.ratracerebellion.com", "https://www.workathomewoman.com", "https://www.virtualassistantjobs.com", "https://www.remotecrew.io",
        "https://www.dynamitejobs.com", "https://www.realworkfromanywhere.com", "https://www.remotesource.com", "https://www.outerjoin.us"]
    static let feedPaths = ["/feed", "/feed/", "/rss", "/rss.xml", "/jobs/feed", "/jobs.rss", "/jobs/rss", "/remote-jobs/feed/", "/?feed=job_feed", "/index.xml", "/feed.xml", "/atom.xml"]
    private static let jobTitle = Rx(#"(?i)\b(representative|specialist|agent|assistant|coordinator|manager|analyst|engineer|developer|designer|writer|support|associate|clerk|nurse|recruiter|accountant|sales|advisor|technician|administrator)\b"#)

    /// Runs after searches, at most every 3 hours (or when forced). Returns (companies added, boards added).
    @discardableResult
    public static func run(_ store: Store, force: Bool = false, log: (@Sendable (String) -> Void)? = nil) async -> (companies: [String], boards: [String]) {
        guard store.settings.discoverOnDevice else { return ([], []) }
        var st = load(store)
        if !force, let last = st.lastRun, Date().timeIntervalSince(last) < 3 * 3600 { return ([], []) }
        st.lastRun = Date(); save(st, store)

        let (companies, results) = store.read { c, _, r in (c, r) }
        var have = Set(companies.map { $0.name.lowercased() })
        for k in store.state.removed { have.insert(k) }

        // 1. Employers on job boards that aren't in your list yet.
        var names: [String: Int] = [:]
        for j in results where readers[j.source] == nil && !j.company.isEmpty && !have.contains(j.company.lowercased()) {
            names[j.company, default: 0] += 1
        }
        let candidates = names.sorted { $0.value > $1.value }.map(\.key).filter { st.triedTokens[$0.lowercased()] == nil }.prefix(80)
        let found = Locked([Company]())
        await parallel(8, candidates.count) { i in
            let name = Array(candidates)[i]
            if let c = await findHiringSystem(name) { found.with { $0.append(c) } }
        }
        for n in candidates { st.triedTokens[n.lowercased()] = Date() }
        var added: [String] = []
        let newOnes = found.get
        if !newOnes.isEmpty {
            store.write { cs, state, _ in
                for c in newOnes where !cs.contains(where: { $0.name.lowercased() == c.name.lowercased() || normURL($0.url) == normURL(c.url) }) {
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
            guard !known.contains(key), st.triedHosts[key] == nil, seen.insert(key).inserted else { return false }
            return true
        }.prefix(40)
        let boards = Locked([SourceSpec]())
        await parallel(6, todo.count) { i in
            let home = Array(todo)[i]
            if let s = await findFeed(home) { boards.with { $0.append(s) } }
        }
        for h in todo { st.triedHosts[(URL(string: h)?.host ?? h).replacingOccurrences(of: "www.", with: "")] = Date() }
        let newBoards = boards.get
        st.sources += newBoards
        save(st, store)
        if !newBoards.isEmpty { store.write { _, state, _ in state.bump(Counter.boardsFound, by: newBoards.count) } }
        store.persist()
        log?("discovery: \(added.count) companies, \(newBoards.count) boards")
        return (added, newBoards.map(\.name))
    }

    /// Guesses the employer's hiring-system name and checks it has real US-remote openings.
    static func findHiringSystem(_ name: String) async -> Company? {
        let words = name.lowercased().replacingOccurrences(of: "&", with: "and")
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty && !["inc", "llc", "corp", "co", "ltd", "the"].contains($0) }
        guard !words.isEmpty else { return nil }
        let tokens = Array(Set([words.joined(), words.joined(separator: "-")])).filter { $0.count >= 4 }
        for t in tokens {
            // Greenhouse (its board name must match the company).
            if let meta = try? await Net.json("https://boards-api.greenhouse.io/v1/boards/\(t)"),
               meta["name"].string.lowercased().filter(\.isLetter).hasPrefix(words.joined().prefix(5)),
               let jobs = try? await Net.json("https://boards-api.greenhouse.io/v1/boards/\(t)/jobs") {
                let list = jobs["jobs"].array
                let remote = list.filter { locationCheck($0["location"]["name"].string, remoteFlag: false) != nil }.count
                if list.count >= 3 && remote >= 1 { return company(name, "Greenhouse", "https://boards.greenhouse.io/\(t)") }
            }
            if let jobs = try? await Net.json("https://api.lever.co/v0/postings/\(t)?mode=json") {
                let list = jobs.array
                let remote = list.filter { locationCheck($0["categories"]["location"].string, remoteFlag: $0["workplaceType"].string == "remote") != nil }.count
                if list.count >= 3 && remote >= 1 { return company(name, "Lever", "https://jobs.lever.co/\(t)") }
            }
            if let w = try? await Net.json("https://apply.workable.com/api/v1/widget/accounts/\(t)"),
               w["name"].string.lowercased().filter(\.isLetter).hasPrefix(words.joined().prefix(5)) {
                let list = w["jobs"].array
                let remote = list.filter { $0["telecommuting"].bool || locationCheck($0["country"].string + " " + $0["city"].string, remoteFlag: false) != nil }.count
                if list.count >= 3 && remote >= 1 { return company(name, "Workable", "https://apply.workable.com/\(t)") }
            }
            if let sr = try? await Net.json("https://api.smartrecruiters.com/v1/companies/\(t)/postings?limit=100") {
                let list = sr["content"].array
                let ok = list.first.map { squash($0["company"]["name"].string).hasPrefix(squash(words.joined()).prefix(5)) } ?? false
                let remote = list.filter { $0["location"]["remote"].bool }.count
                if ok && list.count >= 3 && remote >= 1 { return company(name, "SmartRecruiters", "https://jobs.smartrecruiters.com/\(t)") }
            }
            if let board = try? await Net.json("https://api.ashbyhq.com/posting-api/job-board/\(t)") {
                let list = board["jobs"].array
                let remote = list.filter { locationCheck($0["location"].string, remoteFlag: $0["isRemote"].bool) != nil }.count
                if list.count >= 3 && remote >= 1 { return company(name, "Ashby", "https://jobs.ashbyhq.com/\(t)") }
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
    static func findFeed(_ home: String) async -> SourceSpec? {
        let base = home.hasSuffix("/") ? String(home.dropLast()) : home
        for path in feedPaths {
            guard let data = try? await Net.data(base + path), data.count > 500 else { continue }
            let items = parseRSS(data)
            guard items.count >= 10 else { continue }
            let titles = items.map { $0["title"].string }
            guard titles.filter({ jobTitle.matches($0) }).count * 10 >= titles.count * 6 else { continue }
            var spec: [String: Any] = ["kind": "rss", "url": base + path, "remote": false, "note": "found on this Mac",
                                       "fields": ["id": "guid|link", "title": "title", "desc": "content:encoded|description", "posted": "pubDate|published|updated", "url": "link"]]
            var fields = spec["fields"] as! [String: String]
            if items.prefix(10).filter({ !$0["company"].string.isEmpty }).count >= 7 { fields["company"] = "company" }
            else if items.prefix(10).filter({ !$0["companyName"].string.isEmpty }).count >= 7 { fields["company"] = "companyName" }
            else if titles.filter({ $0.contains(": ") }).count * 10 >= titles.count * 6 { spec["companyFromTitle"] = true }
            else if titles.filter({ $0.contains(" at ") }).count * 10 >= titles.count * 6 { spec["titleFormat"] = "title at company" }
            else { return nil }   // can't tell who's hiring
            spec["fields"] = fields
            let host = (URL(string: base)?.host ?? base).replacingOccurrences(of: "www.", with: "")
            spec["name"] = host.split(separator: ".").first.map { $0.replacingOccurrences(of: "-", with: " ").capitalized } ?? host
            guard let d = try? JSONSerialization.data(withJSONObject: spec), let s = try? JSONDecoder().decode(SourceSpec.self, from: d) else { return nil }
            return s
        }
        return nil
    }
}
