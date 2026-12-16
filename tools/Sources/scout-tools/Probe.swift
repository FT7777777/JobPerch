import Foundation

// Developer checks before adding employers or job boards to the app's built-in lists.

// MARK: probe-companies: careers pages → hiring system (scripts/probe_list.json → catalog/probe_results.json)

/// Other systems the app reads; finding one of these on a careers page is enough.
private let moreSystems: [(String, Rx)] = [
    ("iCIMS", Rx("https?://[a-z0-9\\-]+\\.icims\\.com")),
    ("Oracle", Rx("https?://[a-z0-9\\-]+\\.fa\\.[a-z0-9\\-]+\\.oraclecloud\\.com/hcmUI/CandidateExperience/[a-z\\-]+/sites/[A-Za-z0-9_]+")),
    ("Eightfold", Rx("https?://[a-z0-9\\-]+\\.eightfold\\.ai/careers")),
    ("UKG", Rx("https?://recruiting2?\\.ultipro\\.com/[A-Z0-9]+/JobBoard/[a-f0-9\\-]+")),
    ("Paylocity", Rx("https?://recruiting\\.paylocity\\.com/recruiting/jobs/All/[a-f0-9\\-]+")),
    ("Jobvite", Rx("https?://jobs\\.jobvite\\.com/[a-z0-9\\-]+")),
    ("BambooHR", Rx("https?://[a-z0-9\\-]+\\.bamboohr\\.com/careers")),
    ("Rippling", Rx("https?://ats\\.rippling\\.com/[a-z0-9\\-]+")),
    ("Phenom", Rx("phenompeople|cdn\\.phenompeople\\.com")),
    ("Radancy", Rx("tbcdn\\.talentbrew\\.com|radancy")),
]

private func careersPages(_ domain: String) -> [String] {
    let d = domain.hasPrefix("www.") ? String(domain.dropFirst(4)) : domain
    return ["https://careers.\(d)", "https://jobs.\(d)", "https://www.\(d)/careers", "https://www.\(d)/careers/", "https://www.\(d)/jobs",
            "https://www.\(d)/about/careers", "https://\(d)/careers", "https://www.\(d)/company/careers", "https://www.\(d)/about-us/careers"]
}

private let reNotAlnum = Rx("[^a-z0-9 ]")

/// Likely hiring-system names for a company: "acmehealth", "acme-health", "acme".
private func guessTokens(_ name: String) -> [String] {
    let base = reNotAlnum.replace(name.lowercased(), "").split(separator: " ").map(String.init)
    var out = uniq([base.joined(), base.joined(separator: "-")] + (base.first.map { [$0] } ?? []))
    out = out.filter { $0.count > 2 }
    return out
}

private func probeCompany(_ item: J) -> J {
    let name = str(item["name"]), domain = str(item["domain"])
    let group = item["group"] != nil ? str(item["group"]) : "Call & contact centers"
    var firstPage: String?
    // 1. hiring-system links on the careers pages
    for u in careersPages(domain) {
        guard let page = try? get(u, timeout: 15) else { continue }
        if firstPage == nil { firstPage = u }
        for h in detect(page) {
            let r = verify(h)
            if r.total > 0 { return ["name": name, "group": group, "url": boardURL(h), "ats": h.ats, "openings": r.total, "remote": r.usRemote] }
        }
        for (ats, rx) in moreSystems {
            if let m = rx.first(page) {
                let link = m[0].hasPrefix("http") ? m[0] : u
                return ["name": name, "group": group, "url": link, "ats": ats, "openings": NSNull(), "remote": NSNull()]
            }
        }
    }
    // 2. guess the hiring-system name
    for tok in guessTokens(name) {
        for ats in ["Greenhouse", "Lever", "Ashby", "SmartRecruiters", "Workable"] {
            let h = Hit(ats: ats, token: tok)
            let r = verify(h)
            if r.total >= 3 { return ["name": name, "group": group, "url": boardURL(h), "ats": ats, "openings": r.total, "remote": r.usRemote] }
        }
    }
    if let firstPage { return ["name": name, "group": group, "url": firstPage, "ats": "", "openings": NSNull(), "remote": NSNull()] }
    return ["name": name, "group": group, "url": "", "ats": "", "error": "no careers page found"]
}

func probeCompanies() {
    let items = dicts(readJSON("scripts/probe_list.json"))
    let res = pmap(items, 16, probeCompany)
    writeJSON(res, "catalog/probe_results.json")
    let ok = res.filter { !str($0["ats"]).isEmpty }.count
    let page = res.filter { !str($0["url"]).isEmpty && str($0["ats"]).isEmpty }.count
    print("\(res.count) checked: \(ok) with a hiring system, \(page) with a careers page only, \(res.count - ok - page) not found")
}

// MARK: probe-boards: do candidate job boards answer? (scripts/board_candidates.json → catalog/board_results.json)

private let reFocus = Rx("(?i)(customer|support|service|call|contact|chat|data entry|admin|assistant|representative|agent|claims|billing)")

private func checkBoard(_ spec: J) -> J {
    var out: J = ["name": str(spec["name"]), "url": str(spec["url"]), "ok": false, "items": 0, "focus": 0]
    do {
        if str(spec["kind"]) == "rss" {
            let (titles, tags, how) = feedTitles(try get(str(spec["url"]), headers: ["Accept": "application/rss+xml, text/xml"], timeout: 20))
            out["items"] = titles.count
            out["focus"] = titles.filter { reFocus.matches($0) }.count
            out["sample"] = Array(titles.prefix(4)); out["tags"] = Array(tags.prefix(30)); out["read"] = how
        } else {
            let text = try get(str(spec["url"]), timeout: 20)
            let d = try JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])
            var rows = d is [Any] ? list(d) : list(dict(d)[spec["items"] != nil ? str(spec["items"]) : "jobs"])
            rows = Array(rows.dropFirst(int(spec["skip"])))
            let field = str(dict(spec["fields"])["title"])
            let titles = rows.compactMap { $0 as? J }.map { str($0[field]) }
            out["items"] = rows.count
            out["focus"] = titles.filter { reFocus.matches($0) }.count
            out["sample"] = Array(titles.prefix(4))
        }
        out["ok"] = int(out["items"]) >= 5
    } catch {
        out["error"] = String(String(describing: error).prefix(120))
    }
    return out
}

func probeBoards() {
    let cands = dicts(readJSON("scripts/board_candidates.json"))
    let res = pmap(cands, 12, checkBoard)
    writeJSON(res, "catalog/board_results.json")
    print("\(res.filter { truthy($0["ok"]) }.count) of \(res.count) boards work")
}
