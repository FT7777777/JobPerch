import Foundation

// MARK: - Check a job someone sent you
//
// Scams mostly arrive outside job lists: a text, an email, a LinkedIn or WhatsApp message, a post.
// checkJob reads whatever the person pastes and says how worried to be, and why, in plain words.

/// Big employers scammers pretend to recruit for, and the only websites their real jobs are on.
/// `tokens` are squashed (letters and digits only) names to look for in links and email addresses.
struct OfficialEmployer: Sendable {
    let name: String
    let tokens: [String]
    let domains: [String]
    /// Whether a site merely containing the name ("delta…", "target…") counts as pretending. Off for common words.
    var lookalike = true
}

let officialEmployers: [OfficialEmployer] = [
    // Call centers and staffing firms: the employers remote customer service seekers hear from most, so the ones scammers copy most.
    .init(name: "Concentrix", tokens: ["concentrix"], domains: ["concentrix.com"]),
    .init(name: "TTEC", tokens: ["ttec"], domains: ["ttec.com", "ttecjobs.com"]),
    .init(name: "Alorica", tokens: ["alorica"], domains: ["alorica.com"]),
    .init(name: "Foundever (Sitel)", tokens: ["foundever", "sitel"], domains: ["foundever.com", "sitel.com"]),
    .init(name: "Teleperformance", tokens: ["teleperformance"], domains: ["teleperformance.com", "tp.com"]),
    .init(name: "Conduent", tokens: ["conduent"], domains: ["conduent.com"]),
    .init(name: "TaskUs", tokens: ["taskus"], domains: ["taskus.com"]),
    .init(name: "Robert Half", tokens: ["roberthalf"], domains: ["roberthalf.com"]),
    .init(name: "Kelly Services", tokens: ["kellyservices"], domains: ["kellyservices.com"]),
    .init(name: "Adecco", tokens: ["adecco"], domains: ["adecco.com", "adeccousa.com"]),
    .init(name: "Randstad", tokens: ["randstad"], domains: ["randstad.com", "randstadusa.com"]),
    .init(name: "ManpowerGroup", tokens: ["manpower"], domains: ["manpowergroup.com", "manpower.com", "manpowergroupusa.com"]),
    .init(name: "Insight Global", tokens: ["insightglobal"], domains: ["insightglobal.com"]),
    .init(name: "TEKsystems", tokens: ["teksystems"], domains: ["teksystems.com"]),
    .init(name: "Appen", tokens: ["appen"], domains: ["appen.com"]),
    .init(name: "TELUS Digital", tokens: ["telus"], domains: ["telus.com", "telusinternational.com", "telusdigital.com"]),
    // Health insurers and big brands.
    .init(name: "UnitedHealth Group (Optum)", tokens: ["unitedhealth", "optum"], domains: ["unitedhealthgroup.com", "optum.com", "uhc.com"]),
    .init(name: "CVS Health (Aetna)", tokens: ["cvshealth", "aetna"], domains: ["cvshealth.com", "cvs.com", "aetna.com"]),
    .init(name: "Humana", tokens: ["humana"], domains: ["humana.com"]),
    .init(name: "Cigna", tokens: ["cigna"], domains: ["thecignagroup.com", "cigna.com", "evernorth.com"]),
    .init(name: "Elevance Health (Anthem)", tokens: ["elevance", "anthem"], domains: ["elevancehealth.com", "anthem.com"]),
    .init(name: "Amazon", tokens: ["amazon"], domains: ["amazon.jobs", "amazon.com"]),
    .init(name: "Apple", tokens: ["apple"], domains: ["apple.com"], lookalike: false),
    .init(name: "Google", tokens: ["google"], domains: ["google.com"]),
    .init(name: "Microsoft", tokens: ["microsoft"], domains: ["microsoft.com"]),
    .init(name: "Walmart", tokens: ["walmart"], domains: ["walmart.com"]),
    .init(name: "Target", tokens: ["target"], domains: ["target.com"], lookalike: false),
    .init(name: "Costco", tokens: ["costco"], domains: ["costco.com"]),
    .init(name: "Home Depot", tokens: ["homedepot"], domains: ["homedepot.com"]),
    .init(name: "Delta Air Lines", tokens: ["delta"], domains: ["delta.com"], lookalike: false),
    .init(name: "Coca-Cola", tokens: ["cocacola"], domains: ["coca-colacompany.com"]),
    .init(name: "FedEx", tokens: ["fedex"], domains: ["fedex.com"]),
    .init(name: "UPS", tokens: ["ups"], domains: ["ups.com", "jobs-ups.com"]),
    .init(name: "USPS", tokens: ["usps"], domains: ["usps.com"]),
    .init(name: "Netflix", tokens: ["netflix"], domains: ["netflix.com", "netflix.net"]),
    .init(name: "Disney", tokens: ["disney"], domains: ["disney.com", "disneycareers.com"], lookalike: false),
    .init(name: "PayPal", tokens: ["paypal"], domains: ["paypal.com"]),
    .init(name: "Chase (JPMorgan)", tokens: ["chase", "jpmorgan"], domains: ["jpmorganchase.com", "jpmorgan.com", "chase.com"], lookalike: false),
    .init(name: "Wells Fargo", tokens: ["wellsfargo"], domains: ["wellsfargo.com", "wellsfargojobs.com"]),
    .init(name: "Bank of America", tokens: ["bankofamerica"], domains: ["bankofamerica.com"]),
    .init(name: "Capital One", tokens: ["capitalone"], domains: ["capitalone.com", "capitalonecareers.com"]),
    .init(name: "Verizon", tokens: ["verizon"], domains: ["verizon.com"]),
    .init(name: "AT&T", tokens: ["att"], domains: ["att.com", "att.jobs"]),
    .init(name: "T-Mobile", tokens: ["tmobile"], domains: ["t-mobile.com"]),
    .init(name: "Comcast (Xfinity)", tokens: ["comcast", "xfinity"], domains: ["comcast.com", "comcastcorp.com", "xfinity.com"]),
    .init(name: "GEICO", tokens: ["geico"], domains: ["geico.com"]),
    .init(name: "State Farm", tokens: ["statefarm"], domains: ["statefarm.com"]),
    .init(name: "Allstate", tokens: ["allstate"], domains: ["allstate.com", "allstate.jobs"]),
    .init(name: "USAA", tokens: ["usaa"], domains: ["usaa.com"]),
]

/// Hiring systems employers use for their own job sites. A link here is fine when it carries the employer's name.
private let hiringSystemHosts = ["myworkdayjobs.com", "myworkdaysite.com", "icims.com", "greenhouse.io", "lever.co", "smartrecruiters.com",
    "ashbyhq.com", "jobvite.com", "taleo.net", "oraclecloud.com", "successfactors.com", "successfactors.eu", "ultipro.com", "ukg.com",
    "eightfold.ai", "phenompeople.com", "paylocity.com", "paycomonline.net", "adp.com", "bamboohr.com", "breezy.hr", "recruitee.com",
    "workable.com", "jazzhr.com", "applytojob.com", "dayforcehcm.com", "avature.net", "brassring.com", "csod.com", "rippling.com"]

private let reURL = Rx(#"(?i)\b((?:https?://|www\.)[^\s<>"')\]]+|[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:com|net|org|jobs|work|co|io|ai|us|info|site|online|xyz|top|biz|me|ly|gle)/[^\s<>"')\]]*)"#)
private let reEmail = Rx(#"(?i)\b[a-z0-9._%+-]+@([a-z0-9-]+(?:\.[a-z0-9-]+)+)\b"#)
private let reHiringWord = Rx(#"(?i)(career|job|hire|hiring|recruit|apply|talent|staff|hr|onboard|work|employ)"#)
private let personalMail = ["gmail.com", "yahoo.com", "outlook.com", "hotmail.com", "aol.com", "icloud.com", "proton.me", "protonmail.com", "live.com", "msn.com", "ymail.com", "mail.com", "gmx.com"]

/// Signs that only show up in messages people receive (texts, DMs, emails), not in job listings.
private let messageSignals: [(re: Rx, weight: Int, why: String)] = [
    (Rx(#"(?i)((your|my) (resume|cv|profile|information) (was|has been|is|were) (found|recommended|selected|shortlisted|forwarded|referred|passed)|(we|i) (found|saw|came across|got|obtained) your (resume|cv|profile|number|contact)|recommended (you|your (resume|profile)) (to|for) (us|me|this))"#), 2, "they contacted you out of the blue (real recruiters rarely text strangers)"),
    (Rx(#"(?i)\b(whatsapp|telegram|signal app|wickr|kik)\b"#), 2, "moves the conversation to WhatsApp, Telegram or a similar app"),
    (Rx(#"(?i)\$\s?\d{2,4}\s?(-|–|to)\s?\$?\s?\d{2,4}\s?(per|a|/|each)\s?day|\$\s?\d{3,4}\s?(per|a|/|each)\s?day|(daily|per day) (pay|income|salary|earnings|wage)s? (of |is |are )?(up to )?\$\s?\d{3}"#), 2, "pay is quoted per day (a text-scam favorite)"),
    (Rx(#"(?i)\b(([1-3]|one|two|three)\s?((-|–|to)\s?[1-4])?\s?(hours?|hrs?)|\d{1,2}\s?(minutes?|mins?))\s?(a|per|each|/)\s?day\b"#), 1, "promises very short hours"),
    (Rx(#"(?i)(keep (this|it|our conversation) (confidential|private|secret|between us)|do(n'?t| not) (tell|inform|mention (this|it) to) (your bank|the bank|anyone))"#), 3, "asks you to keep it secret"),
    (Rx(#"(?i)(you('ve| have) been (selected|hired|approved|chosen) (for|as)|congratulations[^.!]{0,40}(selected|hired|approved|chosen)|offer letter[^.]{0,40}(no interview|without (an )?interview))"#), 1, "a job offer that seems to skip the interview"),
    (Rx(#"(?i)(only (need|requires?) (a )?(smart ?phone|phone|cell ?phone)|work (from|on) your (phone|smartphone) (anytime|anywhere))"#), 1, "all you need is a phone"),
]

/// What checkJob found.
public struct JobCheckResult: Sendable, Equatable {
    public enum Verdict: Sendable, Equatable { case empty, clear, caution, danger }
    public var verdict: Verdict = .empty
    public var score = 0
    /// Warning signs, worst first.
    public var redFlags: [String] = []
    /// Reassuring things (never proof on their own).
    public var goodSigns: [String] = []
    /// A big employer the message claims to be from, and where its real jobs live.
    public var claimedEmployer: String?
    public var officialSites: [String] = []
    /// Pay found in the text, like "$18–$21/hr".
    public var pay = ""
    /// Links found in the text or typed in.
    public var links: [String] = []

    public init() {}
}

private func host(of link: String) -> String? {
    var s = link.trimmed
    if !s.lowercased().hasPrefix("http") { s = "https://" + s }
    guard var h = URL(string: s)?.host?.lowercased(), !h.isEmpty else { return nil }
    if h.hasPrefix("www.") { h = String(h.dropFirst(4)) }
    return h
}

private func onDomain(_ h: String, _ domains: [String]) -> Bool {
    domains.contains { h == $0 || h.hasSuffix("." + $0) }
}

// A job title, redirect query or arbitrary path cannot identify an employer.
// Only compare the tenant position for hiring systems whose URL shape we know.
private func tenantMatches(_ url: URL, _ host: String, _ tokens: [String]) -> Bool {
    let pathHosts = ["boards.greenhouse.io", "job-boards.greenhouse.io", "boards.eu.greenhouse.io",
                     "job-boards.eu.greenhouse.io", "jobs.lever.co", "jobs.eu.lever.co",
                     "jobs.ashbyhq.com", "jobs.smartrecruiters.com", "apply.workable.com", "jobs.jobvite.com"]
    if pathHosts.contains(host), let first = url.path.split(separator: "/").first {
        return tokens.contains(squash(String(first)))
    }
    if onDomain(host, ["myworkdayjobs.com", "icims.com", "bamboohr.com", "recruitee.com", "breezy.hr"]),
       let first = host.split(separator: ".").first {
        return tokens.contains(squash(String(first)))
    }
    return false
}

/// A known employer's own HTTPS domain is stronger evidence than a tenant name.
/// This checks the destination, not whether a particular vacancy is still open.
func officialEmployerDestination(_ link: String, company: String) -> Bool {
    guard let u = URL(string: link), u.scheme?.lowercased() == "https",
          u.user == nil, u.password == nil, u.port == nil || u.port == 443,
          let h = u.host?.lowercased() else { return false }
    let name = squash(company)
    guard !name.isEmpty else { return false }
    return officialEmployers.contains { employer in
        (squash(employer.name) == name || employer.tokens.contains(name)) && onDomain(h, employer.domains)
    }
}

private let concealedDestinationHosts = ["bit.ly", "tinyurl.com", "t.co", "shorturl.at",
    "cutt.ly", "rb.gy", "is.gd", "buff.ly", "ow.ly"]

/// These hosts do not establish a public employer application destination.
/// This is a conservative URL check, not a DNS lookup or a guarantee of authenticity.
func applicationHostWarning(_ url: URL) -> String? {
    guard let raw = url.host?.lowercased() else { return nil }
    let h = raw.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    if onDomain(h, concealedDestinationHosts) {
        return "the shortened link hides the employer's application destination"
    }
    if !h.contains(".") || h.contains(":") ||
        onDomain(h, ["localhost", "local", "internal", "home.arpa"]) ||
        (h.split(separator: ".").last.map { $0.allSatisfy { $0.isNumber } } ?? false) {
        return "application link uses an IP address or non-public hostname"
    }
    if onDomain(h, ["forms.gle", "jotform.com", "t.me", "wa.me", "chat.whatsapp.com", "linktr.ee"]) ||
        (h == "docs.google.com" && (url.path == "/forms" || url.path.hasPrefix("/forms/"))) {
        return "application link leads to a form, chat or link aggregator rather than a hiring site"
    }
    return nil
}

/// Match known employer names and legal suffixes without matching unrelated prefixes.
func knownEmployer(named company: String) -> OfficialEmployer? {
    func key(_ value: String) -> String {
        var words = value.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let suffixes = Set(["inc", "incorporated", "llc", "ltd", "limited", "corp", "corporation"])
        while let last = words.last, suffixes.contains(last) { words.removeLast() }
        return words.joined()
    }
    let candidate = key(company)
    guard !candidate.isEmpty else { return nil }
    return officialEmployers.first { employer in
        let primaryName = String(employer.name.split(separator: "(").first ?? Substring(employer.name))
        return key(employer.name) == candidate || key(primaryName) == candidate ||
            employer.tokens.contains(candidate)
    }
}

func employerDestinationMatches(_ link: String, name: String) -> Bool {
    guard let u = URL(string: link), u.scheme?.lowercased() == "https",
          u.user == nil, u.password == nil, let h = u.host?.lowercased() else { return false }
    let key = squash(name)
    guard key.count >= 3 else { return false }
    if let e = knownEmployer(named: name) {
        return onDomain(h, e.domains) || tenantMatches(u, h, e.tokens)
    }
    if onDomain(h, hiringSystemHosts) { return tenantMatches(u, h, [key]) }
    let labels = h.split(separator: ".")
    guard labels.count >= 2 else { return false }
    // Conservative name hint for unknown companies, never proof of ownership.
    return squash(String(labels[labels.count - 2])) == key
}

/// Does a link host or email domain carry one of these name tokens? Short tokens (att, ups, …) must be a whole part of the host.
private func hostHasToken(_ h: String, _ tokens: [String]) -> Bool {
    let parts = h.split(whereSeparator: { $0 == "." || $0 == "-" }).map { squash(String($0)) }
    let flat = squash(h)
    return tokens.contains { t in t.count <= 4 ? parts.contains(t) : flat.contains(t) }
}

/// "a recruiter from Concentrix", "Amazon is hiring": one pattern per employer, built once. The name itself must be capitalized as written,
/// and product names ("Microsoft Office", "Amazon Prime") don't count.
private let claimPatterns: [(OfficialEmployer, Rx)] = officialEmployers.map { e in
    let names = ([e.name] + e.name.components(separatedBy: CharacterSet(charactersIn: "()")).map(\.trimmed))
        .filter { $0.count >= 3 }.map { NSRegularExpression.escapedPattern(for: $0) }
    let alt = "(?-i:" + Set(names).sorted { $0.count > $1.count }.joined(separator: "|") + ")"
    let notProduct = #"(?!\s+(Office|Excel|Word|Teams|365|Outlook|Prime|Web Services|AWS|Sheets|Docs|Workspace|Meet|Chat|Drive|Pay|Store|Gift|Music|TV|Ads|Azure|Alexa|Fresh|Marketplace|Mechanical Turk))"#
    return (e, Rx(#"(?i)(\b(from|at|representing|behalf of|join|joining|work for|working for|hiring for|recruiter (at|for|with)|recruiting (for|with)|hr (at|for))\s+(the\s+)?"# + alt + #"\b"# + notProduct + #"|\b"# + alt + #"('s)?\s+(is (now )?hiring|hr\b|human resources|recruit|talent|hiring (team|manager|department)|careers?\b|remote (job|position|role)s?))"#))
}

/// The big employer a message says it's from: the company typed in, or a claim in the text.
private func claimedEmployer(company: String, text: String) -> OfficialEmployer? {
    // When the person typed who it's from, that's the claim; the text isn't searched ("Delta Dental" isn't Delta Air Lines).
    let c = squash(company)
    if !c.isEmpty {
        return officialEmployers.first { e in
            squash(e.name) == c || e.tokens.contains { c == $0 || (e.lookalike && c.hasPrefix($0)) }
        }
    }
    return claimPatterns.first { $0.1.matches(text) }?.0
}

/// Reads a pasted job post, recruiter text or email (plus an optional link and company) and says how likely it is to be a scam.
public func checkJob(text rawText: String, link: String = "", company: String = "") -> JobCheckResult {
    var r = JobCheckResult()
    let text = rawText.trimmed
    let company = company.trimmed
    let typedLink = link.trimmed
    if text.isEmpty && typedLink.isEmpty && company.isEmpty { return r }

    var flags: [(w: Int, why: String)] = []
    func flag(_ w: Int, _ why: String) { if !flags.contains(where: { $0.why == why }) { flags.append((w, why)) } }

    // Links: the one typed in, then any in the text.
    var links: [String] = []
    for found in [typedLink] + reURL.all(text) where !found.isEmpty {
        var l = found.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?"))
        if !l.lowercased().hasPrefix("http") { l = "https://" + l }
        if host(of: l) != nil, !links.contains(l) { links.append(l) }
    }
    r.links = links

    // Everything the job-list scam filter knows, run over the whole message.
    let firstLine = text.split(separator: "\n").first.map { String($0).trimmed } ?? ""
    let title = firstLine.count <= 90 ? firstLine : ""
    let pay = parsePay(text)
    r.pay = pay
    let all = text + "\n" + links.joined(separator: "\n")
    let s = scamScore(title: title, desc: all, company: company.isEmpty ? "Unknown employer" : company, pay: pay, category: categorize(title) ?? "")
    for why in s.why where why != "pay in the job title" {
        flag(why.contains("unrealistic") || why.contains("made-up") ? 2 : 3, why)
    }
    // scamScore's weights are the real ones; make our total match them.
    var total = s.score - (s.why.contains("pay in the job title") ? 1 : 0)
    var counted = Set(s.why)
    for m in messageSignals where m.re.matches(all) {
        // Don't count chat apps twice when the interview-by-chat sign already did.
        if m.why.hasPrefix("moves the conversation") && (counted.contains("interviews over chat apps") || counted.contains("asks you to text a number")) { continue }
        flag(m.weight, m.why); total += m.weight; counted.insert(m.why)
    }

    // Who they say they are, and whether the links and emails back it up.
    let emp = claimedEmployer(company: company, text: text)
    if let e = emp {
        r.claimedEmployer = e.name
        r.officialSites = e.domains
    }
    var linkOK = false
    for l in links {
        guard let h = host(of: l) else { continue }
        guard let destination = URL(string: l), destination.user == nil, destination.password == nil else {
            flag(3, "the link hides its destination behind an @ sign. Actual host: \(h)"); total += 3
            continue
        }
        if destination.scheme?.lowercased() != "https" {
            flag(1, "the link to \(h) does not use HTTPS"); total += 1
            continue
        }
        if let warning = applicationHostWarning(destination) {
            flag(1, warning + ". Find the vacancy on the employer's careers page"); total += 1
            continue
        }
        if let port = destination.port, port != 443 {
            flag(1, "the application link uses an unusual network port"); total += 1
            continue
        }
        let onHiringSystem = onDomain(h, hiringSystemHosts)
        if let e = emp {
            if onDomain(h, e.domains) { linkOK = true; r.goodSigns.append("The link is on \(e.name)'s real website (\(h))"); continue }
            if onHiringSystem && tenantMatches(destination, h, e.tokens) { linkOK = true; r.goodSigns.append("The hiring page name matches \(e.name) (\(h)). Account ownership has not been verified"); continue }
            if !onHiringSystem && isJobBoard(l) { r.goodSigns.append("The link is a job board listing (\(h)), so apply through \(e.name)'s own site to be sure"); continue }
            flag(3, "says it's from \(e.name), but the link goes to \(h), not \(e.domains[0])"); total += 3
            continue
        }
        // Lookalike sites: "amazon-careers-hiring.com" for a job no one said was from Amazon.
        if let look = officialEmployers.first(where: { $0.lookalike && hostHasToken(h, $0.tokens) }), !onDomain(h, look.domains), !onHiringSystem, reHiringWord.matches(h) {
            flag(3, "\(h) looks like \(look.name)'s site but isn't (theirs is \(look.domains[0]))"); total += 3
            continue
        }
        if onHiringSystem { linkOK = true; r.goodSigns.append("The site hosts job applications (\(h)). Confirm the employer separately"); continue }
        if isJobBoard(l) { r.goodSigns.append("The link is a job board listing (\(h))"); continue }
        if !company.isEmpty {
            if linkMatchesCompany(l, company) { linkOK = true; r.goodSigns.append("The link is on a site named after \(company) (\(h))") }
            else { flag(1, "the link (\(h)) doesn't carry \(company)'s name"); total += 1 }
        }
    }

    // Emails: a big employer writes from its own domain, never Gmail.
    for g in reEmail.allGroups(text) {
        let d = g[1].lowercased()
        if let e = emp, !onDomain(d, e.domains), !personalMail.contains(d) {
            flag(3, "the email \(g[0].lowercased()) isn't a \(e.name) address"); total += 3
        } else if emp == nil, let look = officialEmployers.first(where: { $0.lookalike && hostHasToken(d, $0.tokens) }), !onDomain(d, look.domains), !personalMail.contains(d), reHiringWord.matches(d) {
            flag(3, "the email \(g[0].lowercased()) pretends to be from \(look.name)"); total += 3
        } else if let e = emp, onDomain(d, e.domains) {
            r.goodSigns.append("The email address is on \(e.name)'s own domain (\(d)), though these can be faked, so reply through their website")
        }
    }
    if let e = emp, links.isEmpty {
        r.goodSigns.append("No link to check. Look the job up yourself on \(e.domains[0]) before replying")
    }

    // Reassuring facts about the job itself.
    if !pay.isEmpty && !s.why.contains(where: { $0.contains("unrealistic") || $0.contains("made-up") }) && !counted.contains("pay is quoted per day (a text-scam favorite)") {
        r.goodSigns.append("The pay (\(pay)) did not trigger a pay warning. This does not verify the offer")
    }
    if linkOK && total == 0 { r.goodSigns.append("No supported warning patterns were detected in the text supplied. This does not confirm the employer or offer") }

    r.score = total
    r.redFlags = flags.sorted { $0.w > $1.w }.map { String($0.why.prefix(1)).uppercased() + String($0.why.dropFirst()) }
    r.verdict = total >= 3 ? .danger : total >= 1 ? .caution : .clear
    return r
}

// MARK: - Reading a job's page

private let reNoise = Rx(#"(?is)<(script|style|noscript|svg|nav|header|footer|form|iframe)\b[^>]*>.*?</\1\s*>"#)

/// The words of a job page, for checking it: the posting's own description when the page has one (most careers
/// sites do), otherwise the page's visible text. nil when the page can't be read or has almost no text
/// (sites that draw everything with scripts).
/// Page checks use a separate, nonpersistent GET session and reject obviously
/// unsafe destinations, including redirect targets. This is not DNS verification.
func checkedJobPageAddress(_ text: String) -> URL? {
    guard let address = parsedApplicationBrowserAddress(text), unsafeApplicationLink(address.absoluteString) == nil else { return nil }
    return address
}

private final class JobCheckRedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        guard request.httpMethod == "GET", let address = request.url,
              checkedJobPageAddress(address.absoluteString) != nil else { completionHandler(nil); return }
        completionHandler(request)
    }
}

public func readJobPage(_ url: String) async -> String? {
    guard let address = checkedJobPageAddress(url) else { return nil }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpShouldSetCookies = false
    configuration.httpCookieStorage = nil
    configuration.urlCredentialStorage = nil
    configuration.urlCache = nil
    configuration.timeoutIntervalForRequest = 12
    configuration.timeoutIntervalForResource = 20
    let session = URLSession(configuration: configuration, delegate: JobCheckRedirectGuard(), delegateQueue: nil)
    defer { session.finishTasksAndInvalidate() }
    var request = URLRequest(url: address)
    request.setValue(Net.userAgent, forHTTPHeaderField: "User-Agent")
    request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
    guard let (data, response) = try? await session.data(for: request),
          let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let final = http.url, checkedJobPageAddress(final.absoluteString) != nil,
          data.count <= 12 * 1024 * 1024 else { return nil }
    let page = String(decoding: data, as: UTF8.self)
    if let p = jobPostings(in: page).first {
        let parts = [stripHTML(p["title"].string), stripHTML(p["hiringOrganization"]["name"].string), stripHTML(unescapeHTML(p["description"].string))]
        let t = parts.filter { !$0.isEmpty }.joined(separator: "\n")
        if t.count >= 80 { return t.prefixChars(20_000) }
    }
    let t = stripHTML(reNoise.replace(page, with: " "))
    return t.count >= 200 ? t.prefixChars(20_000) : nil
}
