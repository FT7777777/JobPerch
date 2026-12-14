import Foundation

// MARK: - Oracle Recruiting Cloud

@Sendable func readOracle(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    guard let u = URL(string: link), let h = u.host else { throw ReplyError() }
    let site = lastPathPart(link, after: "sites")
    let host = "\(u.scheme ?? "https")://\(h)"
    var seen: [String: J] = [:]
    let words = sc.terms(30)
    for q in words {
        let api = host + "/hcmRestApi/resources/latest/recruitingCEJobRequisitions?onlyData=true&expand=requisitionList.secondaryLocations"
            + "&finder=findReqs;siteNumber=\(site),limit=50,keyword=%22\(q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? q)%22,sortBy=POSTING_DATES_DESC"
        do {
            let res = try await Net.json(api)
            for it in res["items"].array { for r in it["requisitionList"].array { seen[r["Id"].string] = r } }
        } catch {
            if seen.isEmpty && q == words[0] { throw error }
        }
    }
    let cands = seen.values.filter { sc.wantTitle($0["Title"].string) && sc.recent(parseAnyTime($0["PostedDate"].string)) }
    let out = Locked([Raw]())
    await parallel(4, cands.count) { i in
        let r = cands[i]
        progress(r["Title"].string)
        var loc = r["PrimaryLocation"].string
        for s in r["secondaryLocations"].array { loc += "; " + s["Name"].string }
        var desc = "", wp = r["WorkplaceType"].string
        let id = r["Id"].string
        if let d = try? await Net.cachedJSON(host + "/hcmRestApi/resources/latest/recruitingCEJobRequisitionDetails?expand=all&onlyData=true&finder=ById;Id=%22\(id)%22,siteNumber=\(site)"),
           d["items"].array.count > 0 {
            let it = d["items"][0]
            desc = stripHTML(it["ExternalDescriptionStr"].string + " " + it["ExternalResponsibilitiesStr"].string + " " + it["ExternalQualificationsStr"].string)
            if !it["WorkplaceType"].string.isEmpty { wp = it["WorkplaceType"].string }
        }
        var raw = Raw(id: "or:\(h):\(id)", title: r["Title"].string)
        raw.location = loc; raw.workplace = wp; raw.remote = reStrongRemote.matches(desc); raw.desc = desc
        raw.posted = parseAnyTime(r["PostedDate"].string)
        raw.url = host + "/hcmUI/CandidateExperience/en/sites/\(site)/job/\(id)"
        out.with { $0.append(raw) }
    }
    return out.get
}

// MARK: - Eightfold

@Sendable func readEightfold(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    guard let u = URL(string: link), let h = u.host else { throw ReplyError() }
    let domain = queryValue(link, "domain")
    let host = "\(u.scheme ?? "https")://\(h)"
    var seen: [String: J] = [:]
    for q in sc.terms(16) {
        do {
            let res = try await Net.json(host + "/api/apply/v2/jobs?domain=\(esc(domain))&start=0&num=50&sort_by=timestamp&query=\(esc(q))")
            for p in res["positions"].array { seen[p["id"].string] = p }
        } catch {
            if seen.isEmpty && q == "remote" { throw error }
        }
    }
    @Sendable func posted(_ p: J) -> Date? { let t = p["t_create"].double; return t > 0 ? Date(timeIntervalSince1970: t) : nil }
    let cands = seen.values.filter { sc.wantTitle($0["name"].string) && sc.recent(posted($0)) }
    let out = Locked([Raw]())
    await parallel(4, cands.count) { i in
        let p = cands[i]
        progress(p["name"].string)
        let id = p["id"].string
        let d = try? await Net.cachedJSON(host + "/api/apply/v2/jobs/\(id)?domain=\(esc(domain))")
        let desc = stripHTML(d?["job_description"].string ?? "")
        let locs = p["locations"].array.map { $0.string }
        let wo = p["work_location_option"].string
        var r = Raw(id: "ef:\(domain):\(id)", title: p["name"].string)
        r.location = locs.count > 1 ? locs.joined(separator: "; ") : p["location"].string
        r.workplace = wo
        r.remote = wo.lowercased().contains("remote") || reStrongRemote.matches(desc)
        r.desc = desc; r.posted = posted(p)
        let canon = p["canonicalPositionUrl"].string
        r.url = canon.isEmpty ? host + "/careers/job/\(id)?domain=\(domain)" : canon
        out.with { $0.append(r) }
    }
    return out.get
}

// MARK: - UKG (UltiPro)

@Sendable func readUKG(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    guard let base = Rx(#"https?://[^/]+/[A-Z0-9]+/JobBoard/[a-f0-9\-]{36}"#).first(link) else { throw ReplyError() }
    let body: [String: Any] = [
        "opportunitySearch": ["Top": 100, "Skip": 0, "QueryString": "",
                              "OrderBy": [["Value": "postedDateDesc", "PropertyName": "PostedDate", "Ascending": false]],
                              "Filters": [Any]()] as [String: Any],
        "matchCriteria": ["PreferredJobs": [Any](), "Educations": [Any](), "LicenseAndCertifications": [Any](), "Skills": [Any](),
                          "hasNoLicenses": false, "SkippedSkills": [Any]()] as [String: Any],
    ]
    let res = try await Net.postJSON(base + "/JobBoardView/LoadSearchResults", body: body)
    let cands = res["opportunities"].array.filter { sc.wantTitle($0["Title"].string) && sc.recent(parseAnyTime($0["PostedDate"].string)) }
    let out = Locked([Raw]())
    await parallel(4, cands.count) { i in
        let o = cands[i]
        progress(o["Title"].string)
        let locs: [String] = o["Locations"].array.map { l in
            let s = l["LocalizedDescription"].string
            if !s.isEmpty { return s }
            let st = l["Address"]["State"]["Code"].string
            return l["Address"]["City"].string + (st.isEmpty ? "" : ", " + st)
        }
        let detail = base + "/OpportunityDetail?opportunityId=" + o["Id"].string
        let page = (try? await Net.cachedText(detail)) ?? ""
        let desc = stripHTML(page)
        let lt = o["JobLocationType"].string.lowercased()
        let brief = o["BriefDescription"].string
        var r = Raw(id: "ukg:" + o["Id"].string, title: o["Title"].string)
        r.location = locs.joined(separator: "; "); r.workplace = lt
        r.remote = lt.contains("remote") || reStrongRemote.matches(brief + " " + desc)
        r.desc = brief + " " + desc; r.posted = parseAnyTime(o["PostedDate"].string); r.url = detail
        out.with { $0.append(r) }
    }
    return out.get
}

// MARK: - Paylocity

@Sendable func readPaylocity(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let guid = Rx(#"[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}"#).first(link) ?? ""
    let res = try await Net.json("https://recruiting.paylocity.com/recruiting/v2/api/feed/jobs/" + guid)
    return res["jobs"].array.compactMap { j in
        guard sc.wantTitle(j["title"].string) else { return nil }
        let jl = j["jobLocation"]
        var r = Raw(id: "pl:" + j["jobId"].string, title: j["title"].string)
        let disp = jl["locationDisplayName"].string
        r.location = disp.isEmpty ? jl["city"].string + ", " + jl["state"].string : disp
        r.remote = j["isRemote"].bool; r.desc = stripHTML(j["description"].string)
        r.posted = parseAnyTime(j["publishedDate"].string); r.url = j["displayUrl"].string
        return r
    }
}

// MARK: - Rippling

@Sendable func readRippling(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let name = lastPathPart(link)
    let api = "https://api.rippling.com/platform/api/ats/v1/board/\(name)/jobs"
    let list = try await Net.json(api).array.filter { sc.wantTitle($0["name"].string) }
    let out = Locked([Raw]())
    await parallel(4, list.count) { i in
        let j = list[i]
        progress(j["name"].string)
        let d = try? await Net.cachedJSON(api + "/" + j["uuid"].string)
        var pay = ""
        if let p = d?["payRangeDetails"].array.first { pay = formatRange(p["rangeStart"].double, p["rangeEnd"].double, interval: p["frequency"].string) }
        let desc = stripHTML(d?["description"]["role"].string ?? "")
        var r = Raw(id: "rp:" + j["uuid"].string, title: j["name"].string)
        r.location = j["workLocation"]["label"].string; r.remote = reStrongRemote.matches(desc); r.desc = desc
        r.posted = parseAnyTime(d?["createdOn"].string ?? "")
        r.url = j["url"].string.isEmpty ? "https://ats.rippling.com/\(name)/jobs/\(j["uuid"].string)" : j["url"].string
        r.pay = pay
        out.with { $0.append(r) }
    }
    return out.get
}
