import Foundation

// MARK: - Requirements, schedule, setup and benefits
//
// Read from the full job posting during the search (postings are long and the app only keeps a short excerpt),
// and boiled down to short labels: "1+ year of experience", "Night shift", "Your own computer", "401(k)".

public struct JobReqs: Codable, Hashable, Sendable {
    public var experience: [String] = []
    public var schedule: [String] = []
    public var setup: [String] = []
    public var other: [String] = []
    public var benefits: [String] = []
    public init() {}

    /// Needs Windows: says it won't work on a Mac, or asks for a Windows PC.
    public var windowsOnly: Bool { setup.contains { $0.contains("Mac") || $0.contains("Windows") } }
    public var nights: Bool { schedule.contains("Night shift") || schedule.contains("Overnight shift") }
    public var weekends: Bool { schedule.contains("Weekends") }
    public var contractor: Bool { other.contains { $0.contains("1099") } }
    public var healthInsurance: Bool { benefits.contains("Health insurance") }

    public var isEmpty: Bool { experience.isEmpty && schedule.isEmpty && setup.isEmpty && other.isEmpty && benefits.isEmpty }

    /// Up to three things worth knowing at a glance in the job list, most important first.
    public var highlights: [String] {
        var h: [String] = []
        if let m = setup.first(where: { $0.contains("Mac") || $0.contains("Windows") }) { h.append(m) }
        if setup.contains("Your own computer") { h.append("Your own computer") } else if setup.contains("Equipment provided") { h.append("Equipment provided") }
        if let s = schedule.first(where: { $0.contains("shift") || $0 == "Weekends" || $0 == "Flexible schedule" }) { h.append(s) }
        if let e = experience.first { h.append(e) }
        if let b = benefits.first(where: { $0 == "Health insurance" || $0 == "No benefits" }) { h.append(b) }
        return Array(h.prefix(3))
    }
}

private struct ReqRule { let re: Rx; let label: String }
/// Each rule lists the words a match needs one of, so the pattern is only run on postings that contain one.
private func rules(_ list: [(String, String, [String])]) -> [ReqRule] {
    list.map { ReqRule(re: Rx("(?i)" + $0.0, anyOf: $0.2), label: $0.1) }
}

private let reYearsExp = Rx(#"(?i)\b(?:(preferred|optional)\s*:\s*)?(\d{1,2})\s*\+?\s*(?:(?:-|–|to)\s*\d{1,2}\s*\+?\s*)?(years?|yrs?|months?)\s+(?:of\s+)?((?:[a-z/&-]+\s+){0,3}?)(?:related\s+|relevant\s+|professional\s+|previous\s+|prior\s+)?(?:work\s+)?experience\b(?:\s+(?:in|with)\s+((?:(?!(?:is|required|preferred|optional|not|mandatory)\b)[a-z/&-]+\b\s*){1,3}))?\s*(?:is\s+)?(?:(?:strongly|highly)\s+)?(preferred|optional|not required|a plus|required|mandatory)?\b"#)
private let expFiller: Set<String> = ["of", "the", "a", "an", "in", "with", "and", "or", "minimum", "at", "least", "work", "related", "relevant", "professional", "previous", "prior", "proven", "demonstrated", "recent", "including", "is", "are", "required", "preferred", "years", "year"]
private let expRules = rules([
    (#"\bno (prior |previous )?experience (is )?(needed|required|necessary)\b|\bno experience\b"#, "No experience needed", ["experience"]),
    (#"\bentry[- ]level\b"#, "Entry level", ["entry"]),
])

private let reHours = Rx(#"(?i)\b(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)\s*(?:-|–|—|to|until)\s*(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)\s*(eastern|central|mountain|pacific|e[sd]?t|c[sd]?t|m[sd]?t|p[sd]?t)?\b"#)
private let reWeekHours = Rx(#"(?i)\b(\d{2})\s*(?:(?:-|–|to)\s*(\d{2})\s*)?\+?\s*hours?\s*(?:per|a|/|each)\s*week\b"#)
private let scheduleRules = rules([
    (#"\bmonday\s*(through|thru|-|–|to)\s*friday\b|\bm\s*-\s*f\b"#, "Monday–Friday", ["monday", "m-", "m -"]),
    (#"\b(overnight|graveyard|third) shifts?\b|\bovernights\b"#, "Overnight shift", ["overnight", "graveyard", "third"]),
    (#"\bnight shifts?\b|\bnights\b"#, "Night shift", ["night"]),
    (#"\bevening shifts?\b|\bevenings\b"#, "Evening shift", ["evening"]),
    (#"\bday shifts?\b|\bdaytime hours\b"#, "Day shift", ["day shift", "daytime"]),
    (#"\bswing shifts?\b"#, "Swing shift", ["swing"]),
    (#"\brotating (shifts?|schedules?)\b"#, "Rotating shifts", ["rotating"]),
    (#"\b(weekends? (required|availability|are required)|work (on )?weekends|including (some )?weekends|saturdays? and sundays?|weekend shifts?)\b"#, "Weekends", ["weekend", "saturday"]),
    (#"\b(work|including|on) (some |certain |major )?holidays\b|holiday availability"#, "Some holidays", ["holiday"]),
    (#"\bflexible (schedule|hours|shifts?)\b|\bset your own (schedule|hours)\b|\bwork whenever you\b"#, "Flexible schedule", ["flexible", "set your own", "work whenever"]),
    (#"\bon[- ]call\b"#, "On call", ["on-call", "on call"]),
    (#"\bseasonal\b"#, "Seasonal", ["seasonal"]),
])

private let reMbps = Rx(#"(?i)\b(\d{2,4})\s*\+?\s*mbps\b"#)
private let setupRules = rules([
    (#"\b(macs?|macbooks?|apple (computers?|laptops?)|mac ?os)\b[^.]{0,40}\b(not (be )?(supported|allowed|accepted|compatible|permitted)|cannot be used|are not)\b|\b(no|not) (macs?|macbooks?)\b|\bpc only\b|\b(do not|don't|does not|doesn't|cannot|can't) (support|use|accept) (macs?|apple computers?|mac ?os)\b"#, "Won't work on a Mac", ["mac", "apple", "pc only"]),
    (#"\bwindows[- ]based (pc|computer|laptop)\b|\bwindows (10|11)\b[^.]{0,30}\b(required|or (higher|newer|later|above))\b|\b(pc|computer|laptop) (running|with) windows\b"#, "Needs a Windows PC", ["windows"]),
    (#"\bchromebooks?\b[^.]{0,40}\b(not (be )?(supported|allowed|accepted|compatible|permitted)|cannot be used)\b|\bno chromebooks?\b"#, "No Chromebooks", ["chromebook"]),
    (#"\b(provide|use|have|supply|own)\s+(your own|their own|a personal|your personal)\s+(computer|laptop|pc|desktop)\b|\b(own|personal) (computer|laptop|pc) (is )?required\b|\bmust have (a |your own )?(computer|laptop|pc)\b"#, "Your own computer", ["computer", "laptop", "pc", "desktop"]),
    (#"\b(provide|use|have|supply)\s+(your own|their own|a)\s+(usb\s+)?headset\b|\bheadset (is )?required\b"#, "Your own headset", ["headset"]),
    (#"\b(company[- ](provided|issued|supplied)|we (will )?(provide|ship|send|supply)( you)?( with)?( all)?( the)?( necessary)?) (laptop|computer|equipment|pc|hardware)\b|\bequipment (is |will be )?(provided|shipped|supplied)\b"#, "Equipment provided", ["laptop", "computer", "equipment", "pc", "hardware"]),
    (#"\bhard[- ]?wired\b|\bethernet\b|\bwired (internet|connection)\b"#, "Wired internet", ["wired", "ethernet"]),
    (#"\bhigh[- ]speed internet\b|\breliable internet\b"#, "High-speed internet", ["internet"]),
    (#"\bquiet\b[^.]{0,30}\b(work ?space|work area|room|office|environment|location)\b|\bdistraction[- ]free\b|\bdedicated (home )?(work ?space|office)\b"#, "Quiet workspace", ["quiet", "distraction", "dedicated"]),
])

private let reKPH = Rx(#"(?i)\b(\d{1,2},?\d{3})\s*\+?\s*(kph|ksph|keystrokes per hour|keystrokes an hour|key ?strokes/hour)\b"#)
private let reWPM = Rx(#"(?i)\b(\d{2,3})\s*\+?\s*(wpm|words per minute|net words)\b"#)
private let reLanguage = Rx(#"(?i)\b(?:bilingual|fluen(?:t|cy)|proficien(?:t|cy)|speak(?:s|ing)?)\b[^.]{0,30}?\b(spanish|french|portuguese|mandarin|cantonese|chinese|vietnamese|korean|german|italian|japanese|russian|arabic|haitian creole|tagalog|polish|hindi|asl|american sign language)\b"#)
private let otherRules = rules([
    (#"\bbackground (check|screening|investigation)\b"#, "Background check", ["background"]),
    (#"\bdrug (test|screen)(ing)?\b"#, "Drug test", ["drug"]),
    (#"\bcredit (check|history)\b"#, "Credit check", ["credit"]),
    (#"\b(must be|at least|be) 18( years( of age| old)?|\+| or older)\b"#, "18 or older", ["18"]),
    (#"\b(1099|independent contractor)\b"#, "Independent contractor (1099)", ["1099", "independent contractor"]),
    (#"\b(life|health|life and health|property (and|&) casualty|p&c|insurance)\s+(insurance\s+)?licen[sc]e\b"#, "Insurance license", ["licen"]),
    (#"\b(cpc|ccs|cpb|cbcs|rhit|crcr|chaa)\b"#, "Billing or coding certification", ["cpc", "ccs", "cpb", "cbcs", "rhit", "crcr", "chaa"]),
    (#"\b(pass|complete)[^.]{0,30}\b(typing|skills|assessment) (test|assessment)\b|\bassessment (is )?required\b"#, "Skills test", ["test", "assessment"]),
    (#"\b(cover letter (is )?(required|must be (included|attached|submitted))|(include|attach|submit|upload) (a |your )?cover letter|cover letters? (are )?required)\b"#, "Cover letter", ["cover letter"]),
    (#"\b(hirevue|spark hire|one[- ]way video|recorded video (interview|responses?)|video (interview|assessment) (is )?required|record (a |short )?video)\b"#, "Recorded video interview", ["hirevue", "spark hire", "one-way", "one way", "video"]),
    (#"\b(talent (pool|community|pipeline)|pipeline (role|requisition|posting|position)|evergreen (role|requisition|posting|position)|future (openings|opportunities|positions|needs)|not (an|a currently) (active|open) (opening|position|role)|always accepting applications|continuously accepting)\b"#, "Talent pool (not a specific opening)", ["talent", "pipeline", "evergreen", "future", "not an", "not a currently", "always accepting", "continuously accepting"]),
])

private let reNoBenefits = Rx(#"(?i)\b(no benefits|not (be )?eligible for (any )?(company )?benefits|benefits are not (provided|offered|available)|does not (include|offer) benefits)\b"#)
private let benefitRules = rules([
    (#"\b(health|medical) (insurance|benefits|coverage|plans?)\b|\bmedical,? dental\b|\bhealth,? dental\b"#, "Health insurance", ["health", "medical"]),
    (#"\bdental (insurance|coverage|plans?|benefits)\b|\b(medical|health),? (and )?dental\b|\bdental,? (and )?vision\b"#, "Dental", ["dental"]),
    (#"\bdental,? (and )?vision\b|\bvision (insurance|coverage|plans?|benefits)\b"#, "Vision", ["vision"]),
    (#"\b401\s?\(?k\)?|\b403\s?\(?b\)?|\bretirement (plan|savings|benefits)\b"#, "401(k)", ["401", "403", "retirement"]),
    (#"\bpaid time off\b|\bpto\b|\bpaid (vacation|holidays|sick)\b|\bvacation days\b"#, "Paid time off", ["paid", "pto", "vacation"]),
    (#"\bpaid training\b|\btraining is paid\b"#, "Paid training", ["training"]),
    (#"\btuition (reimbursement|assistance)\b"#, "Tuition help", ["tuition"]),
    (#"\b(sign[- ]on|signing|hiring) bonus\b"#, "Sign-on bonus", ["bonus"]),
    (#"\b(performance|quarterly|monthly|annual|incentive) bonus(es)?\b|\bbonus (eligible|eligibility|opportunit)"#, "Bonuses", ["bonus"]),
    (#"\b(home office|internet|phone|work[- ]from[- ]home|wfh|equipment) (stipend|reimbursement|allowance)\b"#, "Home office stipend", ["stipend", "reimbursement", "allowance"]),
    (#"\b(paid weekly|weekly pay(checks?)?)\b"#, "Paid weekly", ["weekly"]),
    (#"\b(parental|maternity|paternity) leave\b"#, "Parental leave", ["leave"]),
    (#"\bemployee (discounts?|stock purchase)\b"#, "Employee perks", ["employee"]),
])

private func titleCase(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst().lowercased() }

/// Pulls requirements, schedule, setup and benefits out of a full job posting.
public func jobRequirements(_ desc: String) -> JobReqs {
    let d = head(desc, 25_000)
    let low = LowerText(d)
    var r = JobReqs()
    // Keep the first non-optional duration and a separate preference if stated.
    var preference: String?
    if low.contains("experience") {
        for g in reYearsExp.allGroups(d) {
            let months = g[3].lowercased().hasPrefix("m")
            guard let n = Int(g[2]), n <= (months ? 99 : 20) else { continue }
            let unit = months ? (n == 1 ? "month" : "months") : (n == 1 ? "year" : "years")
            let before = g[4].lowercased().split(separator: " ").map(String.init).filter { !expFiller.contains($0) }
            let after = g[5].lowercased().split(separator: " ").map(String.init).filter { !expFiller.contains($0) }
            let what = (before.isEmpty ? after : before).prefix(3).joined(separator: " ")
            let label = "\(n)+ \(unit) of experience" + (what.isEmpty ? "" : " (\(what))")
            let suffix = g[6].lowercased()
            let preferred = suffix.isEmpty ? !g[1].isEmpty : !["required", "mandatory"].contains(suffix)
            if preferred {
                if preference == nil && n > 0 { preference = "Preferred: " + label }
            } else if r.experience.isEmpty {
                r.experience.append(n == 0 ? "No experience needed" : label)
            }
            if preference != nil && !r.experience.isEmpty { break }
        }
    }
    for x in expRules where r.experience.isEmpty && x.re.matches(d, lower: low) { r.experience.append(x.label) }
    if let preference { r.experience.append(preference) }
    // Schedule.
    for x in scheduleRules where x.re.matches(d, lower: low) {
        if x.label == "Night shift" && r.schedule.contains("Overnight shift") { continue }
        r.schedule.append(x.label)
    }
    if ["am", "pm", "a.m", "p.m"].contains(where: { low.contains($0) }), let g = reHours.groups(d) {
        func t(_ h: String, _ m: String, _ ap: String) -> String { h + (m.isEmpty || m == "00" ? "" : ":" + m) + " " + (ap.lowercased().hasPrefix("a") ? "AM" : "PM") }
        let zone: String = {
            let z = g[7].lowercased()
            if z.isEmpty { return "" }
            if z.hasPrefix("e") { return " ET" }; if z.hasPrefix("c") { return " CT" }
            if z.hasPrefix("m") { return " MT" }; if z.hasPrefix("p") { return " PT" }
            return ""
        }()
        r.schedule.append(t(g[1], g[2], g[3]) + "–" + t(g[4], g[5], g[6]) + zone)
    }
    if low.contains("hour"), let g = reWeekHours.groups(d), let a = Int(g[1]), a >= 10, a <= 60 {
        if let b = Int(g[2]), b > a, b <= 60 { r.schedule.append("\(a)–\(b) hrs/week") } else { r.schedule.append("\(a) hrs/week") }
    }
    // Setup.
    for x in setupRules where x.re.matches(d, lower: low) { r.setup.append(x.label) }
    if r.setup.contains("Equipment provided") { r.setup.removeAll { $0 == "Your own computer" } }
    if low.contains("mbps"), let g = reMbps.groups(d), let n = Int(g[1]), n >= 5, n <= 1000 { r.setup.append("\(n)+ Mbps internet") }
    // Other requirements.
    if ["wpm", "words per minute", "net words"].contains(where: { low.contains($0) }), let g = reWPM.groups(d), let n = Int(g[1]), n >= 20, n <= 120 { r.other.append("Typing \(n)+ WPM") }
    if ["kph", "ksph", "keystroke", "key stroke"].contains(where: { low.contains($0) }), let g = reKPH.groups(d), let n = Int(g[1].replacingOccurrences(of: ",", with: "")), n >= 3000, n <= 25000 {
        r.other.append("10-key \(kphText(n))+ KPH")
    }
    var langs: [String] = []
    let mayList = ["bilingual", "fluen", "proficien", "speak"].contains(where: { low.contains($0) })
    for g in mayList ? reLanguage.allGroups(d) : [] {
        var l = g[1].lowercased() == "asl" || g[1].lowercased() == "american sign language" ? "ASL" : titleCase(g[1])
        if l == "Haitian creole" { l = "Haitian Creole" }
        if !langs.contains(l) { langs.append(l) }
    }
    if !langs.isEmpty { r.other.append("Speaks " + langs.prefix(3).joined(separator: ", ")) }
    for x in otherRules where x.re.matches(d, lower: low) { r.other.append(x.label) }
    // Benefits.
    if low.contains("benefit") && reNoBenefits.matches(d) {
        r.benefits.append("No benefits")
    } else {
        for x in benefitRules where x.re.matches(d, lower: low) { r.benefits.append(x.label) }
    }
    return r
}

// MARK: - Ghost jobs

/// Days JobPerch has seen this job listed (reposts included), or 0.
public func daysListed(_ j: Job, now: Date = Date()) -> Int {
    guard let s = j.listedSince else { return 0 }
    return max(0, Int(now.timeIntervalSince(s) / 86400))
}

/// Why a listing might be a ghost job (posted but not really hiring), or nil.
public func ghostHint(_ j: Job, now: Date = Date()) -> String? {
    if j.reqs.other.contains(where: { $0.hasPrefix("Talent pool") }) {
        return "A talent pool posting: the company collects applications for future openings, so there may be no job right now"
    }
    let d = daysListed(j, now: now)
    if d >= 45 {
        return "Listed for \(d) days (reposts included). Some jobs stay up this long because the company is always hiring, others because no one is really being hired. Worth a try, but don't count on it."
    }
    return nil
}

// MARK: - Searching within jobs

private let squashKeep = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " "))
// Keep searchable field boundaries distinct from whitespace inside a field.
private let searchFieldSeparator = "\u{1F}"
private func squashText(_ s: String, preserveFields: Bool = false) -> String {
    // Most posting text is ASCII. Avoid Unicode folding and locale setup there.
    if s.utf8.allSatisfy({ $0 < 128 }) {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(s.utf8.count)
        for byte in s.utf8 {
            switch byte {
            case 65...90: bytes.append(byte + 32)
            case 97...122, 48...57: bytes.append(byte)
            case 9...13, 32: if bytes.last != 32 { bytes.append(32) }
            case 31 where preserveFields: bytes.append(31)
            default: break
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }
    var out = String.UnicodeScalarView()
    for u in s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased().unicodeScalars {
        if CharacterSet.whitespacesAndNewlines.contains(u) {
            if out.last != " " { out.append(" ") }
        } else if u.value == 31, preserveFields { out.append(u) }
        else if squashKeep.contains(u) { out.append(u) }
    }
    return String(out)
}

/// Parse once per filter change. Scoped searches avoid building the full posting text.
public struct JobQuery: Sendable {
    private static let token = Rx(#"(?i)(?:^|\s)(-?)(?:(title|company|skill|location|state|benefit|schedule|type|mode|minpay|maxpay|posted|seen|retrieved|closing|source|setup|experience|requirement|degree|maxexp|maxapply|has|is):)?((?:"[^"]*"?|[^\s"|]+)(?:\|(?:"[^"]*"?|[^\s"|]+))*)"#)
    private static let alternative = Rx(#""([^"]*)"?|([^"|]+)"#)
    private var referenceTime: Date?
    var timeSensitive: Bool { !dates.isEmpty || referenceTime != nil }
    private enum FlagChoice: Sendable {
        case new, retained, nationwide, expired, pay, deadline, benefits, skills, schedule, summary, estimate, date, equipment, healthinsurance, pto, paidtraining, retirement, experience, entrylevel, direct, retrieved, education, location, hourlypay, application, stateeligibility, requirements, restrictedremote
    }
    private var flags: [(choices: [FlagChoice], exclude: Bool)] = []
    private var limits: [(experience: Bool, value: Int, exclude: Bool)] = []
    private var payFilters: [(minimum: Bool, amount: Double, exclude: Bool)] = []
    private var terms: [(field: String, choices: [String], exclude: Bool)] = []
    private var broadExclusions: [[String]] = []

    private enum DateField: Equatable, Sendable {
        case posted, firstSeen, retrieved, closing
    }
    private var dates: [(field: DateField, window: ClosedRange<Date>, exclude: Bool)] = []
    private var modes: [(allowed: Set<WorkMode>, exclude: Bool)] = []
    private var states: [(codes: Set<String>, exclude: Bool)] = []

    /// Rank positive text clauses without reading long posting descriptions.
    public var hasRelevanceTerms: Bool {
        terms.contains { !$0.exclude && ["", "title", "company"].contains($0.field) && !$0.choices.isEmpty }
    }

    public func relevance(_ job: Job) -> Int {
        let title = searchWords(job.title).joined(separator: " ")
        let company = searchWords(job.company).joined(separator: " ")
        func score(_ field: String, _ choice: String) -> Int {
            if field == choice { return 12 }
            if field.hasPrefix(choice + " ") { return 9 }
            if (" " + field + " ").contains(" " + choice + " ") { return 6 }
            return field.contains(choice) ? 3 : 0
        }
        return terms.reduce(0) { total, term in
            guard !term.exclude, ["", "title", "company"].contains(term.field) else { return total }
            let best = term.choices.map { choice in
                let t = term.field == "company" ? 0 : score(title, choice)
                let c = term.field == "title" ? 0 : score(company, choice)
                return max(t, term.field == "" ? c / 2 : c)
            }.max() ?? 0
            return total + best
        }
    }

    public init(_ query: String, now: Date = Date()) {
        let normalized = query.replacingOccurrences(of: "“", with: "\"").replacingOccurrences(of: "”", with: "\"")
        for g in Self.token.allGroups(normalized) {
            let rawValue = g[3].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let field = g[2].lowercased()
            if field == "maxexp" || field == "maxapply" {
                let experience = field == "maxexp"
                let raw = rawValue.lowercased()
                let suffix = raw.last
                let value = suffix == "m" || (experience && suffix == "y") ? String(raw.dropLast()) : raw
                guard let number = Int(value), (0...1000).contains(number) else {
                    terms.append(("", [], false))
                    continue
                }
                let scale = experience && suffix != "m" ? 12 : 1
                limits.append((experience, number * scale, g[1] == "-"))
                continue
            }
            if field == "posted" || field == "seen" || field == "retrieved" || field == "closing" {
                let raw = rawValue.lowercased()
                let unit = raw.last
                let amount = unit == "h" || unit == "d" ? String(raw.dropLast()) : raw
                guard let n = Int(amount), (1...8760).contains(n) else {
                    terms.append(("", [], false))
                    continue
                }
                let seconds = Double(n) * (unit == "h" ? 3600 : 86400)
                let dateField: DateField = field == "closing" ? .closing : (field == "seen" ? .firstSeen : (field == "retrieved" ? .retrieved : .posted))
                let window = dateField == .closing ? now...now.addingTimeInterval(seconds) : now.addingTimeInterval(-seconds)...now
                dates.append((dateField, window, g[1] == "-"))
                continue
            }
            if field == "minpay" || field == "maxpay" {
                let raw = rawValue
                let number = raw.hasPrefix("$") ? String(raw.dropFirst()) : raw
                if let amount = Double(number), amount.isFinite, amount >= 0 {
                    payFilters.append((field == "minpay", amount, g[1] == "-"))
                } else {
                    terms.append(("", [g[0].trimmed.lowercased()], false))
                }
                continue
            }
            let parts = g[3].contains("|") ? Self.alternative.allGroups(g[3]).map { $0[1].isEmpty ? $0[2] : $0[1] } : [rawValue]
            let choices = parts.map {
                field == "skill" ? JobSkillVocabulary.key($0) : searchWords($0).joined(separator: " ")
            }.filter { !$0.isEmpty }
            if field == "has" || field == "is" {
                if field == "is" && choices.contains("expired") { referenceTime = now }
                let parsed = choices.compactMap { choice -> FlagChoice? in
                    switch (field, choice) {
                    case ("is", "new"): return .new
                    case ("is", "retained"): return .retained
                    case ("is", "nationwide"): return .nationwide
                    case ("is", "restrictedremote"), ("is", "restricted remote"): return .restrictedremote
                    case ("is", "expired"): return .expired
                    case ("has", "pay"): return .pay
                    case ("has", "deadline"): return .deadline
                    case ("has", "benefits"): return .benefits
                    case ("has", "skills"): return .skills
                    case ("has", "schedule"): return .schedule
                    case ("has", "summary"): return .summary
                    case ("has", "estimate"): return .estimate
                    case ("has", "date"): return .date
                    case ("has", "equipment"): return .equipment
                    case ("has", "pto"), ("has", "paid time off"): return .pto
                    case ("has", "paidtraining"), ("has", "paid training"): return .paidtraining
                    case ("has", "retirement"): return .retirement
                    case ("has", "healthinsurance"), ("has", "health insurance"): return .healthinsurance
                    case ("has", "experience"): return .experience
                    case ("is", "entrylevel"), ("is", "entry level"): return .entrylevel
                    case ("has", "direct"): return .direct
                    case ("has", "retrieved"): return .retrieved
                    case ("has", "education"), ("has", "degree"): return .education
                    case ("has", "location"): return .location
                    case ("has", "hourlypay"), ("has", "hourly pay"): return .hourlypay
                    case ("has", "application"), ("has", "applylink"): return .application
                    case ("has", "stateeligibility"), ("has", "state eligibility"): return .stateeligibility
                    case ("has", "requirements"): return .requirements
                    default: return nil
                    }
                }
                // Keep recognized alternatives; an entirely unknown flag group
                // is rejected by matches(), even for negative clauses.
                flags.append((parsed, g[1] == "-"))
                continue
            }
            // Unlike location: (a literal city/office text match), state:
            // looks for hiring eligibility, including remote state exceptions.
            if field == "state" {
                let codes = choices.compactMap { choice -> String? in
                    if let code = stateNames[choice] { return code }
                    let code = choice.uppercased()
                    return stateCodes.contains(code) ? code : nil
                }
                states.append((Set(codes), g[1] == "-"))
                continue
            }
            if field == "mode" {
                let allowed = choices.compactMap { choice -> WorkMode? in
                    switch choice.replacingOccurrences(of: " ", with: "") {
                    case "remote", "wfh", "workfromhome": return .remote
                    case "hybrid": return .hybrid
                    case "office", "inoffice", "onsite", "inperson": return .office
                    default: return nil
                    }
                }
                modes.append((Set(allowed), g[1] == "-"))
                continue
            }
            if !choices.isEmpty { terms.append((field, choices, g[1] == "-")) }
        }
        if terms.lazy.filter({ $0.field.isEmpty }).prefix(2).count == 2 {
            broadExclusions = terms.filter { $0.field.isEmpty && $0.exclude }.map { $0.choices }
        }
        // All clauses are ANDed. Check structured fields before loading large descriptions.
        if terms.count > 1 {
            terms.sort { a, b in
                if a.field.isEmpty != b.field.isEmpty { return !a.field.isEmpty }
                return a.field < b.field
            }
        }
    }

    public func matches(_ job: Job, text: () -> String) -> Bool {
        for rule in modes {
            guard !rule.allowed.isEmpty, rule.allowed.contains(job.workMode) != rule.exclude else { return false }
        }
        for rule in states {
            guard !rule.codes.isEmpty,
                  jobMatchesEligibleStates(job, selected: rule.codes) != rule.exclude else { return false }
        }
        for rule in flags {
            guard !rule.choices.isEmpty else { return false }
            let hit = rule.choices.contains { choice in
                switch choice {
                case .new: return job.isNew
                // A prior listing kept after a partial source failure, not
                // proof that the opening is closed or unavailable.
                case .retained: return job.note.contains(cachedBoardNote)
                case .nationwide: return isNationwideRemote(job)
                case .restrictedremote: return hasRestrictedRemoteCoverage(job)
                case .expired:
                    guard let deadline = job.closes, let now = referenceTime else { return false }
                    return deadline < now
                case .pay: return job.payHourly > 0 || !job.pay.trimmed.isEmpty
                case .deadline: return job.closes != nil
                case .benefits: return job.reqs.benefits.contains { $0 != "No benefits" && !$0.isEmpty }
                case .skills: return !job.skills.isEmpty
                case .schedule: return !job.reqs.schedule.isEmpty
                case .summary: return !job.summary.trimmed.isEmpty
                case .estimate: return job.applyMins > 0
                case .date: return job.posted != nil
                case .equipment: return job.reqs.setup.contains("Equipment provided")
                case .pto: return job.reqs.benefits.contains("Paid time off")
                case .paidtraining: return job.reqs.benefits.contains("Paid training")
                case .retirement: return job.reqs.benefits.contains("401(k)")
                case .healthinsurance: return job.reqs.healthInsurance
                case .experience: return !job.reqs.experience.isEmpty
                case .entrylevel: return job.reqs.experience.contains { $0 == "Entry level" || $0 == "No experience needed" }
                case .direct: return !job.followUrl.isEmpty || readers[job.source] != nil
                case .retrieved: return job.lastRetrieved != nil
                case .education: return !job.degree.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && job.degree != "Degree not stated"
                case .location: return !job.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                case .hourlypay: return job.payHourly.isFinite && job.payHourly > 0
                case .stateeligibility: return job.eligibleStateCodes?.contains(where: stateCodes.contains) == true
                case .requirements:
                    return [job.reqs.experience, job.reqs.setup, job.reqs.schedule, job.reqs.other, job.skills, job.asks].contains { labels in
                        labels.contains { !$0.trimmed.isEmpty }
                    } || (!job.degree.trimmed.isEmpty && job.degree != "Degree not stated")
                case .application:
                    guard let url = URL(string: job.applyURL) else { return false }
                    return applicationBrowserURLAllowed(url)
                }
            }
            if hit == rule.exclude { return false }
        }
        for rule in dates {
            let date: Date?
            switch rule.field {
            case .posted: date = job.posted
            case .firstSeen: date = job.firstSeen
            case .retrieved: date = job.lastRetrieved
            case .closing: date = job.closes
            }
            let hit = date.map { rule.window.contains($0) } ?? false
            if hit == rule.exclude { return false }
        }
        for rule in payFilters {
            let hit = job.payHourly > 0 && (rule.minimum ? job.payHourly >= rule.amount : job.payHourly <= rule.amount)
            if hit == rule.exclude { return false }
        }
        for rule in limits {
            let actual = rule.experience ? statedExperienceMonths(job) : (job.applyMins > 0 ? job.applyMins : nil)
            if (actual.map { $0 <= rule.value } ?? false) == rule.exclude { return false }
        }
        var full: String?
        var checkedBroadExclusions = false
        // Terms sharing a scope reuse one normalization per job.
        var lastField = "", normalized = ""
        var title: String?, company: String?
        var cachedSkillKeys: [String]?
        func normalizedTitle() -> String {
            if let title { return title }
            let value = squashText(job.title)
            title = value
            return value
        }
        func normalizedCompany() -> String {
            if let company { return company }
            let value = squashText(job.company)
            company = value
            return value
        }
        for term in terms {
            func scoped(_ value: String) -> String {
                if lastField != term.field {
                    normalized = squashText(value)
                    lastField = term.field
                }
                return normalized
            }
            func containsChoice(_ value: String) -> Bool {
                term.choices.contains { value.contains($0) }
            }
            let hit: Bool
            switch term.field {
            case "requirement": hit = job.asks.contains { containsChoice(squashText($0)) }
            case "experience": hit = job.reqs.experience.contains { containsChoice(squashText($0)) }
            case "degree":
                hit = term.choices.contains { choice in
                    switch choice {
                    case "required", "degree required": return job.degree == "Degree required"
                    case "none", "no", "no degree", "no degree required": return job.degree == "No degree required"
                    case "preferred", "optional": return job.degree == "Degree preferred / or experience"
                    case "unknown", "unstated": return job.degree.isEmpty || job.degree == "Degree not stated"
                    default: return false
                    }
                }
            case "source": hit = containsChoice(scoped(job.source))
            case "setup": hit = job.reqs.setup.contains { containsChoice(squashText($0)) }
            case "title": hit = containsChoice(normalizedTitle())
            case "company": hit = containsChoice(normalizedCompany())
            case "skill":
                if cachedSkillKeys == nil { cachedSkillKeys = job.skills.map(JobSkillVocabulary.key) }
                hit = cachedSkillKeys?.contains(where: containsChoice) == true
            case "location": hit = containsChoice(scoped(job.location))
            case "benefit": hit = job.reqs.benefits.contains { containsChoice(squashText($0)) }
            case "schedule": hit = job.reqs.schedule.contains { containsChoice(squashText($0)) }
            case "type": hit = containsChoice(squashText(job.jobType)) || containsChoice(squashText(job.category))
            default:
                if !checkedBroadExclusions {
                    checkedBroadExclusions = true
                    // A negative title/employer hit rejects this listing outright,
                    // even when an earlier positive word needs the full posting.
                    for choices in broadExclusions where choices.contains(where: {
                        normalizedTitle().contains($0) || normalizedCompany().contains($0)
                    }) {
                        return false
                    }
                }
                if let full {
                    hit = containsChoice(full)
                } else if (!term.exclude || broadExclusions.isEmpty),
                          containsChoice(normalizedTitle()) || containsChoice(normalizedCompany()) {
                    // Positive and excluded title/company hits both resolve without reading descriptions.
                    hit = true
                } else {
                    let value = text()
                    full = value
                    hit = containsChoice(value)
                }
            }
            if hit == term.exclude { return false }
        }
        return true
    }
}

public func jobMatchesQuery(_ j: Job, _ query: String) -> Bool {
    JobQuery(query).matches(j) { jobSearchText(j) }
}

/// The words of a search, lowercased, without punctuation ("Part-time!" → ["parttime"]).
public func searchWords(_ query: String) -> [String] {
    squashText(query).split(separator: " ").map(String.init).filter { !$0.isEmpty }
}

/// Everything a search looks through for one job, lowercased and without punctuation. Worth keeping per job.
public func jobSearchText(_ j: Job) -> String {
    let r = j.reqs
    var parts: [String] = [j.title, j.company, j.pay, j.location, j.workMode.rawValue, j.category, j.summary, j.snippet, j.degree, j.jobType]
    // Search common work-arrangement wording even when the feed uses a different label.
    switch j.workMode {
    case .remote: parts.append("work from home WFH telecommute telework fully remote")
    case .hybrid: parts.append("hybrid mixed schedule blended schedule")
    case .office: parts.append("in office inoffice onsite on site in person inperson office based")
    }
    parts.append(contentsOf: [j.scope, j.note, j.source])
    parts.append(contentsOf: j.skills)
    parts.append(contentsOf: r.experience)
    parts.append(contentsOf: r.schedule)
    parts.append(contentsOf: r.setup)
    parts.append(contentsOf: r.other)
    parts.append(contentsOf: r.benefits)
    parts.append(contentsOf: j.asks)
    return squashText(parts.joined(separator: searchFieldSeparator), preserveFields: true)
}

// MARK: - Application deadlines

private let reDeadline = Rx(#"(?i)\b(apply by|apply before|applications? (are |is )?(due|accepted (until|through)|will (be accepted|close)|close[sd]?|closing)|(application )?deadline( to apply)?( is)?|closing date|posting (closes|close date|end date|expires|will close)|job (posting )?(closes|expires)|open until|accepting applications (until|through)|this (position|role|posting) (closes|will close))\b[^.\n]{0,60}"#)

/// The date a posting says applications close, if it says one (within the next 4 months).
/// Made once: creating a date detector is slow, and it's safe to share.
nonisolated(unsafe) private let dateDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)

public func closingDate(_ desc: String, now: Date = Date()) -> Date? {
    let text = head(desc, 25_000)
    let phrases = reDeadline.all(text).prefix(4)
    guard !phrases.isEmpty, let detector = dateDetector else { return nil }   // most postings have no deadline
    for phrase in phrases {
        let ns = phrase as NSString
        for m in detector.matches(in: phrase, options: [], range: NSRange(location: 0, length: ns.length)) {
            guard var d = m.date else { continue }
            // "Dec 20" with no year: the next Dec 20.
            if d < now.addingTimeInterval(-86400 * 30), let next = Calendar.current.date(byAdding: .year, value: 1, to: d) { d = next }
            if d > now.addingTimeInterval(-86400 * 2) && d < now.addingTimeInterval(86400 * 120) { return d }
        }
    }
    return nil
}

/// Whole days until a job closes (0 = today, negative = already closed), or nil when no deadline is known.
public func daysUntilClose(_ j: Job, now: Date = Date()) -> Int? {
    guard let c = j.closes else { return nil }
    let cal = Calendar.current
    return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: c)).day
}

// MARK: - Working hours in your own time zone
//
// "9 AM–5 PM PT" means noon–8 PM for someone in Georgia. The app reads the hours and zone from the
// posting, then shows them in the time zone your Mac is set to, and flags very early starts or late ends.

public struct YourHours: Equatable, Sendable {
    /// Like "12–8 PM your time".
    public let text: String
    /// Starts before 7 AM your time.
    public let early: Bool
    /// Ends after 7 PM your time (or runs past midnight).
    public let late: Bool
}

private let reHoursLabel = Rx(#"^(\d{1,2})(?::(\d{2}))? (AM|PM)–(\d{1,2})(?::(\d{2}))? (AM|PM) (ET|CT|MT|PT)$"#)
private let usZones = ["ET": "America/New_York", "CT": "America/Chicago", "MT": "America/Denver", "PT": "America/Los_Angeles"]

private func minutesOfDay(_ h: String, _ m: String, _ ap: String) -> Int? {
    guard let hh = Int(h), (1...12).contains(hh) else { return nil }
    let mm = Int(m) ?? 0
    return ((hh % 12) + (ap == "PM" ? 12 : 0)) * 60 + mm
}

/// A time of day like "8 PM", "8:30 AM", "12 PM".
func clockText(_ minutes: Int, ampm: Bool = true) -> String {
    let m = ((minutes % 1440) + 1440) % 1440
    let h24 = m / 60, mm = m % 60
    let h12 = h24 % 12 == 0 ? 12 : h24 % 12
    return "\(h12)" + (mm == 0 ? "" : String(format: ":%02d", mm)) + (ampm ? (h24 < 12 ? " AM" : " PM") : "")
}

/// The posting's hours (one of its schedule labels, like "9 AM–5 PM PT") in your time zone.
/// Nil when the posting gives no time zone, or it's the same as yours.
public func yourHours(_ schedule: [String], in tz: TimeZone = .current, on date: Date = Date()) -> YourHours? {
    for label in schedule {
        guard let g = reHoursLabel.groups(label), let zoneID = usZones[g[7]], let theirs = TimeZone(identifier: zoneID),
              let start = minutesOfDay(g[1], g[2], g[3]), let end = minutesOfDay(g[4], g[5], g[6]) else { continue }
        let shift = (tz.secondsFromGMT(for: date) - theirs.secondsFromGMT(for: date)) / 60
        if shift == 0 { return nil }
        let s = start + shift
        var e = end + shift
        if e <= s { e += 1440 }   // overnight shift
        let sDay = ((s % 1440) + 1440) % 1440
        let eDay = sDay + (e - s)
        // "12–8 PM" when both are in the same half of the day, otherwise "7 AM–3 PM".
        let samePart = (sDay < 720) == ((eDay % 1440) < 720) && eDay < 1440
        let text = (samePart ? clockText(sDay, ampm: false) : clockText(sDay)) + "–" + clockText(eDay) + " your time"
        return YourHours(text: text, early: sDay < 7 * 60, late: eDay > 19 * 60)
    }
    return nil
}

// MARK: - Typing speed

private let reTypingLabel = Rx(#"^Typing (\d+)\+ WPM$"#)

/// The typing speed a posting asks for, in words per minute (from its "Typing 45+ WPM" requirement).
public func typingNeeded(_ r: JobReqs) -> Int? {
    for o in r.other { if let g = reTypingLabel.groups(o), let n = Int(g[1]) { return n } }
    return nil
}

public struct TypingResult: Equatable, Sendable {
    /// Net words per minute: correctly typed characters ÷ 5, per minute (the usual way employers count).
    public let wpm: Int
    /// Share of typed characters that were right, 0–100.
    public let accuracy: Int
}

/// Scores a typing test: what you typed against the passage, over how many seconds.
public func typingScore(target: String, typed: String, seconds: Double) -> TypingResult {
    let t = Array(target), y = Array(typed)
    guard !y.isEmpty, seconds > 0 else { return TypingResult(wpm: 0, accuracy: 0) }
    var correct = 0
    for i in 0..<min(t.count, y.count) where t[i] == y[i] { correct += 1 }
    let minutes = max(seconds, 1) / 60
    let wpm = Int((Double(correct) / 5 / minutes).rounded())
    return TypingResult(wpm: wpm, accuracy: Int((Double(correct) / Double(y.count) * 100).rounded()))
}

/// Short, plain passages for the typing test (the kind of text data entry and support jobs involve).
public let typingPassages = [
    "Thank you for calling. I can help you with that today. May I have your account number and the name on the account? I see the order shipped on Monday and should arrive by Friday. Is there anything else I can help you with?",
    "Please enter the patient name, date of birth and insurance member number exactly as they appear on the card. Check the claim for missing codes before you submit it, and note any changes in the comments field.",
    "The invoice total did not match the purchase order, so I put the payment on hold and sent a note to the vendor. Once they send a corrected invoice, I will update the record and release the payment the same day.",
    "Customer called about a late delivery. Confirmed the address, checked the tracking number and found the package was held at the local office. Scheduled redelivery for tomorrow and emailed the customer a confirmation.",
]

// MARK: - 10-key speed

private let reTenKeyLabel = Rx(#"^10-key ([\d,]+)\+ KPH$"#)

/// The 10-key speed a posting asks for, in keystrokes per hour (from its "10-key 8,000+ KPH" requirement).
public func tenKeyNeeded(_ r: JobReqs) -> Int? {
    for o in r.other {
        if let g = reTenKeyLabel.groups(o), let n = Int(g[1].replacingOccurrences(of: ",", with: "")) { return n }
    }
    return nil
}

/// "8,000"
public func kphText(_ n: Int) -> String { n.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US"))) }

/// Scores a 10-key test: correct keystrokes (digits, decimal points and Enter) per hour.
/// The accuracy part is the same as the typing test's.
public func tenKeyScore(target: String, typed: String, seconds: Double) -> TypingResult {
    let t = Array(target), y = Array(typed)
    guard !y.isEmpty, seconds > 0 else { return TypingResult(wpm: 0, accuracy: 0) }
    var correct = 0
    for i in 0..<min(t.count, y.count) where t[i] == y[i] { correct += 1 }
    let kph = Int((Double(correct) * 3600 / max(seconds, 1)).rounded())
    return TypingResult(wpm: kph, accuracy: Int((Double(correct) / Double(y.count) * 100).rounded()))
}

/// Numbers to key in for the 10-key test, one per line, like amounts and account numbers on forms.
public func tenKeyPassage(seed: UInt64 = UInt64.random(in: 1...UInt64.max)) -> String {
    var x = seed
    func next(_ n: Int) -> Int { x = x &* 6364136223846793005 &+ 1442695040888963407; return Int((x >> 33) % UInt64(n)) }
    var lines: [String] = []
    for i in 0..<60 {
        switch i % 3 {
        case 0: lines.append("\(next(900) + 100).\(String(format: "%02d", next(100)))")   // an amount: 482.19
        case 1: lines.append("\(next(90000) + 10000)")                                     // a 5-digit number
        default: lines.append("\(next(9000) + 1000)")                                      // a 4-digit code
        }
    }
    return lines.joined(separator: "\n")
}

// MARK: - The posting's own requirements list

/// A pattern for headings: each phrase must start with a capital letter ("Requirements", not "the requirements"),
/// the rest in any case ("REQUIREMENTS" too).
private func headingPattern(_ phrases: [String], colon: Bool) -> String {
    let alts = phrases.map { p -> String in
        let first = String(p.prefix(1)).uppercased()
        let rest = NSRegularExpression.escapedPattern(for: String(p.dropFirst())).replacingOccurrences(of: "'", with: "(?:'|’)")
        return first + "(?i:" + rest + ")"
    }
    return "\\b(?:" + alts.joined(separator: "|") + ")\\b" + (colon ? "\\s*:" : "\\s*:?")
}
private let reAskHeading = Rx(headingPattern(["minimum qualifications", "basic qualifications", "preferred qualifications", "required qualifications",
                                               "job requirements", "qualifications", "requirements", "what you'll need", "what you need",
                                               "what you bring", "what we're looking for", "must-haves", "must haves", "skills and experience",
                                               "skills & experience"], colon: false)
                              + "|" + headingPattern(["you have", "you'll have", "who you are", "about you", "what we look for"], colon: true))
private let reAskStop = Rx(headingPattern(["benefits", "what we offer", "we offer", "perks", "compensation", "pay range", "salary range",
                                            "about us", "about the company", "about the team", "responsibilities", "what you'll do",
                                            "key duties", "duties", "equal opportunity", "equal employment", "why join", "why you'll love",
                                            "how to apply", "our culture", "physical demands", "work environment"], colon: false))
private let reBullet = Rx(#"\s*(?:[•●▪◦▸►✓✔]|(?<=\s)[-*](?=\s+[A-Z]))\s*"#)
private let reSentenceEnd = Rx(#"(?<=[a-z0-9)])\.\s+(?=[A-Z])"#)

/// Up to 10 requirements from the posting's own list ("Requirements", "Qualifications", "What you'll need"…),
/// cut off where the next section ("Benefits", "Responsibilities"…) starts. Empty when there's no such list.
public func requirementItems(_ desc: String) -> [String] {
    guard let h = reAskHeading.firstRange(desc) else { return [] }
    var rest = String(desc[h.upperBound...].prefix(2500))
    if let stop = reAskStop.firstRange(rest), rest.distance(from: rest.startIndex, to: stop.lowerBound) > 20 {
        rest = String(rest[..<stop.lowerBound])
    }
    // Bulleted lists first; otherwise sentences.
    var parts = reBullet.split(rest)
    if parts.count < 3 { parts = reSentenceEnd.split(rest) }
    var out: [String] = []
    for p in parts {
        var t = p.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ";,:.")))
        guard t.count >= 8 else { continue }
        if t.count > 200 {
            let cut = String(t.prefix(200))
            t = (cut.range(of: " ", options: .backwards).map { String(cut[..<$0.lowerBound]) } ?? cut) + "…"
        }
        if let f = t.first, f.isLowercase { t = f.uppercased() + t.dropFirst() }
        if !out.contains(t) { out.append(t) }
        if out.count == 10 { break }
    }
    return out.count >= 2 ? out : []
}

/// Which of a posting's requirements mention a skill from your resume.
public func asksOnResume(_ asks: [String], skills: [String]) -> Set<String> {
    let lower = skills.map { $0.lowercased() }.filter { $0.count >= 3 }
    return Set(asks.filter { a in let l = a.lowercased(); return lower.contains { l.contains($0) } })
}
