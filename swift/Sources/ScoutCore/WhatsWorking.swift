import Foundation

// MARK: - What's working
//
// From your own applications: which kinds of jobs, places to apply, resume matches, effort levels and timing
// lead to interviews. Responses = interviews, offers and rejections; interviews = interviews and offers.

public struct WorkingGroup: Sendable, Identifiable {
    public var id: String { name }
    public let name: String
    public var applied = 0, responses = 0, interviews = 0
    public var interviewRate: Int { applied == 0 ? 0 : Int((Double(interviews) / Double(applied) * 100).rounded()) }
    public var responseRate: Int { applied == 0 ? 0 : Int((Double(responses) / Double(applied) * 100).rounded()) }
}

public struct WorkingSection: Sendable, Identifiable {
    public var id: String { title }
    public let title: String
    public let groups: [WorkingGroup]
    /// The group doing best (at least 3 applications and an interview), for a one-line takeaway.
    public var best: WorkingGroup? {
        groups.filter { $0.applied >= 3 && $0.interviews > 0 }.max { ($0.interviewRate, $0.applied) < ($1.interviewRate, $1.applied) }
    }
}

public struct WhatsWorking: Sendable {
    public var total = 0, responses = 0, interviews = 0, noResponse = 0
    public var sections: [WorkingSection] = []
    public var interviewRate: Int { total == 0 ? 0 : Int((Double(interviews) / Double(total) * 100).rounded()) }
    public var responseRate: Int { total == 0 ? 0 : Int((Double(responses) / Double(total) * 100).rounded()) }
    /// Enough applications for the numbers to mean something.
    public var enough: Bool { total >= 5 }
}

private func isInterview(_ t: Tracked) -> Bool { t.status == "Interview" || t.status == "Offer" }
private func isResponse(_ t: Tracked) -> Bool { isInterview(t) || t.status == "Rejected" }

public func whatsWorking(_ tracked: [Tracked], profile: ResumeProfile? = nil) -> WhatsWorking {
    var w = WhatsWorking()
    let list = tracked.filter { $0.status != "Withdrew" }
    w.total = list.count
    w.responses = list.filter(isResponse).count
    w.interviews = list.filter(isInterview).count
    w.noResponse = list.filter { $0.status == "No response" }.count
    func section(_ title: String, order: [String] = [], _ key: (Tracked) -> String?) -> WorkingSection {
        var g: [String: WorkingGroup] = [:]
        for t in list {
            guard let k = key(t), !k.isEmpty else { continue }
            var x = g[k] ?? WorkingGroup(name: k)
            x.applied += 1
            if isResponse(t) { x.responses += 1 }
            if isInterview(t) { x.interviews += 1 }
            g[k] = x
        }
        let groups = g.values.sorted { a, b in
            if !order.isEmpty { return (order.firstIndex(of: a.name) ?? 99) < (order.firstIndex(of: b.name) ?? 99) }
            return a.applied != b.applied ? a.applied > b.applied : a.name < b.name
        }
        return WorkingSection(title: title, groups: groups)
    }
    w.sections.append(section("Job type") { $0.job.category })
    w.sections.append(section("Where you applied", order: ["Company's own site", "Job board"]) { t in
        readers[t.job.source] != nil || (!t.job.followUrl.isEmpty && companyBoardLink(t.job.followUrl) != nil) ? "Company's own site" : "Job board"
    })
    if let p = profile {
        w.sections.append(section("Resume match", order: ["75% or more", "50–74%", "Under 50%"]) { t in
            let m = matchJob(t.job, p).percent
            return m >= 75 ? "75% or more" : m >= 50 ? "50–74%" : "Under 50%"
        })
    }
    w.sections.append(section("Effort", order: ["Quick apply", "Medium effort", "Draining"]) { t in
        t.job.applyMins > 0 || t.minutes != nil ? effortOf(t.job).label : nil
    })
    w.sections.append(section("How soon you applied", order: ["Within a day", "2–3 days", "4+ days"]) { t in
        guard let posted = t.job.posted ?? t.job.firstSeen else { return nil }
        let d = t.applied.timeIntervalSince(posted) / 86400
        return d < 1.5 ? "Within a day" : d < 4 ? "2–3 days" : "4+ days"
    })
    w.sections = w.sections.filter { $0.groups.count >= 2 }
    return w
}

/// Applications that have heard nothing for a month: still "Applied", not followed up recently, 30+ days old.
public func silentApplications(_ tracked: [Tracked], now: Date = Date()) -> [Tracked] {
    tracked.filter { $0.status == "Applied" && now.timeIntervalSince(max($0.applied, $0.updated)) >= 30 * 86400 }
}

// MARK: - Applying twice

func normTitle(_ s: String) -> String {
    s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty && $0 != "remote" && $0 != "wfh" }.joined(separator: " ")
}

/// Your most recent application at this job's company (any role), if any.
public func lastApplicationAt(company: String, in tracked: [Tracked], excluding id: String = "") -> Tracked? {
    let c = company.lowercased().trimmingCharacters(in: .whitespaces)
    guard !c.isEmpty else { return nil }
    return tracked.filter { $0.job.id != id && $0.job.company.lowercased().trimmingCharacters(in: .whitespaces) == c }.max { $0.applied < $1.applied }
}

/// An application in the last 30 days to the same job title at the same company (likely the same job, reposted).
public func sameJobApplied(_ j: Job, in tracked: [Tracked], now: Date = Date()) -> Tracked? {
    let t = normTitle(j.title), c = j.company.lowercased().trimmingCharacters(in: .whitespaces)
    return tracked.first { x in
        x.job.id != j.id && now.timeIntervalSince(x.applied) < 30 * 86400
            && x.job.company.lowercased().trimmingCharacters(in: .whitespaces) == c && normTitle(x.job.title) == t
    }
}
