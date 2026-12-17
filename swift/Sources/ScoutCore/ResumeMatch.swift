import Foundation

// MARK: - Resume match
//
// Reads a resume once (on your Mac) into a small profile: the job types you've done, the words in your past job titles,
// your skills, roughly how many years you've worked and your highest degree. Each job then gets a 0–100% match.

public struct ResumeProfile: Codable, Equatable, Sendable {
    /// Job types from your past titles, best fit first.
    public var categories: [String] = []
    /// Meaningful words from your past job titles ("billing", "claims", "support").
    public var titleWords: [String] = []
    public var skills: [String] = []
    /// Years from your earliest dated role to your latest (0 if no dates were found).
    public var years = 0
    /// "bachelor", "associate", "high school" or "".
    public var education = ""
    public init() {}
}

private let reYearRange = Rx(#"(?i)\b((?:19|20)\d{2})\s*(?:-|–|—|to)\s*(?:\w+\.?\s+)?((?:19|20)\d{2}|present|current|now|today)\b"#)
private let reBachelor = Rx(#"(?i)\b(bachelor'?s?|master'?s?|mba|ph\.?\s?d|doctorate|b\.\s?[as]\.|b\.?s\.? in|b\.?a\.? in|m\.?s\.? in)\b"#)
private let reAssociate = Rx(#"(?i)\bassociate'?s? (degree|of|in)\b|\ba\.?a\.?s\.? in\b"#)
private let reHS = Rx(#"(?i)\b(high school|ged|diploma)\b"#)
private let reSeniorTitle = Rx(#"(?i)\b(senior|sr\.?|lead|manager|supervisor|director|head of|principal)\b"#)
private let stopWords: Set<String> = ["and", "the", "for", "with", "remote", "work", "from", "home", "time", "full", "part", "level", "entry",
    "inc", "llc", "corp", "company", "team", "i", "ii", "iii", "of", "to", "in", "at", "a", "an", "us", "usa", "wfh", "temporary", "contract"]

private func words(_ s: String) -> [String] {
    s.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { $0.count >= 3 && !stopWords.contains($0) }
}

/// Builds a profile from a resume's text.
public func resumeProfile(_ text: String, now: Date = Date()) -> ResumeProfile {
    var p = ResumeProfile()
    p.skills = findSkills(text)
    // Job titles live on short lines ("Medical Billing Specialist | Acme Health | 2021 – Present").
    var counts: [String: Int] = [:], firstSeen: [String: Int] = [:]
    var tw: [String: Int] = [:]
    for raw in text.components(separatedBy: .newlines) {
        let line = raw.trimmingCharacters(in: .whitespaces)
        guard line.count >= 4, line.count <= 90 else { continue }
        let head = line.components(separatedBy: CharacterSet(charactersIn: "|•·,–—(")).first ?? line
        guard let c = categorize(head, includeSenior: true) else { continue }
        counts[c, default: 0] += 1
        if firstSeen[c] == nil { firstSeen[c] = firstSeen.count }
        for w in words(head) { tw[w, default: 0] += 1 }
    }
    // Most-held kind of work first; on a tie, the one higher on the resume (usually the most recent).
    p.categories = counts.sorted { $0.value != $1.value ? $0.value > $1.value : (firstSeen[$0.key] ?? 99) < (firstSeen[$1.key] ?? 99) }.map(\.key)
    p.titleWords = tw.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(30).map(\.key)
    // Years of work: earliest start to latest end across dated ranges.
    let thisYear = Calendar.current.component(.year, from: now)
    var lo = Int.max, hi = 0
    for g in reYearRange.allGroups(text) {
        guard let a = Int(g[1]) else { continue }
        let b = Int(g[2]) ?? thisYear
        guard a <= b, a >= 1960, b <= thisYear + 1 else { continue }
        lo = min(lo, a); hi = max(hi, b)
    }
    if hi > 0 && lo != Int.max { p.years = min(45, max(0, hi - lo)) }
    p.education = reBachelor.matches(text) ? "bachelor" : reAssociate.matches(text) ? "associate" : reHS.matches(text) ? "high school" : ""
    return p
}

/// A job's match with a resume, 0–100, and why.
public struct MatchResult: Sendable, Equatable {
    public var percent: Int
    public var good: [String]
    public var gaps: [String]
}

// Conservative occupational relationships: do not infer clinical credentials,
// engineering qualifications or other regulated expertise from adjacent work.
private let transferableRoleGroups: [Set<String>] = [
    [Cat.service, Cat.callCenter, Cat.chat, Cat.customerSuccess],
    [Cat.data, Cat.project],
    [Cat.health, Cat.insClaim],
    [Cat.accounting, Cat.finance],
    [Cat.it, Cat.tech, Cat.qualityTesting],
    [Cat.tech, Cat.dataAnalytics],
    [Cat.writing, Cat.technicalWriting],
    [Cat.marketing, Cat.ecommerce],
    [Cat.logistics, Cat.warehouse],
    [Cat.retail, Cat.hospitality, Cat.food]
]

// Directional: knowing a specific product is evidence of the broader skill,
// but a generic skill never establishes knowledge of a named product.
private let broadSkillEvidence: [String: Set<String>] = [
    "crm software": ["salesforce", "hubspot", "kustomer"],
    "ticketing systems": ["zendesk", "freshdesk", "servicenow", "gorgias", "intercom"],
    "ehr/emr": ["epic", "cerner", "athenahealth", "eclinicalworks"],
    "microsoft office": ["excel", "word", "outlook"],
    "call center": ["five9", "genesys", "avaya", "ringcentral", "inbound calls", "outbound calls"]
]
private func skillKey(_ skill: String) -> String {
    let key = skill.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    switch key {
    case "ms office", "microsoft 365", "office 365": return "microsoft office"
    case "microsoft excel", "ms excel": return "excel"
    case "microsoft word", "ms word": return "word"
    case "g suite": return "google workspace"
    case "crm": return "crm software"
    case "contact center", "contact centre", "call centre": return "call center"
    case "ehr", "emr": return "ehr/emr"
    default: return key
    }
}

private let experienceLabel = Rx(#"(?i)^\s*(\d{1,2})\s*\+?\s*(years?|yrs?|months?)\b"#)
private func statedExperienceMonths(_ job: Job) -> Int? {
    job.reqs.experience.compactMap { label -> Int? in
        guard let match = experienceLabel.groups(label), let n = Int(match[1]) else { return nil }
        return match[2].lowercased().hasPrefix("month") ? n : n * 12
    }.max()
}

/// How well a job fits a resume. Scores estimate textual fit, not eligibility or hiring probability.
public func matchJob(_ j: Job, _ p: ResumeProfile) -> MatchResult {
    var score = 0.0
    var good: [String] = [], gaps: [String] = []
    // Job type (40): the kind of work you've done.
    if let i = p.categories.firstIndex(of: j.category) {
        score += i == 0 ? 40 : i <= 2 ? 34 : 28
        good.append("You've worked in \(j.category.lowercased())")
    } else if let related = p.categories.first(where: { past in
        transferableRoleGroups.contains { $0.contains(past) && $0.contains(j.category) }
    }) {
        score += 26
        good.append("Transferable experience from " + related.lowercased())
    } else if p.categories.isEmpty {
        score += 22
        gaps.append("Past job types are not clear from your resume")
    } else {
        score += 10
        gaps.append("A different kind of work from your past jobs")
    }
    // Skills (30).
    if !j.skills.isEmpty {
        let mine = Set(p.skills.map(skillKey))
        var seen = Set<String>()
        let requested = j.skills.filter { seen.insert(skillKey($0)).inserted }
        var exact: [String] = [], related: [String] = [], missing: [String] = []
        for skill in requested {
            let key = skillKey(skill)
            if mine.contains(key) { exact.append(skill) }
            else if let evidence = broadSkillEvidence[key], !evidence.isDisjoint(with: mine) { related.append(skill) }
            else { missing.append(skill) }
        }
        score += 30 * (Double(exact.count) + Double(related.count) * 0.65) / Double(requested.count)
        if !exact.isEmpty { good.append("Resume mentions \(exact.count) of \(requested.count) listed skills") }
        if !related.isEmpty { good.append("Related tools or skills: " + related.prefix(3).joined(separator: ", ")) }
        if !missing.isEmpty { gaps.append("Not on your resume: " + missing.prefix(3).joined(separator: ", ")) }
    } else {
        score += 20
        gaps.append("No recognized skills listed; check the posting")
    }
    // Past titles (15): the same words as jobs you've held.
    let tw = Set(p.titleWords)
    let overlap = Set(words(j.title)).intersection(tw)
    score += 15 * min(1, Double(overlap.count) / 2)
    if !overlap.isEmpty { good.append("Like jobs you've had (\(overlap.sorted().prefix(3).joined(separator: ", ")))") }
    // Degree (10).
    if j.degree == "Degree required" {
        if p.education == "bachelor" { score += 10 } else { gaps.append("Asks for a degree your resume doesn't list") }
    } else {
        score += 10
        if j.degree == "No degree required" { good.append("No degree needed") }
    }
    // Experience (5) and a modest penalty for a stated experience gap.
    // Resume years are an approximate career span, not years in a specialty.
    if let months = statedExperienceMonths(j), months > 0 {
        if p.years == 0 {
            gaps.append("Posting lists experience; resume dates do not establish it")
        } else if p.years * 12 < months {
            score -= min(12, Double(months - p.years * 12) / 12 * 3)
            gaps.append("Posting lists more experience than your resume's estimated career span")
        } else {
            score += 5
            good.append("Estimated career span meets the listed duration; verify relevant experience")
        }
    } else if reSeniorTitle.matches(j.title) && !reNotSeniorTitle.matches(j.title) && p.years < 3 {
        gaps.append("A senior role: usually needs a few years of experience")
    } else {
        score += 5
    }
    return MatchResult(percent: max(0, min(100, Int(score.rounded()))), good: good, gaps: gaps)
}

private let reNotSeniorTitle = Rx(#"(?i)\b(account|case|care|claims|community|office|project|program|property) manager\b|\bteam lead\b"#)
