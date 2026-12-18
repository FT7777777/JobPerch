import Foundation

// MARK: - Closed postings

private let reClosed = Rx(#"(?i)(no longer accepting applications|no longer accepting applicants|position has been filled|this (job|position|posting|requisition) (has )?(expired|closed|been closed|is closed|is no longer available)|job (posting )?is no longer available|posting has expired|applications? (are|is) (now )?closed|this job has been filled)"#)

/// A posting that says it's no longer open.
public func closedReason(_ desc: String) -> String {
    reClosed.first(desc).map { "says “\($0)”" } ?? ""
}

// MARK: - Scams

let accountCredentialWarning = "asks you to disclose private account credentials"
let privateCodeWarning = "asks you to hand over a private login code"
let earningsWarning = "asks for payment to release earnings"
let personalFundsWarning = "asks you to route business funds through your personal account"
let remoteAccessWarning = "asks for remote control of your personal device"
let giftCardCodeWarning = "asks you to send gift card redemption codes"
let checkOverpaymentWarning = "asks you to deposit a check and send the extra money back"

private let scamSignals: [(re: Rx, weight: Int, why: String)] = [
    (Rx(#"(?i)(?<!never )(?<!not )(?<!don't )(?<!don’t )(?<!never ask you to )(?<!not ask you to )\b(?:send|text|email|share|give|provide|forward)\s+(?:us|me|your recruiter|the recruiter|the hiring manager)\s+(?:your |the )?(?:(?:email|bank|banking|personal|existing|current|account) (?:account )?(?:password|login credentials)|password for your (?:email|bank|personal) account)\b"#, anyOf: ["password", "credentials"]), 5, accountCredentialWarning),
    (Rx(#"(?i)(?<!never )(?<!not )(?<!don't )(?<!don’t )(?<!never ask you to )(?<!not ask you to )\b(?:give|grant|allow)\s+(?:us|me|your recruiter|the recruiter|the interviewer|the hiring manager)\s+(?:full |direct )?remote\s+(?:access|control)\s+(?:to|of|over)\s+your\s+(?:own |personal )?(?:computer|laptop|phone|device)\b"#, anyOf: ["remote"]), 5, remoteAccessWarning),
    (Rx(#"(?i)(?<!never )(?<!not )(?<!don't )(?<!don’t )(?<!never ask you to )(?<!not ask you to )\buse\s+your\s+(?:own |personal )(?:bank |checking |savings )?account\s+to\s+(?:receive|transfer|forward|process|deposit)\s+(?:our |the |company |client |customer )?(?:payments|funds|money|checks|transactions)\b"#, anyOf: ["account"]), 5, personalFundsWarning),
    (Rx(#"(?i)(?<!never )(?<!not )(?<!don't )(?<!don’t )(?<!never ask you to )(?<!not ask you to )\b(?:send|text|email|share|forward)\s+(?:me|us|your recruiter|the recruiter)\s+(?:your |the |a )?(?:gift[- ]card (?:redemption )?(?:codes?|pins?)|(?:codes?|pins?) (?:from|on) (?:your |the )?gift cards?)\b"#, anyOf: ["gift"]), 5, giftCardCodeWarning),
    (Rx(#"(?i)(?<!never )(?<!not )(?<!don't )(?<!don’t )(?<!never ask you to )(?<!not ask you to )\b(?:send|text|forward|give|share)\s+(?:me|us|your recruiter|the recruiter)\s+(?:your |the |a )?(?:one[- ]time (?:password|passcode|code)|otp|(?:verification|login|security|2fa|authentication) code)\b"#, anyOf: ["code", "otp", "password"]), 5, privateCodeWarning),
    (Rx(#"(?i)(?<!never )(?<!not )(?<!don't )(?<!don’t )(?<!never ask you to )(?<!not ask you to )\b(?:pay|deposit|transfer|top up)\s+(?:a |the |your )?(?:\$[\d,.]+|(?:withdrawal |processing |release |activation )?fee|funds|money|balance|usdt|crypto)\s+(?:in order )?to\s+(?:withdraw|unlock|release|cash out|access)\s+(?:your |the )?(?:earnings|commission|salary|paycheck|funds|wages|balance|profits|payout)\b"#, anyOf: ["withdraw", "unlock", "release", "cash out", "access"]), 5, earningsWarning),
    (Rx(#"(?i)(interview|recruiter|hiring manager|contact|reach out|message)[^.]{0,60}\b(telegram|whatsapp|signal app|google hangouts|wire app)\b|\b(telegram|whatsapp|google hangouts|wire app)\b[^.]{0,40}(interview|recruiter|hiring manager)|interview (will be )?(conducted )?(via|over|by) (text|chat|im|instant message)"#, anyOf: ["telegram", "whatsapp", "signal app", "hangouts", "wire app", "interview"]), 3, "interviews over chat apps"),
    (Rx(#"(?i)(send (you )?a check|deposit (the|a|your) check|cashier'?s check|mobile deposit|reimburse(d)? (you )?for (your )?equipment)"#, anyOf: ["check", "deposit", "reimburse"]), 3, "check-deposit scheme"),
    (Rx(#"(?i)(purchase|buy) (your own |the |necessary )?(equipment|software|laptop|supplies|gift cards?)"#, anyOf: ["purchase", "buy"]), 3, "asks you to buy equipment"),
    (Rx(#"(?i)(starter kit|training fee|registration fee|application fee|pay (a|the|for) (training|certification|background check|onboarding)|processing fee)"#, anyOf: ["starter kit", "fee", "training", "certification", "background check", "onboarding"]), 3, "asks you to pay fees"),
    (Rx(#"(?i)(reship|package (handler|forwarding|inspector)|parcel forwarding|receive packages)"#, anyOf: ["reship", "package", "parcel"]), 3, "package reshipping"),
    (Rx(#"(?i)(paid|pay you|payment|salary|wages|compensation|receive|send)[^.]{0,40}\b(western union|moneygram|zelle|cash ?app|bitcoin|gift cards?)\b"#, anyOf: ["western union", "moneygram", "zelle", "cash", "bitcoin", "gift card"]), 2, "unusual payment methods"),
    (Rx(#"(?i)(send|provide|submit|share|email|text)( us| me)? (your|a copy of your|a photo of your) (social security number|ssn|bank (account|routing)( number| details| information)?|driver'?s license|credit card)"#, anyOf: ["social security", "ssn", "bank ", "driver", "credit card"]), 3, "asks for ID or bank info up front"),
    (Rx(#"(?i)\b[\w.+-]+@(gmail|yahoo|outlook|hotmail|aol|icloud|proton(mail)?)\.(com|me)\b"#, anyOf: ["@gmail", "@yahoo", "@outlook", "@hotmail", "@aol", "@icloud", "@proton"]), 2, "recruiter uses a personal email"),
    (Rx(#"(?i)(no interview( required| needed)?|hired (on the spot|immediately)|start (today|immediately) and (earn|get paid))"#, anyOf: ["no interview", "hired on the spot", "hired immediately", "start today", "start immediately"]), 2, "no real hiring process"),
    (Rx(#"(?i)(commission[- ]only|unlimited (earning|income)|be your own boss|financial freedom|network marketing|\bmlm\b|residual income|recruit (others|your friends))"#, anyOf: ["commission", "unlimited", "be your own boss", "financial freedom", "network marketing", "mlm", "residual income", "recruit "]), 2, "commission-only or MLM"),
    (Rx(#"(?i)(mystery shopper|envelope stuffing|assembl(e|ing) products at home|typing captchas?|paid to (like|watch|click))"#, anyOf: ["mystery shopper", "envelope stuffing", "assembl", "captcha", "paid to "]), 3, "classic work-from-home scam"),
    (Rx(#"(?i)(onlyfans|fansly|fan chat|chatter for (creators|models)|adult (content|entertainment)|\(18\+\))"#, anyOf: ["onlyfans", "fansly", "fan chat", "chatter for", "adult ", "(18+)"]), 3, "adult content work"),
    (Rx(#"(?i)(forms\.gle|docs\.google\.com/forms|bit\.ly/|tinyurl\.com|t\.me/|wa\.me/|chat\.whatsapp\.com|jotform\.com|linktr\.ee)"#, anyOf: ["forms.gle", "docs.google.com/forms", "bit.ly/", "tinyurl.com", "t.me/", "wa.me/", "chat.whatsapp.com", "jotform.com", "linktr.ee"]), 3, "applications go through a form or chat link instead of a hiring site"),
    (Rx(#"(?i)(interview (will be )?(held |conducted )?(via|over|through) (text|chat|instant message|im\b)|text[- ]based interview|chat interview)"#, anyOf: ["interview"]), 3, "interview by text or chat"),
    (Rx(#"(?i)(we (will )?(send|mail) you a check|equipment (will be )?(purchased|paid) (by you|upfront)|vendor (we|you) (will )?use to purchase)"#, anyOf: ["send you a", "mail you a", "equipment", "vendor"]), 3, "equipment payment setup"),
    (Rx(#"(?i)(urgent(ly)? hiring|immediate start).{0,80}(no experience|no interview)|(\$\d{3,}|\d{3,} dollars) (per|a) (day|week) (for|doing) (data entry|typing|chat)"#, anyOf: ["urgent", "immediate start", "data entry", "typing", "chat"]), 2, "too-good-to-be-true pitch"),
    (Rx(#"(?i)(text (us|me|our (recruiter|hiring manager)) (at|on)|contact (us|me) (on|via) (whatsapp|telegram))"#, anyOf: ["text us", "text me", "text our", "whatsapp", "telegram"]), 3, "asks you to text a number"),
    // "Task" scams, the most reported job scam since 2024: rate apps or products, complete sets of orders, "unlock" commission, then pay in.
    (Rx(#"(?i)((app|product|hotel|movie|music|video|review) (optimi[sz]ation|boost(ing)?|rating|data submission) (tasks?|jobs?|work)|order[- ]grabbing|grab (the )?orders|(complete|submit|finish) (\d+|a set of|sets of) (tasks|orders|ratings|reviews|sets)\b[^.]{0,80}(commission|earn|paid|unlock)|unlock (your |the )?(commission|earnings|salary|next set)|boost (the )?(ratings?|rankings?|visibility) of (apps|products|hotels))"#, anyOf: ["optimisation", "optimization", "boost", "rating", "data submission", "order", "grab", "commission", "earn", "paid", "unlock"]), 3, "a \"tasks for commission\" scheme"),
    (Rx(#"(?i)((deposit|recharge|top[- ]?up|fund|prepay)[^.]{0,40}(usdt|tether|crypto(currency)?|bitcoin|your (work|task|training|trial) account)|negative (account )?balance[^.]{0,60}(deposit|pay|top[- ]?up))"#, anyOf: ["usdt", "tether", "crypto", "bitcoin", "work account", "task account", "training account", "trial account", "negative"]), 3, "asks you to deposit money or crypto"),
]
private let reNotEntry = Rx(#"(?i)senior|lead|engineer|manager|bilingual|licensed|certified|nurse|coder"#)
private let reEntry = Rx(#"(?i)entry[- ]level|no experience|data entry|typist|clerk"#)
private let rePayInTitle = Rx(#"\$\s?\d"#)
private let reNoName = Rx(#"(?i)^(remote|work from home|wfh|online|data entry|hiring|jobs?|careers?|staffing)( (jobs?|work|hiring|now|inc|llc|company|solutions|team))*\.?$"#)
private let reMoneyRange = Rx(#"(?i)\$\s?(\d{1,3}(?:,\d{3})+|\d+)(\.\d{1,2})?\s?(k)?(?:\s*(?:-|–|—|to|and)\s*(?:usd\s*)?\$?\s?(\d{1,3}(?:,\d{3})+|\d+)(\.\d{1,2})?\s?(k)?)?"#)

/// The scam score (0 = no warning signs) and reasons. 3 or more drops a job-board listing.
public func scamScore(title: String, desc: String, company: String, pay: String, category: String) -> (score: Int, why: [String]) {
    let raw = title + " \n " + desc
    let text = Rx.prepare(raw.contains("\u{200B}") || raw.contains("\u{2060}") ? raw.replacingOccurrences(of: "\u{200B}", with: "").replacingOccurrences(of: "\u{2060}", with: "") : raw)
    let low = LowerText(text)
    var score = 0
    var why: [String] = []
    for s in scamSignals where s.re.matches(text, lower: low) {
        score += s.weight
        why.append(s.why)
    }
    if ApplicantEvidence.checkOverpaymentRequest(desc) {
        score += 5
        why.append(checkOverpaymentWarning)
    }
    if unrealisticPay(pay) { score += 3; why.append("made-up pay range") }
    let h = payHourly(pay)
    if !reNotEntry.matches(title) {
        let entry = category == Cat.data || reEntry.matches(title)
        if entry && h >= 40 { score += 3; why.append("unrealistic pay for entry-level work") }
        else if h >= 40 && (category == Cat.service || category == Cat.ai) { score += 2; why.append("unrealistic pay for entry-level work") }
    }
    // Pay advertised in the title ("Data Entry Clerk $45 per Hour") is a common bait pattern.
    if rePayInTitle.matches(title) { score += 1; why.append("pay in the job title") }
    if reNoName.matches(company.trimmed) { score += 2; why.append("no real company name") }
    return (score, why)
}

/// Reasons to drop a listing as a likely scam, or "". `level`: relaxed (5+), normal (3+), strict (2+).
public func scamCheck(title: String, desc: String, company: String, pay: String, category: String, level: String = "normal") -> String {
    let r = scamScore(title: title, desc: desc, company: company, pay: pay, category: category)
    let limit = level == "relaxed" ? 5 : level == "strict" ? 2 : 3
    return r.score >= limit ? r.why.joined(separator: ", ") : ""
}

/// Made-up ranges like "$75,000–$950,000/yr".
public func unrealisticPay(_ pay: String) -> Bool {
    guard let g = reMoneyRange.groups(pay), !g[4].isEmpty else { return false }
    let lo = toNum(g[1], g[2], g[3]), hi = toNum(g[4], g[5], g[6])
    if lo <= 0 || hi <= lo { return false }
    return hi / lo > 4 || hi > 600_000
}

// MARK: - Titles

private let reTitleJunk = Rx(#"(?i)^\s*(job posting title|job title|position title|title)\s*[:\-–]*\s*"#)
private let reTitleDash = Rx(#"\s*-{2,}\s*"#)
private let reTitleOnly = Rx(#"(?i)([A-Za-z ,/&]+?)\s+(only|residents( only)?)\b"#)
private let reLocUSCodes = Rx(#"\bUS-([A-Z]{2})\b"#)
private let reTitleSeg = Rx(#"\s*(?:-|–|—|\||\(|\)|,|:|/)\s*"#)

/// Removes hiring-system clutter like "Job Posting Title" and "---".
public func cleanTitle(_ t: String) -> String {
    var t = reTitleJunk.replace(t.trimmed, with: "")
    t = reTitleDash.replace(t, with: " – ")
    t = t.trimmingCharacters(in: CharacterSet(charactersIn: "–- ")).trimmed
    if t.lowercased().hasPrefix("remote – ") { t = String(t.dropFirst("remote – ".count)) + " (Remote)" }
    return t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

/// Regions named in job titles and the states each covers. A sales territory named after one usually means living there.
private let titleRegions: [(re: Rx, states: String)] = [
    (Rx(#"(?i)\b(southeast(ern)?|south east|southern|the south)\b"#), "AL AR FL GA KY LA MS NC SC TN VA WV"),
    (Rx(#"(?i)\b(east coast|eastern)\b"#), "ME NH VT MA RI CT NY NJ PA DE MD DC VA NC SC GA FL WV"),
    (Rx(#"(?i)\b(mid[- ]?atlantic|dmv area)\b"#), "NY NJ PA DE MD DC VA WV"),
    (Rx(#"(?i)\b(new england)\b"#), "CT ME MA NH RI VT"),
    (Rx(#"(?i)\b(northeast(ern)?|north east)\b"#), "CT ME MA NH RI VT NY NJ PA"),
    (Rx(#"(?i)\b(tri[- ]?state|new york metro)\b"#), "NY NJ CT"),
    (Rx(#"(?i)\b(midwest(ern)?|great lakes|upper midwest|north central|great plains)\b"#), "IL IN IA KS MI MN MO NE ND OH SD WI"),
    (Rx(#"(?i)\b(southwest(ern)?)\b"#), "AZ NM TX OK NV"),
    (Rx(#"(?i)\b(south central)\b"#), "TX OK AR LA"),
    (Rx(#"(?i)\b(pacific northwest|pnw|northwest)\b"#), "WA OR ID"),
    (Rx(#"(?i)\b(west coast)\b"#), "WA OR CA"),
    (Rx(#"(?i)\b(bay area|socal|norcal)\b"#), "CA"),
    (Rx(#"(?i)\b(mountain west|rocky mountains?)\b"#), "CO UT WY MT ID NV AZ NM"),
]

/// A title that limits the job to places without your state: "… – TX, FL Only", "Account Executive - Florida", "Mid-Atlantic Rep".
func titleEligibleStates(_ title: String) -> Set<String> {
    let all = Set(usStates.map(\.code))
    let regions = titleRegions.filter { $0.re.matches(title) }
    if !regions.isEmpty {
        return Set(regions.flatMap { $0.states.split(separator: " ").map(String.init) }).intersection(all)
    }
    var allowed = all
    for g in reTitleOnly.allGroups(title) {
        let codes = statesIn(g[1])
        if !codes.isEmpty { allowed.formIntersection(codes) }
    }
    let segments = reTitleSeg.split(title).map { $0.trimmed }
    let mentioned = segments.reduce(into: Set<String>()) { $0.formUnion(statesIn($1)) }
    let restricted = segments.contains { raw in
        let seg = raw.replacingOccurrences(of: #"(?i)\s+only$"#, with: "", options: .regularExpression).trimmed
        return stateNames[seg.lowercased()] != nil ||
            (seg.count == 2 && stateCodes.contains(seg) && seg != "IT")
    }
    if restricted { allowed.formIntersection(mentioned) }
    return allowed
}

public func titleExcludesHome(_ title: String, state: String = Home.state) -> Bool {
    !titleEligibleStates(title).contains(state)
}

/// "US-Remote | US-AZ | US-AR | …" → "Remote · 24 states (incl. GA)".
public func shortLocation(_ loc: String, state: String = Home.state) -> String {
    var codes = Set<String>()
    for g in reLocUSCodes.allGroups(loc) where stateCodes.contains(g[1]) && g[1] != "US" { codes.insert(g[1]) }
    if codes.count < 4 { return loc }
    var out = "Remote · \(codes.count) states"
    if codes.contains(state) { out += " (incl. \(state))" }
    return out
}


// MARK: - Verified employers

/// Big brands that scammers like to pretend to be. Jobs using these names must link to the brand's own hiring site.
let impersonatedBrands = ["amazon", "apple", "google", "microsoft", "meta", "facebook", "walmart", "target", "costco", "netflix", "disney", "pfizer",
    "unitedhealth", "cvs", "walgreens", "fedex", "ups", "usps", "coca-cola", "pepsico", "nike", "paypal", "chase", "wells fargo", "bank of america",
    "citi", "capital one", "american express", "verizon", "at&t", "t-mobile", "comcast", "humana", "aetna", "cigna", "kaiser", "deloitte", "ibm", "oracle",
    "tesla", "spacex", "airbnb", "uber", "lyft", "doordash", "instacart", "home depot", "lowe's", "best buy", "kroger", "geico", "state farm", "progressive",
    "allstate", "usaa", "american red cross", "salvation army", "unicef", "world health organization", "united nations"]

/// Letters-only lowercase, for comparing a company name with a link.
func squash(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

/// Compare the employer to the domain or hiring tenant, never arbitrary URL text.
public func linkMatchesCompany(_ link: String, _ company: String) -> Bool {
    let words = company.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 3 && !["inc", "llc", "corp", "the", "and", "group", "company", "holdings", "services"].contains($0) }
    guard !words.isEmpty else { return false }
    return employerDestinationMatches(link, name: words.joined())
}

/// A brand name used by a listing that doesn't link to the brand's own hiring site.
public func impersonation(company: String, applyLink: String) -> String? {
    if let employer = knownEmployer(named: company) {
        return employerDestinationMatches(applyLink, name: employer.name) ? nil :
            "claims to be \(company) but the application destination does not match its known website or hiring account"
    }
    let c = company.trimmed.lowercased()
    guard let brand = impersonatedBrands.first(where: { c == $0 || c.hasPrefix($0 + " ") || c.hasPrefix($0 + ",") }) else { return nil }
    return linkMatchesCompany(applyLink, brand) ? nil : "claims to be \(company) but doesn't link to its hiring site"
}

/// Where a job came from, in a few words: "Acme's careers site (Greenhouse)", "Found on Remotive → Acme's site", "Found on Remotive".
public func jobSourceText(_ j: Job) -> String {
    if readers[j.source] != nil { return "Hiring page listed for \(j.company) (\(j.source))" }
    let board = j.source.isEmpty ? "a job board" : j.source
    if !j.followUrl.isEmpty && j.followUrl != j.url {
        let via = j.applyVia.isEmpty || j.applyVia == j.source ? "application page" : "application page (\(j.applyVia))"
        return "Found on \(board) → \(via)"
    }
    return "Found on \(board)"
}

/// A badge requires a known employer's own domain. Hosting a job on a
/// recognized hiring service or using a matching tenant name does not prove ownership.
public func verification(_ j: Job) -> String? {
    guard j.scamPts == 0,
          officialEmployerDestination(j.applyURL, company: j.company) else { return nil }
    return "Application link matches \(j.company)'s known website. Confirm the vacancy there before sharing information."
}
