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
    /// Normalized terms grouped by role. Older profiles retain the pooled fallback.
    public var roleTitleTerms: [[String]]?
    public var skills: [String] = []
    /// Years from your earliest dated role to your latest (0 if no dates were found).
    public var years = 0
    /// Approximate years associated with dated titles in each occupation.
    /// Nil for older profiles or resumes without confidently linked dates.
    public var datedRoleYears: [String: Int]?
    /// Highest education level mentioned: doctorate, master, bachelor, associate, high school, or unknown.
    public var education = ""
    public init() {}
}

private let reYearRange = Rx(#"(?i)\b((?:19|20)\d{2})\s*(?:-|–|—|to)\s*(?:\w+\.?\s+)?((?:19|20)\d{2}|present|current|now|today)\b"#)
private let reBachelor = Rx(#"(?i)\b(bachelor'?s?|master'?s?|mba|ph\.?\s?d|doctorate|b\.\s?[as]\.|b\.?s\.? in|b\.?a\.? in|m\.?s\.? in)\b"#)
private let reMaster = Rx(#"(?i)\b(master'?s?|mba|master of (?:science|arts|business administration)|m\.?s\.? in|m\.?a\.? in)\b"#)
private let reDoctorate = Rx(#"(?i)\b(doctorate|doctoral degree|ph\.?\s?d\.?)\b"#)
private let reAssociate = Rx(#"(?i)\bassociate'?s? (degree|of|in)\b|\ba\.?a\.?s\.? in\b"#)
private let reHS = Rx(#"(?i)\b(high school|ged|diploma)\b"#)
private let reSeniorTitle = Rx(#"(?i)\b(senior|sr\.?|lead|manager|supervisor|director|head of|principal)\b"#)
private let stopWords: Set<String> = ["and", "the", "for", "with", "remote", "work", "from", "home", "time", "full", "part", "level", "entry",
    "inc", "llc", "corp", "company", "team", "i", "ii", "iii", "of", "to", "in", "at", "a", "an", "us", "usa", "wfh", "temporary", "contract"]

private func words(_ s: String) -> [String] {
    s.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { $0.count >= 3 && !stopWords.contains($0) }
}

// Generic rank and role words alone do not establish occupational similarity.
private let genericTitleWords: Set<String> = ["specialist", "representative", "associate", "assistant", "agent", "coordinator", "manager", "senior", "junior", "lead", "advisor", "analyst", "officer", "professional", "technician", "administrator"]
private let nonWorkHeadings: Set<String> = ["education", "skills", "technical skills", "core skills", "key skills", "certifications", "licenses", "certifications and licenses", "awards", "interests", "references", "professional summary", "summary", "objective"]
private let workHeadings: Set<String> = ["experience", "work experience", "professional experience", "employment", "employment history", "work history", "career history", "relevant experience", "professional history"]
private let dutyLead = Rx(#"(?i)^\s*(?:[-•●▪*]|(?:responsible for|managed|assisted|handled|processed|provided|supported|performed|maintained|developed|coordinated|trained|answered|resolved|prepared|reviewed|created|delivered|worked|led|operated)\b)"#)

private func occupationalTitleWords(_ title: String) -> Set<String> {
    Set(words(title).map(titleKey)).subtracting(genericTitleWords)
}

private func titleKey(_ word: String) -> String {
    switch word.lowercased() {
    case "centre": return "center"
    case "claims": return "claim"
    case "payments": return "payment"
    case "collections": return "collection"
    case "accounts": return "account"
    case "services": return "service"
    default: return word.lowercased()
    }
}

private func educationLevel(_ text: String) -> String {
    if reDoctorate.matches(text) { return "doctorate" }
    if reMaster.matches(text) { return "master" }
    if reBachelor.matches(text) { return "bachelor" }
    if reAssociate.matches(text) { return "associate" }
    return reHS.matches(text) ? "high school" : ""
}
// Prefer an explicitly required level over an unrelated preferred degree.
private let degreeClauseBreak = Rx(#"(?i)[,;\n]|\.(?:\s+|$)|\b(?:but|however)\b"#)
private let degreeRequired = Rx(#"(?i)\b(?:required|mandatory|must have|minimum|at least)\b"#)
private let degreeOptional = Rx(#"(?i)\b(?:preferred|optional|not required|a plus|nice to have|desirable)\b"#)
private func requiredEducationRank(_ job: Job) -> Int {
    var required = 0, fallback = 0
    for text in job.asks + [job.snippet] where !text.isEmpty {
        for clause in degreeClauseBreak.split(reDegreeWaived.replace(text, with: " ")) {
            let level = educationRank(educationLevel(clause))
            guard level >= 2, !degreeOptional.matches(clause) else { continue }
            if degreeRequired.matches(clause) { required = max(required, level) }
            else { fallback = max(fallback, level) }
        }
    }
    return required > 0 ? required : fallback > 0 ? fallback : 3
}

private func educationRank(_ level: String) -> Int {
    switch level.lowercased() {
    case "doctorate": return 5
    case "master": return 4
    case "bachelor": return 3
    case "associate": return 2
    case "high school": return 1
    default: return 0
    }
}

private struct RoleYearRange {
    let start: Int
    let end: Int
}

private func resumeYearRanges(_ text: String, thisYear: Int) -> [RoleYearRange] {
    reYearRange.allGroups(text).compactMap { g in
        guard let start = Int(g[1]) else { return nil }
        let end = Int(g[2]) ?? thisYear
        guard start <= end, start >= 1960, end <= thisYear else { return nil }
        return RoleYearRange(start: start, end: end)
    }
}

/// Merge overlapping or adjacent year intervals, rather than counting
/// concurrent jobs as independent years of experience.
private func combinedRoleYears(_ ranges: [RoleYearRange]) -> Int {
    let sorted = ranges.sorted { $0.start < $1.start }
    guard let first = sorted.first else { return 0 }
    var start = first.start, end = first.end, total = 0
    for range in sorted.dropFirst() {
        if range.start <= end { end = max(end, range.end) }
        else { total += end - start; start = range.start; end = range.end }
    }
    return min(45, total + end - start)
}

/// Builds a profile from a resume's text.
public func resumeProfile(_ text: String, now: Date = Date()) -> ResumeProfile {
    var p = ResumeProfile()
    p.skills = findSkills(ApplicantEvidence.resumeSkillText(text))
    // Job titles live on short lines ("Medical Billing Specialist | Acme Health | 2021 – Present").
    var counts: [String: Int] = [:], firstSeen: [String: Int] = [:]
    var tw: [String: Int] = [:]
    var roleTitles: [[String]] = []
    var outsideWorkSection = false
    let thisYear = Calendar.current.component(.year, from: now)
    var roleRanges: [String: [RoleYearRange]] = [:]
    var workRanges: [RoleYearRange] = []
    var pendingCategory: String?
    for raw in text.components(separatedBy: .newlines) {
        let line = raw.trimmingCharacters(in: .whitespaces)
        let heading = line.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ": "))
        if workHeadings.contains(heading) { outsideWorkSection = false; pendingCategory = nil; continue }
        if nonWorkHeadings.contains(heading) { outsideWorkSection = true; pendingCategory = nil; continue }
        guard !outsideWorkSection, line.count >= 4, line.count <= 90,
              !dutyLead.matches(line), !ApplicantEvidence.startsWithUnsupportedSkillClaim(line)
        else { pendingCategory = nil; continue }
        let ranges = resumeYearRanges(line, thisYear: thisYear)
        workRanges.append(contentsOf: ranges)
        let head = line.components(separatedBy: CharacterSet(charactersIn: "|•·,–—(")).first ?? line
        guard let c = categorize(head, includeSenior: true) else {
            // Only associate a date-only line immediately after a recognized title.
            if let pending = pendingCategory, !ranges.isEmpty,
               let found = reYearRange.firstRange(line),
               line[..<found.lowerBound].split(separator: " ").count <= 1,
               line[found.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                roleRanges[pending, default: []].append(contentsOf: ranges)
            }
            pendingCategory = nil
            continue
        }
        if !ranges.isEmpty { roleRanges[c, default: []].append(contentsOf: ranges) }
        pendingCategory = ranges.isEmpty ? c : nil
        counts[c, default: 0] += 1
        if firstSeen[c] == nil { firstSeen[c] = firstSeen.count }
        for w in words(head) { tw[w, default: 0] += 1 }
        let terms = occupationalTitleWords(head).sorted()
        if !terms.isEmpty && !roleTitles.contains(terms) { roleTitles.append(terms) }
    }
    if !roleTitles.isEmpty { p.roleTitleTerms = roleTitles }
    // Most-held kind of work first; on a tie, the one higher on the resume (usually the most recent).
    p.categories = counts.sorted { $0.value != $1.value ? $0.value > $1.value : (firstSeen[$0.key] ?? 99) < (firstSeen[$1.key] ?? 99) }.map(\.key)
    p.titleWords = tw.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(30).map(\.key)
    // Career span is still a broad estimate; exclude recognized non-work
    // sections, and store separately the duration tied to actual job titles.
    if let lo = workRanges.map(\.start).min(), let hi = workRanges.map(\.end).max() {
        p.years = min(45, max(0, hi - lo))
    }
    let dated = roleRanges.mapValues(combinedRoleYears).filter { $0.value > 0 }
    if !dated.isEmpty { p.datedRoleYears = dated }
    p.education = educationLevel(text)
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
    "customer service": ["chat & email support", "call center", "inbound calls"],
    "crm software": ["salesforce", "hubspot", "kustomer"],
    "ticketing systems": ["zendesk", "freshdesk", "servicenow", "gorgias", "intercom"],
    "ehr/emr": ["epic", "cerner", "athenahealth", "eclinicalworks"],
    "microsoft office": ["excel", "word", "outlook", "powerpoint"],
    "google workspace": ["google sheets", "google docs", "google slides"],
    "call center": ["five9", "genesys", "avaya", "ringcentral", "inbound calls", "outbound calls"]
]
private func skillKey(_ skill: String) -> String {
    let key = skill.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    switch key {
    case "ms office", "microsoft 365", "office 365": return "microsoft office"
    case "microsoft excel", "ms excel": return "excel"
    case "microsoft word", "ms word": return "word"
    case "microsoft powerpoint", "ms powerpoint": return "powerpoint"
    case "g suite": return "google workspace"
    case "customer care", "customer support", "client support", "client service", "client services", "member service", "member services": return "customer service"
    case "call-center", "contact-center", "call-centre", "contact-centre": return "call center"
    case "crm": return "crm software"
    case "contact center", "contact centre", "call centre": return "call center"
    case "ehr", "emr": return "ehr/emr"
    default: return key
    }
}

// Only elevate a skill when a saved requirement line explicitly marks it
// as required. Ambiguous alternatives and mixed required/preferred language
// keep normal weight; we cannot establish which individual skill is mandatory.
private let requiredSkillMarker = Rx(#"(?i)\b(required|mandatory|must(?: have| possess| know)?|essential|minimum qualification[s]?)\b"#)
private let preferredSkillMarker = Rx(#"(?i)\b(preferred|desirable|nice to have|a plus|bonus|advantageous|optional|not required)\b"#)
private let notRequiredMarker = Rx(#"(?i)\bnot required\b"#)
private let alternativeSkillMarker = Rx(#"(?i)\b(or|either|equivalent|similar|such as|e\.g\.)\b"#)

func qualificationSkillWeights(_ job: Job) -> [String: Double] {
    var weights: [String: Double] = [:]
    for line in job.asks {
        let required = requiredSkillMarker.matches(line)
        let preferred = preferredSkillMarker.matches(line)
        guard required || preferred, !alternativeSkillMarker.matches(line) else { continue }
        // "Not required" is not a mandatory marker.
        if required && preferred && !notRequiredMarker.matches(line) { continue }
        let weight = preferred ? 0.5 : 2.0
        for skill in findSkills(line) {
            let key = skillKey(skill)
            if let previous = weights[key] {
                // Conflicting mentions: keep the stronger stated requirement.
                weights[key] = max(previous, weight)
            } else {
                weights[key] = weight
            }
        }
    }
    return weights
}

// Only collapse standalone two-skill choices. Mixed clauses, overlapping pairs
// and separate requirements for either tool retain individual scoring.
private let skillChoice = Rx(#"(?i)^\s*(?:[-•]\s*)?(?:(must have|required:|preferred:)\s+)?(?:experience (?:with|in) )?(?:either )?(.+?)\s+or\s+(.+?)(?:\s+(?:is )?(required|preferred|mandatory))?[.]?\s*$"#)

private func skillChoices(_ job: Job, weights: [String: Double]) -> [(String, String, Double)] {
    guard job.skills.count > 1 else { return [] }
    let candidates = job.asks.filter { $0.lowercased().contains(" or ") }
    guard !candidates.isEmpty else { return [] }
    var labels: [String: String] = [:]
    for label in job.skills where !label.trimmed.isEmpty { labels[skillKey(label)] = label.trimmed }
    var pairs: [(String, String, Double)] = []
    var uses: [String: Int] = [:]
    for line in candidates {
        guard let g = skillChoice.groups(line),
              let a = labels[skillKey(g[2])], let b = labels[skillKey(g[3])], a != b,
              weights[skillKey(a)] == nil, weights[skillKey(b)] == nil else { continue }
        let preferred = preferredSkillMarker.matches(line), required = requiredSkillMarker.matches(line)
        guard !preferred || !required else { continue }
        pairs.append((a, b, required ? 2 : preferred ? 0.5 : 1))
        uses[a, default: 0] += 1
        uses[b, default: 0] += 1
    }
    return pairs.filter { uses[$0.0] == 1 && uses[$0.1] == 1 }
}

private let experienceLabel = Rx(#"(?i)^\s*(\d{1,2})\s*\+?\s*(years?|yrs?|months?)\b"#)
func statedExperienceMonths(_ job: Job) -> Int? {
    job.reqs.experience.compactMap { label -> Int? in
        if label == "No experience needed" { return 0 }
        guard let match = experienceLabel.groups(label), let n = Int(match[1]) else { return nil }
        return match[2].lowercased().hasPrefix("month") ? n : n * 12
    }.max()
}

/// How well a job fits a resume. Scores estimate textual fit, not eligibility or hiring probability.
public func matchJob(_ j: Job, _ p: ResumeProfile) -> MatchResult {
    ResumeMatcher(p).match(j)
}

/// Normalize the same profile just once for an entire result list.
public struct ResumeMatcher: Sendable {
    private let profile: ResumeProfile
    private let skills: Set<String>
    private let titles: [Set<String>]

    public init(_ profile: ResumeProfile) {
        self.profile = profile
        skills = Set(profile.skills.map(skillKey).filter { !$0.isEmpty })
        let groups = profile.roleTitleTerms ?? [profile.titleWords]
        titles = groups.map { Set($0.map(titleKey)).subtracting(genericTitleWords) }
    }

    public func match(_ job: Job) -> MatchResult {
        scoreJob(job, profile, mine: skills, pastTerms: titles)
    }
}

private func scoreJob(_ j: Job, _ p: ResumeProfile, mine: Set<String>, pastTerms: [Set<String>]) -> MatchResult {
    var score = 0.0
    var good: [String] = [], gaps: [String] = []
    var requiredSkillMissing = false, requiredSkillRelatedOnly = false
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
        let weights = qualificationSkillWeights(j)
        var seen = Set<String>()
        var exact: [String] = [], related: [String] = [], missing: [String] = [], requiredMissing: [String] = []
        var totalWeight = 0.0, matchedWeight = 0.0
        var individualCount = 0
        for (a, b, weight) in skillChoices(j, weights: weights) {
            let keys = [skillKey(a), skillKey(b)]
            seen.formUnion(keys)
            totalWeight += weight
            let choice = "\(a) or \(b)"
            if let index = keys.firstIndex(where: { mine.contains($0) }) {
                matchedWeight += weight
                good.append("Matches \(choice) through \(index == 0 ? a : b)")
            } else if keys.contains(where: { broadSkillEvidence[$0]?.isDisjoint(with: mine) == false }) {
                matchedWeight += weight * 0.65
                related.append(choice)
                if weight >= 2 {
                    requiredSkillRelatedOnly = true
                    gaps.append("Related experience only. Verify the required skill choice: " + choice)
                }
            } else if weight == 2 {
                requiredMissing.append(choice)
            } else {
                missing.append(choice)
            }
        }
        for skill in j.skills {
            let key = skillKey(skill)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            individualCount += 1
            let weight = weights[key] ?? 1
            totalWeight += weight
            if mine.contains(key) {
                exact.append(skill)
                matchedWeight += weight
            } else if let evidence = broadSkillEvidence[key], !evidence.isDisjoint(with: mine) {
                related.append(skill)
                if weight >= 2 {
                    requiredSkillRelatedOnly = true
                    gaps.append("Related experience only. Verify the required skill: " + skill)
                }
                matchedWeight += weight * 0.65
            } else if weight >= 2 {
                requiredMissing.append(skill)
            } else {
                missing.append(skill)
            }
        }
        score += totalWeight > 0 ? 30 * matchedWeight / totalWeight : 20
        if !exact.isEmpty { good.append("Resume mentions \(exact.count) of \(individualCount) individually listed skills") }
        if !related.isEmpty { good.append("Related tools or skills: " + related.prefix(3).joined(separator: ", ")) }
        if !requiredMissing.isEmpty {
            requiredSkillMissing = true
            gaps.append("Stated required skills not found on resume: " + requiredMissing.prefix(3).joined(separator: ", "))
        }
        if !missing.isEmpty { gaps.append("Not on your resume: " + missing.prefix(3).joined(separator: ", ")) }
        if seen.isEmpty { gaps.append("No recognized skills listed; check the posting") }
    } else {
        score += 20
        gaps.append("No recognized skills listed; check the posting")
    }
    // Past titles (15): the same words as jobs you've held.
    let titleTerms = occupationalTitleWords(j.title)
    // A single past role must support the overlap. Prefer the first on ties.
    var overlap = Set<String>()
    for role in pastTerms where role.count > overlap.count {
        if overlap.count == titleTerms.count { break }
        let shared = titleTerms.intersection(role)
        if shared.count > overlap.count { overlap = shared }
    }
    if !titleTerms.isEmpty {
        // One generic shared word must not give full credit for a long title.
        score += 15 * Double(overlap.count) / Double(max(2, titleTerms.count))
    }
    if !overlap.isEmpty { good.append("Relevant past title words (\(overlap.sorted().prefix(3).joined(separator: ", ")))") }
    // Degree (10). Keep the bachelor's default for unspecified degrees.
    if j.degree == "Degree required" {
        let needed = requiredEducationRank(j)
        if educationRank(p.education) >= needed {
            score += 10
            good.append("Resume lists the degree level indicated; verify the field of study")
        } else {
            gaps.append("Asks for a degree level your resume doesn't establish")
        }
    } else if j.degree == "No degree required" {
        score += 10
        good.append("No degree needed")
    } else if j.degree == "Degree preferred / or experience" {
        score += educationRank(p.education) >= 2 ? 10 : 8
        gaps.append("Check preferred education or equivalent experience")
    } else {
        score += 8
        gaps.append("Degree requirements not established")
    }
    // Experience (5) and a modest penalty for a stated experience gap.
    // Resume years are an approximate career span, not years in a specialty.
    if let preference = j.reqs.experience.first(where: { $0.hasPrefix("Preferred: ") }) {
        let label = String(preference.dropFirst("Preferred: ".count))
        if let captures = experienceLabel.groups(label), let count = Int(captures[1]),
           let years = p.datedRoleYears?[j.category],
           years * 12 >= count * (captures[2].lowercased().hasPrefix("month") ? 1 : 12) {
            good.append("Dated roles cover the preferred duration. Verify the specific experience.")
        } else { gaps.append(preference + " (optional)") }
    }
    if let months = statedExperienceMonths(j), months > 0 {
        if p.years == 0 {
            gaps.append("Posting lists experience; resume dates do not establish it")
        } else if p.years * 12 < months {
            score -= min(12, Double(months - p.years * 12) / 12 * 3)
            gaps.append("Posting lists more experience than your resume's estimated career span")
        } else if let years = p.datedRoleYears?[j.category] {
            if years * 12 >= months {
                score += 5
                good.append("Dated roles in this occupation cover the listed duration; verify specific experience")
            } else {
                // Missing dates are not proof of a shortfall. Reduce the bonus,
                // but do not assume the candidate has no other relevant work.
                score += 2
                gaps.append("Dated roles in this occupation show less than the listed duration; verify other relevant experience")
            }
        } else if p.datedRoleYears != nil {
            score += 2
            gaps.append("Career span covers the duration, but dated experience in this occupation is not established")
        } else {
            score += 5
            good.append("Estimated career span meets the listed duration; verify relevant experience")
        }
    } else if reSeniorTitle.matches(j.title) && !reNotSeniorTitle.matches(j.title) && p.years < 3 {
        gaps.append("A senior role: usually needs a few years of experience")
    } else {
        score += 5
    }
    let fit = ApplicantEvidence.limitFit(score, missingRequired: requiredSkillMissing, relatedOnly: requiredSkillRelatedOnly)
    return MatchResult(percent: max(0, Int(fit.rounded())), good: good, gaps: gaps)
}

private let reNotSeniorTitle = Rx(#"(?i)\b(account|case|care|claims|community|office|project|program|property) manager\b|\bteam lead\b"#)
