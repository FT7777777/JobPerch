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
    p.titleWords = tw.sorted { $0.value > $1.value }.prefix(30).map(\.key)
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

/// How well a job fits a resume. Job type counts most, then skills, past titles, degree and seniority.
public func matchJob(_ j: Job, _ p: ResumeProfile) -> MatchResult {
    var score = 0.0
    var good: [String] = [], gaps: [String] = []
    // Job type (40): the kind of work you've done.
    if let i = p.categories.firstIndex(of: j.category) {
        score += i == 0 ? 40 : i <= 2 ? 34 : 28
        good.append("You've worked in \(j.category.lowercased())")
    } else if p.categories.isEmpty {
        score += 22
    } else {
        score += 10
        gaps.append("A different kind of work from your past jobs")
    }
    // Skills (30).
    if !j.skills.isEmpty {
        let mine = Set(p.skills)
        let have = j.skills.filter { mine.contains($0) }
        score += 30 * Double(have.count) / Double(j.skills.count)
        if !have.isEmpty { good.append("You have \(have.count) of the \(j.skills.count) skills it asks for") }
        let missing = j.skills.filter { !mine.contains($0) }
        if !missing.isEmpty { gaps.append("Not on your resume: " + missing.prefix(3).joined(separator: ", ")) }
    } else {
        score += 20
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
    // Seniority (5).
    if reSeniorTitle.matches(j.title) && !reNotSeniorTitle.matches(j.title) && p.years < 3 {
        gaps.append("A senior role: usually needs a few years of experience")
    } else {
        score += 5
    }
    return MatchResult(percent: max(0, min(100, Int(score.rounded()))), good: good, gaps: gaps)
}

private let reNotSeniorTitle = Rx(#"(?i)\b(account|case|care|claims|community|office|project|program|property) manager\b|\bteam lead\b"#)
