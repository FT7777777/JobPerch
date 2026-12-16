import Foundation

/// The shared list of companies and job boards that keeps growing on its own.
/// A scheduled GitHub Action finds employers that post US remote jobs, checks that their hiring sites work,
/// tests new job boards, and publishes catalog/catalog.json. JobPerch downloads it once a day.
public struct CatalogFile: Codable, Sendable {
    public var version: Int
    public var updated: String
    public var companies: [CatalogCompany]
    public var sources: [SourceSpec]
    public var disabledSources: [String]?
}

public struct CatalogCompany: Codable, Sendable {
    public var name: String
    public var group: String?
    public var url: String
    public var ats: String?
    public var atsUrl: String?
    /// 0–100 from public signals (job boards it posts on, openings, pay shown, website age, no scam signs).
    public var reputation: Int?
    public var signals: [String]?
    public var website: String?
}

public enum Catalog {
    public static var remoteURLs: [String] { AppInfo.repos.map { "https://raw.githubusercontent.com/\($0)/main/catalog/catalog.json" } }

    static func localFile(_ store: Store) -> URL { store.dir.appendingPathComponent("catalog.json") }

    static func cached(_ store: Store) -> CatalogFile? {
        guard let d = try? Data(contentsOf: localFile(store)) else { return nil }
        return try? JSONDecoder().decode(CatalogFile.self, from: d)
    }

    /// Downloads the shared list (at most once a day unless forced) and adds companies you don't have.
    /// Returns the names of companies added.
    @discardableResult
    public static func refresh(_ store: Store, force: Bool = false) async -> [String] {
        let st = store.state
        guard st.settings.useCatalog else { return [] }
        if !force, let t = st.catalogUpdated, Date().timeIntervalSince(t) < 20 * 3600 { return [] }
        var found: (data: Data, file: CatalogFile)?
        for url in remoteURLs {
            if let d = try? await Net.data(url), let c = try? JSONDecoder().decode(CatalogFile.self, from: d) { found = (d, c); break }
        }
        guard let f = found else { return [] }
        let d = f.data, cat = f.file
        try? d.write(to: localFile(store), options: .atomic)
        var added: [String] = []
        store.write { cs, state, _ in
            var have = Set(cs.map { $0.name.lowercased() } + cs.map { normURL($0.url) } + state.removed)
            // Keep shared-list companies' industry up to date (the robot works it out from what they hire for).
            let groups = Dictionary(cat.companies.compactMap { c in c.group.map { (normURL(c.url), $0) } }, uniquingKeysWith: { a, _ in a })
            for i in cs.indices where cs[i].origin == "catalog" {
                if let g = groups[normURL(cs[i].url)], g != cs[i].group { cs[i].group = g }
            }
            for c in cat.companies where (c.reputation ?? 100) >= state.settings.minReputation && !have.contains(c.name.lowercased()) && !have.contains(normURL(c.url)) {
                var n = Company(id: slug(c.name) + "-c", name: c.name, group: c.group ?? "Shared list", url: c.url, enabled: true, origin: "catalog")
                if let a = c.ats, readers[a] != nil { n.ats = a; n.atsUrl = c.atsUrl ?? c.url }
                cs.append(n); added.append(c.name)
                have.insert(c.name.lowercased()); have.insert(normURL(c.url))
            }
            // Retire shared-list companies the list has dropped (hiring page closed, a duplicate, or found to hire
            // only outside the US), so searches don't keep checking them. Companies you've used stay.
            var mine = Set(state.favoriteCompanies.map { $0.lowercased() })
            for t in state.tracker.values { mine.insert(t.job.company.lowercased()) }
            for s in state.savedJobs.values { mine.insert(s.job.company.lowercased()) }
            let gone = retiredCatalogCompanies(cs, listed: cat.companies, keep: mine)
            if !gone.isEmpty {
                cs.removeAll { gone.contains($0.id) }
                state.bump(Counter.catalogRetired, by: gone.count)
            }
            state.catalogUpdated = Date()
            state.bump(Counter.catalogAdded, by: added.count)
        }
        store.persist()
        return added
    }

    /// Built-in job boards plus any the shared list adds, minus any it switches off.
    static func cachedSources(_ store: Store) -> [SourceSpec] { cached(store)?.sources ?? [] }

    public static func activeSources(_ store: Store) -> [SourceSpec] {
        var byName: [String: SourceSpec] = [:]
        var order: [String] = []
        for s in builtInSources() { byName[s.name] = s; order.append(s.name) }
        if store.settings.useCatalog, let cat = cached(store) {
            for s in cat.sources {
                if byName[s.name] == nil { order.append(s.name) }
                byName[s.name] = s
            }
            for n in cat.disabledSources ?? [] { byName[n] = nil }
        }
        // Boards this Mac found by itself.
        for s in Discovery.sources(store) where byName[s.name] == nil { byName[s.name] = s; order.append(s.name) }
        return order.compactMap { byName[$0] }.filter { $0.enabled ?? true }
    }
}

/// IDs of shared-list companies on this Mac to remove: ones the shared list no longer has, and extra copies of the
/// same company. Never your own companies, nor ones named in `keep` (favorites, saved jobs, applications).
/// Does nothing when the downloaded list looks broken (fewer than 300 companies).
public func retiredCatalogCompanies(_ cs: [Company], listed: [CatalogCompany], keep: Set<String>) -> Set<String> {
    guard listed.count >= 300 else { return [] }
    var urls = Set<String>()
    for c in listed {
        urls.insert(normURL(c.url))
        if let a = c.atsUrl { urls.insert(normURL(a)) }
    }
    var gone = Set<String>()
    var seen = Set<String>()
    // Companies still on the list first, so a duplicate that's still listed is the copy that stays.
    let fromList = cs.filter { $0.origin == "catalog" }
    let ordered = fromList.filter { urls.contains(normURL($0.url)) || urls.contains(normURL($0.atsUrl)) }
        + fromList.filter { !(urls.contains(normURL($0.url)) || urls.contains(normURL($0.atsUrl))) }
    for c in ordered {
        let name = c.name.lowercased()
        if keep.contains(name) { seen.insert(name); continue }
        let stillListed = urls.contains(normURL(c.url)) || urls.contains(normURL(c.atsUrl))
        if !stillListed || seen.contains(name) { gone.insert(c.id) } else { seen.insert(name) }
    }
    return gone
}
