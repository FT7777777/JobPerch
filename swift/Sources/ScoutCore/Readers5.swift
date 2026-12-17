import Foundation

let moreDetectPatterns: [(ats: String, re: Rx)] = [
    ("Workable", Rx(#"https?://apply\.workable\.com/[A-Za-z0-9_\-]+"#)),
    ("Jobvite", Rx(#"https?://jobs\.jobvite\.com/[A-Za-z0-9_\-]+"#)),
    ("BambooHR", Rx(#"https?://[a-z0-9\-]+\.bamboohr\.com"#)),
    ("Breezy", Rx(#"https?://[a-z0-9\-]+\.breezy\.hr"#)),
    ("Recruitee", Rx(#"https?://[a-z0-9\-]+\.recruitee\.com"#)),
]

func hostOf(_ link: String) -> String { URL(string: link)?.host ?? "" }

// MARK: - Workable

@Sendable func readWorkable(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let acct = lastPathPart(link)
    var all: [J] = []
    var token = ""
    var seenTokens = Set<String>()
    var seenCodes = Set<String>()
    let deadline = Date().addingTimeInterval(22)
    for page in 0..<5 {
        try Task.checkCancellation()
        let remaining = deadline.timeIntervalSinceNow
        if remaining <= 0 { break }
        var body: [String: Any] = ["query": "", "location": [Any](), "department": [Any](), "worktype": [Any](), "remote": [Any]()]
        if !token.isEmpty { body["token"] = token }
        do {
            let requestBody = body
            let res = try await withTimeout(min(8, remaining)) { try await Net.postJSON("https://apply.workable.com/api/v3/accounts/\(acct)/jobs", body: requestBody) }
            guard res["results"].isArray else { throw ReplyError() }
            for job in res["results"].array {
                let code = job["shortcode"].string.trimmed
                if !code.isEmpty && seenCodes.insert(code).inserted { all.append(job) }
            }
            token = res["nextPage"].string
            if token.isEmpty || !seenTokens.insert(token).inserted { break }
        } catch {
            try Task.checkCancellation()
            if page == 0 { throw error }
            break
        }
    }
    let cands = all.filter { sc.wantTitle($0["title"].string) && sc.recent(parseAnyTime($0["published"].string)) }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let j = cands[i]
        progress(j["title"].string)
        let code = j["shortcode"].string
        guard let d = try? await Net.cachedJSON("https://apply.workable.com/api/v2/accounts/\(acct)/jobs/\(code)") else { return }
        let desc = stripHTML(d["description"].string + " " + d["requirements"].string + " " + d["benefits"].string)
        guard !desc.trimmed.isEmpty else { return }
        let l = j["location"]
        var r = Raw(id: "wk:\(acct):\(code)", title: j["title"].string)
        r.location = [l["city"].string, l["region"].string, l["country"].string].filter { !$0.isEmpty }.joined(separator: ", ")
        r.workplace = j["workplace"].string
        r.remote = j["remote"].bool || r.workplace == "remote"
        r.desc = desc; r.posted = parseAnyTime(j["published"].string)
        r.url = "https://apply.workable.com/\(acct)/j/\(code)/"
        out.with { $0.append(r) }
    }
    return out.get
}

// MARK: - Jobvite

private let reJobviteRow = Rx(#"(?s)<a[^>]+href="(/[A-Za-z0-9_\-]+/job/[A-Za-z0-9]+)"[^>]*>(.*?)</a>"#)
private let reJobviteMeta = Rx(#"(?s)class="jv-job-detail-meta"[^>]*>(.*?)</p>"#)

@Sendable func readJobvite(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let co = lastPathPart(link)
    let page = try await Net.text("https://jobs.jobvite.com/\(co)/jobs")
    var seen: [String: String] = [:]
    for g in reJobviteRow.allGroups(page) { seen[g[1]] = stripHTML(g[2]) }
    let cands = seen.filter { sc.wantTitle($0.value) }.map { ($0.key, $0.value) }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let (path, title) = cands[i]
        progress(title)
        guard let detail = try? await Net.cachedText("https://jobs.jobvite.com" + path) else { return }
        let text = stripHTML(detail)
        let loc = reJobviteMeta.groups(detail).map { stripHTML($0[1]) } ?? ""
        var r = Raw(id: "jv:" + path, title: title)
        r.location = loc; r.remote = reStrongRemote.matches(text) || reRemote.matches(loc); r.desc = text
        r.url = "https://jobs.jobvite.com" + path
        out.with { $0.append(r) }
    }
    return out.get
}

// MARK: - BambooHR

@Sendable func readBambooHR(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let host = hostOf(link)
    let res = try await Net.json("https://\(host)/careers/list")
    guard res["result"].isArray else { throw ReplyError() }
    let cands = res["result"].array.filter { !$0["id"].string.trimmed.isEmpty && sc.wantTitle($0["jobOpeningName"].string) }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let j = cands[i]
        let name = j["jobOpeningName"].string
        progress(name)
        let id = j["id"].string
        guard let d = try? await Net.cachedJSON("https://\(host)/careers/\(id)/detail") else { return }
        let jo = d["result"]["jobOpening"]
        guard jo.exists, !jo["description"].string.trimmed.isEmpty else { return }
        let posted = parseAnyTime(jo["datePosted"].string)
        guard sc.recent(posted) else { return }
        let remote = j["isRemote"].bool || j["locationType"].string == "1" || jo["locationType"].string == "1"
        let desc = stripHTML(jo["description"].string) + " " + jo["compensation"].string
        var r = Raw(id: "bb:\(host):\(id)", title: name)
        r.location = [j["location"]["city"].string, j["location"]["state"].string].filter { !$0.isEmpty }.joined(separator: ", ")
        r.remote = remote || reStrongRemote.matches(desc); r.desc = desc; r.posted = posted
        let share = jo["jobOpeningShareUrl"].string
        r.url = share.isEmpty ? "https://\(host)/careers/\(id)" : share
        r.pay = parsePay(jo["compensation"].string)
        out.with { $0.append(r) }
    }
    return out.get
}

// MARK: - Breezy

@Sendable func readBreezy(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let host = hostOf(link)
    let res = try await Net.json("https://\(host)/json")
    guard res.isArray else { throw ReplyError() }
    let cands = res.array.filter { !$0["id"].string.trimmed.isEmpty && !$0["url"].string.trimmed.isEmpty && sc.wantTitle($0["name"].string) && sc.recent(parseAnyTime($0["published_date"].string)) }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let j = cands[i]
        progress(j["name"].string)
        let page = (try? await Net.cachedText(j["url"].string)) ?? ""
        var r = Raw(id: "bz:" + j["id"].string, title: j["name"].string)
        r.location = j["location"]["name"].string; r.remote = j["location"]["is_remote"].bool
        r.desc = stripHTML(page); r.posted = parseAnyTime(j["published_date"].string); r.url = j["url"].string
        r.pay = parsePay(j["salary"].string)
        out.with { $0.append(r) }
    }
    return out.get
}

// MARK: - Recruitee

@Sendable func readRecruitee(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let host = hostOf(link)
    let res = try await Net.json("https://\(host)/api/offers/")
    guard res["offers"].isArray else { throw ReplyError() }
    return res["offers"].array.compactMap { j in
        guard !j["id"].string.trimmed.isEmpty, !j["careers_url"].string.trimmed.isEmpty,
              sc.wantTitle(j["title"].string), sc.recent(parseAnyTime(j["created_at"].string)) else { return nil }
        var pay = ""
        let s = j["salary"]
        if s.exists { pay = formatRange(s["min"].double, s["max"].double, interval: s["period"].string) }
        var r = Raw(id: "rc:\(host):\(j["id"].string)", title: j["title"].string)
        r.location = j["location"].string; r.remote = j["remote"].bool
        r.desc = stripHTML(j["description"].string + " " + j["requirements"].string)
        r.posted = parseAnyTime(j["created_at"].string); r.url = j["careers_url"].string; r.pay = pay
        return r
    }
}
