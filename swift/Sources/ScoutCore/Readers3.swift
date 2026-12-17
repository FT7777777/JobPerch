import Foundation

// MARK: - Oracle Recruiting Cloud

@Sendable func readOracle(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    guard let u = URL(string: link), let h = u.host else { throw ReplyError() }
    let site = lastPathPart(link, after: "sites")
    let host = "\(u.scheme ?? "https")://\(h)"
    var seen: [String: J] = [:]
    let words = sc.employerTerms(30)
    let deadline = Date().addingTimeInterval(22)
    var successful = 0
    var firstError: Error?
    for q in words {
        try Task.checkCancellation()
        let remaining = deadline.timeIntervalSinceNow
        if remaining <= 0 { break }
        let api = host + "/hcmRestApi/resources/latest/recruitingCEJobRequisitions?onlyData=true&expand=requisitionList.secondaryLocations"
            + "&finder=findReqs;siteNumber=\(site),limit=50,keyword=%22\(q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? q)%22,sortBy=POSTING_DATES_DESC"
        do {
            let res = try await withTimeout(min(8, remaining)) { try await Net.json(api) }
            guard res["items"].isArray else { throw ReplyError() }
            let groups = res["items"].array
            guard groups.allSatisfy({ $0["requisitionList"].isArray }) else { throw ReplyError() }
            successful += 1
            for it in groups {
                for r in it["requisitionList"].array where !r["Id"].string.trimmed.isEmpty { seen[r["Id"].string] = r }
            }
        } catch {
            try Task.checkCancellation()
            if firstError == nil { firstError = error }
            if shouldStopEmployerQueries(error) { break }
        }
    }
    if successful == 0, let firstError { throw firstError }
    let cands = seen.values.filter { sc.wantTitle($0["Title"].string) && sc.recent(parseAnyTime($0["PostedDate"].string)) }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let r = cands[i]
        progress(r["Title"].string)
        let loc = combinedPostingLocations(r["PrimaryLocation"].string, r["secondaryLocations"].array.map { $0["Name"].string })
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
    let deadline = Date().addingTimeInterval(22)
    var successful = 0
    var firstError: Error?
    for q in sc.employerTerms(16) {
        try Task.checkCancellation()
        let remaining = deadline.timeIntervalSinceNow
        if remaining <= 0 { break }
        do {
            let api = host + "/api/apply/v2/jobs?domain=\(esc(domain))&start=0&num=50&sort_by=timestamp&query=\(esc(q))"
            let res = try await withTimeout(min(8, remaining)) { try await Net.json(api) }
            guard res["positions"].isArray else { throw ReplyError() }
            successful += 1
            for p in res["positions"].array where !p["id"].string.trimmed.isEmpty { seen[p["id"].string] = p }
        } catch {
            try Task.checkCancellation()
            if firstError == nil { firstError = error }
            if shouldStopEmployerQueries(error) { break }
        }
    }
    if successful == 0, let firstError { throw firstError }
    @Sendable func posted(_ p: J) -> Date? { let t = p["t_create"].double; return t > 0 ? Date(timeIntervalSince1970: t) : nil }
    let cands = seen.values.filter { sc.wantTitle($0["name"].string) && sc.recent(posted($0)) }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let p = cands[i]
        progress(p["name"].string)
        let id = p["id"].string
        let d = try? await Net.cachedJSON(host + "/api/apply/v2/jobs/\(id)?domain=\(esc(domain))")
        let desc = stripHTML(d?["job_description"].string ?? "")
        let locs = p["locations"].array.map { $0.string }
        let wo = p["work_location_option"].string
        var r = Raw(id: "ef:\(domain):\(id)", title: p["name"].string)
        r.location = combinedPostingLocations(p["location"].string, locs)
        r.workplace = wo
        r.remote = wo.lowercased().contains("remote") || reStrongRemote.matches(desc)
        r.desc = desc; r.posted = posted(p)
        let canon = p["canonicalPositionUrl"].string
        r.url = canon.isEmpty ? host + "/careers/job/\(id)?domain=\(domain)" : canon
        out.with { $0.append(r) }
    }
    return out.get
}

/// A short page or a repeated page ends the bounded UKG search.
func ukgHasMorePostings(received: Int, uniqueAdded: Int, pageSize: Int) -> Bool {
    pageSize > 0 && received >= pageSize && uniqueAdded > 0
}

// MARK: - UKG (UltiPro)

@Sendable func readUKG(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    guard let base = Rx(#"https?://[^/]+/[A-Z0-9]+/JobBoard/[a-f0-9\-]{36}"#).first(link) else { throw ReplyError() }
    let deadline = Date().addingTimeInterval(22)
    var postings: [J] = []
    var seen = Set<String>()
    let pageSize = 100
    for page in 0..<3 {
        try Task.checkCancellation()
        let remaining = deadline.timeIntervalSinceNow
        if remaining <= 0 { break }
        do {
            let response = try await withTimeout(min(8, remaining)) {
                let body: [String: Any] = [
                    "opportunitySearch": ["Top": pageSize, "Skip": page * pageSize, "QueryString": "",
                                          "OrderBy": [["Value": "postedDateDesc", "PropertyName": "PostedDate", "Ascending": false]],
                                          "Filters": [Any]()] as [String: Any],
                    "matchCriteria": ["PreferredJobs": [Any](), "Educations": [Any](), "LicenseAndCertifications": [Any](), "Skills": [Any](),
                                      "hasNoLicenses": false, "SkippedSkills": [Any]()] as [String: Any],
                ]
                return try await Net.postJSON(base + "/JobBoardView/LoadSearchResults", body: body)
            }
            guard response["opportunities"].isArray else { throw ReplyError() }
            let batch = response["opportunities"].array
            let countBefore = postings.count
            for job in batch {
                let id = job["Id"].string.trimmed
                if !id.isEmpty && seen.insert(id).inserted { postings.append(job) }
            }
            // Stop if the endpoint ignores Skip and repeats its first page.
            if !ukgHasMorePostings(received: batch.count, uniqueAdded: postings.count - countBefore, pageSize: pageSize) { break }
        } catch {
            try Task.checkCancellation()
            if page == 0 { throw error }
            break
        }
    }
    let cands = postings.filter { sc.wantTitle($0["Title"].string) && sc.recent(parseAnyTime($0["PostedDate"].string)) }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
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
        let brief = stripHTML(o["BriefDescription"].string)
        guard !brief.trimmed.isEmpty || !desc.trimmed.isEmpty else { return }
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
    guard !guid.isEmpty else { throw ReplyError() }
    let res = try await Net.json("https://recruiting.paylocity.com/recruiting/v2/api/feed/jobs/" + guid)
    guard res["jobs"].isArray else { throw ReplyError() }
    return res["jobs"].array.compactMap { j in
        guard !j["jobId"].string.trimmed.isEmpty, !j["displayUrl"].string.trimmed.isEmpty,
              sc.wantTitle(j["title"].string), sc.recent(parseAnyTime(j["publishedDate"].string)) else { return nil }
        let jl = j["jobLocation"]
        var r = Raw(id: "pl:" + j["jobId"].string, title: j["title"].string)
        let disp = jl["locationDisplayName"].string
        r.location = disp.isEmpty ? [jl["city"].string, jl["state"].string].filter { !$0.trimmed.isEmpty }.joined(separator: ", ") : disp
        r.remote = j["isRemote"].bool; r.desc = stripHTML(j["description"].string)
        r.posted = parseAnyTime(j["publishedDate"].string); r.url = j["displayUrl"].string
        return r
    }
}

// MARK: - Rippling

@Sendable func readRippling(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let name = lastPathPart(link)
    let api = "https://api.rippling.com/platform/api/ats/v1/board/\(name)/jobs"
    let response = try await Net.json(api)
    guard response.isArray else { throw ReplyError() }
    var seen = Set<String>()
    let list = response.array.filter { j in
        let id = j["uuid"].string.trimmed
        return !id.isEmpty && sc.wantTitle(j["name"].string) && seen.insert(id).inserted
    }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, list.count) { i in
        let j = list[i]
        progress(j["name"].string)
        guard let d = try? await Net.cachedJSON(api + "/" + esc(j["uuid"].string)) else { return }
        let posted = parseAnyTime(d["createdOn"].string)
        guard sc.recent(posted) else { return }
        var pay = ""
        if let p = d["payRangeDetails"].array.first { pay = formatRange(p["rangeStart"].double, p["rangeEnd"].double, interval: p["frequency"].string) }
        let desc = stripHTML(d["description"]["role"].string)
        guard !desc.trimmed.isEmpty else { return }
        var r = Raw(id: "rp:" + j["uuid"].string, title: j["name"].string)
        r.location = j["workLocation"]["label"].string; r.remote = reStrongRemote.matches(desc); r.desc = desc
        r.posted = posted
        r.url = j["url"].string.isEmpty ? "https://ats.rippling.com/\(name)/jobs/\(j["uuid"].string)" : j["url"].string
        r.pay = pay
        out.with { $0.append(r) }
    }
    return out.get
}
