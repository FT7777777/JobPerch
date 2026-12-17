import Foundation

func esc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+#?/"))) ?? s }

/// Merge structured locations without discarding a lone secondary location or
/// repeating the same address with different capitalization.
func combinedPostingLocations(_ primary: String, _ additional: [String]) -> String {
    var seen = Set<String>()
    return ([primary] + additional).map { $0.trimmed }
        .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        .joined(separator: "; ")
}

/// Use the publisher's plain text when present, otherwise recover its HTML description.
func preferredPostingDescription(_ plain: String, html: String) -> String {
    plain.trimmed.isEmpty ? stripHTML(html) : plain
}

// MARK: - Greenhouse

@Sendable func readGreenhouse(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let token = lastPathPart(link, after: "boards")
    let res = try await Net.json("https://boards-api.greenhouse.io/v1/boards/\(token)/jobs?content=true")
    guard res["jobs"].isArray else { throw ReplyError() }
    return res["jobs"].array.compactMap { j in
        guard !j["id"].string.trimmed.isEmpty, !j["absolute_url"].string.trimmed.isEmpty, sc.wantTitle(j["title"].string) else { return nil }
        let desc = stripHTML(j["content"].string)
        var r = Raw(id: "gh:" + j["id"].string, title: j["title"].string)
        r.location = j["location"]["name"].string
        r.remote = reStrongRemote.matches(desc); r.desc = desc
        r.posted = parseAnyTime(j.first("first_published", "updated_at"))
        r.url = j["absolute_url"].string
        return r
    }
}

// MARK: - Lever

@Sendable func readLever(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let co = lastPathPart(link)
    let res = try await Net.json("https://api.lever.co/v0/postings/\(co)?mode=json")
    guard res.isArray else { throw ReplyError() }
    return res.array.compactMap { j in
        guard !j["id"].string.trimmed.isEmpty, !j["hostedUrl"].string.trimmed.isEmpty, sc.wantTitle(j["text"].string) else { return nil }
        var desc = preferredPostingDescription(j["descriptionPlain"].string, html: j["description"].string) + " " + preferredPostingDescription(j["additionalPlain"].string, html: j["additional"].string)
        for l in j["lists"].array { desc += " " + l["text"].string + " " + stripHTML(l["content"].string) }
        var pay = ""
        if j["salaryRange"].exists { pay = formatRange(j["salaryRange"]["min"].double, j["salaryRange"]["max"].double, interval: j["salaryRange"]["interval"].string) }
        let all = j["categories"]["allLocations"].array.map { $0.string }
        var r = Raw(id: "lv:" + j["id"].string, title: j["text"].string)
        r.location = combinedPostingLocations(j["categories"]["location"].string, all)
        r.workplace = j["workplaceType"].string
        r.remote = r.workplace == "remote"
        r.desc = desc
        let ms = j["createdAt"].double
        r.posted = ms > 0 ? Date(timeIntervalSince1970: ms / 1000) : nil
        r.url = j["hostedUrl"].string; r.pay = pay
        return r
    }
}

// MARK: - Ashby

@Sendable func readAshby(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let org = lastPathPart(link).removingPercentEncoding ?? lastPathPart(link)
    let enc = org.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? org
    let res = try await Net.json("https://api.ashbyhq.com/posting-api/job-board/\(enc)?includeCompensation=true")
    guard res["jobs"].isArray else { throw ReplyError() }
    return res["jobs"].array.compactMap { j in
        guard !j["id"].string.trimmed.isEmpty, !j["jobUrl"].string.trimmed.isEmpty, sc.wantTitle(j["title"].string) else { return nil }
        let loc = combinedPostingLocations(j["location"].string, j["secondaryLocations"].array.map { $0["location"].string })
        var pay = ""
        let comp = j["compensation"]
        if comp.exists {
            for c in comp["summaryComponents"].array where c["compensationType"].string == "Salary" && c["minValue"].exists {
                let cur = c["currencyCode"].string
                if !cur.isEmpty && cur != "USD" { continue }
                pay = formatRange(c["minValue"].double, c["maxValue"].double, interval: c["interval"].string.contains("HOUR") ? "hour" : "year")
            }
            if pay.isEmpty { pay = parsePay(comp["compensationTierSummary"].string) }
        }
        var r = Raw(id: "ab:" + j["id"].string, title: j["title"].string)
        r.location = loc; r.workplace = j["workplaceType"].string; r.remote = j["isRemote"].bool
        r.desc = preferredPostingDescription(j["descriptionPlain"].string, html: j["descriptionHtml"].string); r.posted = parseAnyTime(j["publishedAt"].string)
        r.url = j["jobUrl"].string; r.pay = pay
        return r
    }
}

/// Stop on short or empty pages and respect a known total when supplied.
func smartRecruitersNextOffset(offset: Int, count: Int, total: Double, pageSize: Int) -> Int? {
    guard pageSize > 0, count >= pageSize, offset >= 0, offset <= Int.max - count else { return nil }
    let next = offset + count
    return total > 0 && Double(next) >= total ? nil : next
}

// MARK: - SmartRecruiters

@Sendable func readSmartRecruiters(_ sc: ScanContext, _ link: String, _ progress: @escaping Progress) async throws -> [Raw] {
    let co = lastPathPart(link)
    var seen: [String: J] = [:]
    // First pages for every keyword take priority over deeper pages.
    let queries = sc.employerTerms(16)
    var nextOffsets: [String: Int] = [:]
    let pageSize = 100
    let deadline = Date().addingTimeInterval(22)
    var successful = false
    let halted = Locked(false)
    for round in 0..<3 {
        try Task.checkCancellation()
        guard Date() < deadline, !halted.get else { break }
        let offsets = nextOffsets
        let active = round == 0 ? queries : queries.filter { offsets[$0] != nil }
        guard !active.isEmpty else { break }
        nextOffsets.removeAll(keepingCapacity: true)
        let pages: [(query: String, offset: Int, response: J)]
        do {
            pages = try await employerKeywordPages(active, concurrency: sc.keywordQueryConcurrency,
                                                    deadline: deadline, onStop: { halted.with { $0 = true } }) { q in
                let offset = offsets[q] ?? 0
                let url = "https://api.smartrecruiters.com/v1/companies/\(co)/postings?limit=\(pageSize)&offset=\(offset)&q=\(esc(q))"
                let response = try await Net.json(url)
                guard response["content"].isArray else { throw ReplyError() }
                return [(q, offset, response)]
            }
        } catch {
            try Task.checkCancellation()
            if !successful { throw error }
            break
        }
        if !pages.isEmpty { successful = true }
        for entry in pages {
            let page = entry.response["content"].array
            for job in page {
                let id = job["id"].string
                if !id.trimmed.isEmpty { seen[id] = job }
            }
            if let next = smartRecruitersNextOffset(offset: entry.offset, count: page.count,
                                                    total: entry.response["totalFound"].double, pageSize: pageSize) {
                nextOffsets[entry.query] = next
            }
        }
        if nextOffsets.isEmpty { break }
    }
    let cands: [(job: J, posted: Date?, id: String)] = seen.values.compactMap { job in
        guard sc.wantTitle(job["name"].string) else { return nil }
        let posted = parseAnyTime(job["releasedDate"].string)
        guard sc.recent(posted) else { return nil }
        return (job, posted, job["id"].string)
    }.sorted { a, b in
        let ad = a.posted ?? .distantPast, bd = b.posted ?? .distantPast
        if ad != bd { return ad > bd }
        return a.id < b.id
    }
    let out = Locked([Raw]())
    await parallel(sc.detailConcurrency, cands.count) { i in
        let candidate = cands[i]
        let j = candidate.job
        progress(j["name"].string)
        var desc = ""
        guard let d = try? await Net.cachedJSON(j["ref"].string) else { return }
        for (_, s) in d["jobAd"]["sections"].dict { desc += " " + stripHTML(s["text"].string) }
        guard !desc.trimmed.isEmpty else { return }
        let l = j["location"]
        var loc = l["fullLocation"].string
        if loc.isEmpty { loc = [l["city"].string, l["region"].string, l["country"].string.uppercased()].joined(separator: ", ") }
        var r = Raw(id: "sr:" + j["id"].string, title: j["name"].string)
        r.location = loc; r.remote = l["remote"].bool; r.desc = desc
        r.workplace = l["workplaceType"].string + " " + j["workplaceType"].string
        r.posted = candidate.posted
        let pu = d["postingUrl"].string
        r.url = pu.isEmpty ? "https://jobs.smartrecruiters.com/\(co)/\(j["id"].string)" : pu
        out.with { $0.append(r) }
    }
    return out.get
}
