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
    let d = String(desc.prefix(4000))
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
public let starsVersion = 2

/// 0–6 stars from five things that matter when picking where to apply:
/// Company (≤1.25), Pay (≤2), Degree (≤1), Real (≤1), Fit (≤0.75).
public func rate(_ j: inout Job, direct: Bool, weights w: Settings? = nil) {
    var why: [String] = []
    func add(_ pts: Double, _ max: Double, _ label: String) -> Double {
        why.append("\(label): \(fmtPts(pts)) of \(fmtPts(max))"); return pts
    }
    var total = 0.0
    var comp = 0.25
    if j.saved { comp = 1.25 } else if direct { comp = 1.0 } else if !j.followUrl.isEmpty { comp = 0.75 }
    total += add(comp, 1.25, "Company")

    let h = j.payHourly
    let pay: Double = h <= 0 ? 0 : h < 15 ? 0.25 : h < 17 ? 0.5 : h < 19 ? 0.75 : h < 22 ? 1.0 : h < 26 ? 1.25 : h < 32 ? 1.5 : h < 40 ? 1.75 : 2
    total += add(pay, 2, "Pay")

    let d = j.degree.lowercased()
    var deg = 0.5
    if d.contains("no degree") { deg = 1 } else if d.contains("required") && !d.contains("not") { deg = 0 }
    total += add(deg, 1, "Degree")

    var real = direct ? 1.0 : (!j.followUrl.isEmpty ? 0.75 : 0.25)
    real = max(0, real - 0.5 * Double(j.scamPts))
    total += add(real, 1, "Real")

    var fit = 0.0
    if j.note.isEmpty { fit += 0.25 }
    if let p = j.posted, Date().timeIntervalSince(p) < 48 * 3600 { fit += 0.25 }
    if j.scope == "US-wide" || j.scope == Home.name { fit += 0.25 }
    total += add(fit, 0.75, "Fit")

    if let w {
        // Your weights: each part counts more or less, then the total is scaled back to 6.
        let parts = [comp, pay, deg, real, fit], maxes = [1.25, 2, 1, 1, 0.75]
        let ws = [w.weightCompany, w.weightPay, w.weightDegree, w.weightReal, w.weightFit].map { max(0, $0) }
        let top = zip(maxes, ws).map(*).reduce(0, +)
        if top > 0 { total = zip(parts, ws).map(*).reduce(0, +) / top * 6 }
    }
    j.stars = min(6, (total * 2).rounded() / 2)
    j.starWhy = why
}

func fmtPts(_ p: Double) -> String {
    var s = String(format: "%.2f", p)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    return s
}
