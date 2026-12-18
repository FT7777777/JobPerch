import Foundation

private let jobTypeRes: [(name: String, re: Rx)] = [
    ("Part-time", Rx(#"(?i)\bpart[- ]?time\b"#)),
    ("Seasonal", Rx(#"(?i)\bseasonal\b"#)),
    ("Temporary", Rx(#"(?i)\b(temporary|temp[- ]to[- ]hire|temp role|temp position)\b"#)),
    ("Contract", Rx(#"(?i)\b(contract(or)?|1099|freelance|independent contractor)\b"#)),
    ("Internship", Rx(#"(?i)\bintern(ship)?\b"#)),
    ("Full-time", Rx(#"(?i)\bfull[- ]?time\b"#)),
]
private let reTypeLine = Rx(#"(?i)(employment|job|position|worker) type\W{0,5}([a-z -]{3,30})"#)
private let reContractWork = Rx(#"(?i)contract(s|ual)? (management|review|negotiation|language|administration)"#)

/// Full-time, Part-time, Contract… from the title first, then the description.
public func jobTypeOf(_ title: String, _ desc: String) -> String {
    if let t = jobTypeRes.first(where: { $0.re.matches(title) }) { return t.name }
    let d = head(desc, 4000)
    if let g = reTypeLine.groups(d), let t = jobTypeRes.first(where: { $0.re.matches(g[2]) }) { return t.name }
    var best = "", at = d.endIndex
    for t in jobTypeRes {
        guard let r = t.re.firstRange(d), r.lowerBound < at else { continue }
        if t.name == "Contract" && reContractWork.matches(String(d[r.lowerBound...].prefix(40))) { continue }
        best = t.name; at = r.lowerBound
    }
    return best
}

/// Rough minutes an application takes on each hiring system.
public func applyMinutes(_ ats: String) -> Int {
    switch ats {
    case "Workday", "Oracle": return 25        // usually an account and retyping your work history
    case "iCIMS", "Phenom", "Radancy": return 20
    case "UKG", "Eightfold", "Jobvite": return 15
    case "SmartRecruiters", "Paylocity": return 10
    case "Greenhouse", "BambooHR", "Rippling", "Workable": return 8
    case "Lever", "Ashby", "Breezy", "Recruitee": return 6
    default: return 0
    }
}

/// The first sentence or two of a description.
public func summaryOf(_ snippet: String) -> String {
    var s = snippet.trimmed
    if s.hasSuffix(" …") { s = String(s.dropLast(2)) }
    if s.isEmpty { return "" }
    if s.count <= 180 { return s }
    let cut = String(s.prefix(180))
    if let r = cut.range(of: ". ", options: .backwards), cut.distance(from: cut.startIndex, to: r.lowerBound) > 40 {
        return String(cut[..<r.lowerBound]) + "."
    }
    if let r = cut.range(of: " ", options: .backwards), cut.distance(from: cut.startIndex, to: r.lowerBound) > 100 {
        return String(cut[..<r.lowerBound]) + "…"
    }
    return cut + "…"
}

// MARK: - Stars

/// Bump when the rating rules change so saved jobs are rated again.
public let starsVersion = 4

/// One part of a job's star rating, with what helped and what didn't.
public struct StarPart: Sendable, Equatable, Identifiable {
    public let name: String
    public let points: Double
    public let max: Double
    public let good: [String]
    public let bad: [String]
    public var id: String { name }
}

/// The five parts of a job's rating (6 points in all): Pay & benefits (2), Employer (1), Real job (1),
/// Requirements (1) and Fits your life (1). `direct` means the job came straight from the employer's hiring system.
public func starParts(_ j: Job, direct: Bool, tz: TimeZone = .current, now: Date = Date()) -> [StarPart] {
    var parts: [StarPart] = []
    let r = j.reqs

    // Pay & benefits. Not listing pay is common, so it counts as average rather than as nothing.
    do {
        var good: [String] = [], bad: [String] = []
        let h = j.payHourly
        var pts: Double
        if h <= 0 { pts = 0.5; bad.append("Pay not listed") }
        else {
            pts = h < 15 ? 0.25 : h < 18 ? 0.5 : h < 21 ? 0.75 : h < 25 ? 1.0 : 1.25
            if h < 15 { bad.append("Low pay (\(j.pay))") } else { good.append("Lists pay: \(j.pay)") }
        }
        if r.healthInsurance { pts += 0.5; good.append("Health insurance") }
        let other = r.benefits.filter { $0 != "Health insurance" }
        if !other.isEmpty { pts += 0.25; good.append(other.prefix(3).joined(separator: ", ")) }
        if r.benefits.isEmpty { bad.append("No benefits mentioned") }
        parts.append(StarPart(name: "Pay & benefits", points: min(pts, 2), max: 2, good: good, bad: bad))
    }

    // Employer: how close the listing is to the company itself.
    do {
        if j.saved { parts.append(StarPart(name: "Employer", points: 1, max: 1, good: ["One of your companies"], bad: [])) }
        else if direct { parts.append(StarPart(name: "Employer", points: 0.75, max: 1, good: ["From the employer's own hiring site"], bad: [])) }
        else if !j.followUrl.isEmpty { parts.append(StarPart(name: "Employer", points: 0.5, max: 1, good: ["Traced to the employer's own site"], bad: [])) }
        else { parts.append(StarPart(name: "Employer", points: 0.25, max: 1, good: [], bad: ["Only on a job board"])) }
    }

    // Real job: no scam or ghost-job signs.
    do {
        var pts = 1.0, good: [String] = [], bad: [String] = []
        if j.scamPts > 0 { pts -= 0.5 * Double(j.scamPts); bad.append("\(j.scamPts) scam warning sign\(j.scamPts == 1 ? "" : "s")") }
        if r.other.contains(where: { $0.hasPrefix("Talent pool") }) { pts -= 0.5; bad.append("Talent pool: maybe no opening right now") }
        else if daysListed(j, now: now) >= 45 { pts -= 0.5; bad.append("Listed for \(daysListed(j, now: now)) days") }
        if !direct && j.followUrl.isEmpty { pts -= 0.25; bad.append("Couldn't confirm it on the employer's site") }
        if bad.isEmpty { good.append("No scam or stale-listing signals detected") }
        parts.append(StarPart(name: "Listing signals", points: max(0, pts), max: 1, good: good, bad: bad))
    }

    // Requirements you can likely meet.
    do {
        var pts = 0.0, good: [String] = [], bad: [String] = []
        let d = j.degree.lowercased()
        if d.contains("no degree") { pts += 0.5; good.append("No degree needed") }
        else if d.contains("required") && !d.contains("not") { bad.append("Degree required") }
        else { pts += 0.25 }
        let months = statedExperienceMonths(j)
        if let months, months >= 36 {
            let duration = months % 12 == 0 ? "\(months / 12)+ years" : "\(months)+ months"
            bad.append("Needs \(duration) of experience")
        } else {
            pts += 0.25
            if months == 0 { good.append("No experience needed") }
            else if let months, months <= 12 { good.append("Experience minimum of a year or less") }
        }
        if r.windowsOnly { bad.append("Needs a Windows PC") } else { pts += 0.25 }
        parts.append(StarPart(name: "Requirements", points: pts, max: 1, good: good, bad: bad))
    }

    // Fits your life: open to you, hours in your day, a real employee job, nothing flagged.
    do {
        var pts = 0.0, good: [String] = [], bad: [String] = []
        if j.scope == "US-wide" || j.scope == Home.name || j.scope.contains("(incl.") { pts += 0.25; good.append("Open to your state") }
        else { bad.append("Only open in some states") }
        let y = yourHours(r.schedule, in: tz, on: now)
        if r.nights { bad.append("Night shifts") }
        else if let y, y.early || y.late { bad.append("Hours: \(y.text)") }
        else { pts += 0.25; if y != nil || !r.schedule.isEmpty { good.append("Daytime hours") } }
        if r.contractor || ["Contract", "Temporary", "Seasonal"].contains(j.jobType) { bad.append(r.contractor ? "Independent contractor (1099)" : j.jobType) }
        else { pts += 0.25 }
        if j.note.isEmpty { pts += 0.25 } else { bad.append(j.note) }
        parts.append(StarPart(name: "Fits your life", points: pts, max: 1, good: good, bad: bad))
    }
    return parts
}

/// 0–6 stars, in half stars, from `starParts`. Your weights in Settings make each part count more or less.
public func rate(_ j: inout Job, direct: Bool, weights w: Settings? = nil, tz: TimeZone = .current, now: Date = Date()) {
    let parts = starParts(j, direct: direct, tz: tz, now: now)
    var total = parts.reduce(0) { $0 + $1.points }
    if let w {
        // Same order as the parts: Pay & benefits, Employer, Real job, Requirements, Fits your life.
        let ws = [w.weightPay, w.weightCompany, w.weightReal, w.weightDegree, w.weightFit].map { max(0, $0) }
        let top = zip(parts.map(\.max), ws).map(*).reduce(0, +)
        if top > 0 { total = zip(parts.map(\.points), ws).map(*).reduce(0, +) / top * 6 }
    }
    j.stars = min(6, (total * 2).rounded() / 2)
    j.starWhy = parts.map { p in
        "\(p.name): \(fmtPts(p.points)) of \(fmtPts(p.max))" + (p.good + p.bad).map { " · " + $0 }.joined()
    }
}

func fmtPts(_ p: Double) -> String {
    var s = String(format: "%.2f", p)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    return s
}

// MARK: - Competition estimate

/// An estimate of how many people are likely applying. Hiring systems don't share applicant counts,
/// so this is built only from what's known about the posting, and is always shown as an estimate.
public struct Competition: Sendable {
    public let level: String      // "Low", "Medium", "High"
    public let score: Int
    public let why: [String]
}

public func competition(_ j: Job, now: Date = Date()) -> Competition {
    var score = 0
    var why: [String] = []
    if let seen = j.posted ?? j.firstSeen {
        let days = now.timeIntervalSince(seen) / 86400
        switch days {
        case ..<0: score += 1; why.append("Future posting date. Verify availability.")
        case ..<1: why.append("Posted in the last day, so apply early")
        case ..<4: score += 1; why.append("Posted a few days ago")
        case ..<8: score += 2; why.append("Posted about a week ago, so more people have seen it")
        default: score += 3; why.append("Posted over a week ago, so many people have seen it")
        }
    }
    if j.scope == "US-wide" { score += 2; why.append("Open to the whole US") }
    else if !j.scope.isEmpty { why.append("Only some states can apply, so there are fewer applicants") }
    if j.degree == "Degree required" { score -= 1; why.append("Needs a degree, which narrows the field") }
    else { score += 1; why.append("No degree needed, so more people qualify") }
    let popular: Set<String> = [Cat.callCenter, Cat.service, Cat.chat, Cat.data]
    if popular.contains(j.category) {
        score += 1; why.append("A very popular kind of remote job")
        if j.payHourly >= 22 { score += 1; why.append("Pays above average for this kind of job") }
    } else if j.payHourly >= 40 {
        score += 1; why.append("High pay attracts many applicants")
    }
    if readers[j.source] == nil && !j.source.isEmpty { score += 1; why.append("Listed on public job boards") }
    if j.applyMins >= 25 { score -= 1; why.append("A long application keeps some people away") }
    let level = score <= 1 ? "Low" : score <= 4 ? "Medium" : "High"
    return Competition(level: level, score: score, why: why)
}
