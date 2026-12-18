import Foundation

// MARK: - States

let stateNames: [String: String] = [
    "alabama": "AL", "alaska": "AK", "arizona": "AZ", "arkansas": "AR", "california": "CA", "colorado": "CO", "connecticut": "CT",
    "delaware": "DE", "florida": "FL", "georgia": "GA", "hawaii": "HI", "idaho": "ID", "illinois": "IL", "indiana": "IN", "iowa": "IA",
    "kansas": "KS", "kentucky": "KY", "louisiana": "LA", "maine": "ME", "maryland": "MD", "massachusetts": "MA", "michigan": "MI",
    "minnesota": "MN", "mississippi": "MS", "missouri": "MO", "montana": "MT", "nebraska": "NE", "nevada": "NV", "new hampshire": "NH",
    "new jersey": "NJ", "new mexico": "NM", "new york": "NY", "north carolina": "NC", "north dakota": "ND", "ohio": "OH", "oklahoma": "OK",
    "oregon": "OR", "pennsylvania": "PA", "rhode island": "RI", "south carolina": "SC", "south dakota": "SD", "tennessee": "TN", "texas": "TX",
    "utah": "UT", "vermont": "VT", "virginia": "VA", "washington": "WA", "west virginia": "WV", "wisconsin": "WI", "wyoming": "WY",
    "district of columbia": "DC", "puerto rico": "PR",
]
let stateCodes: Set<String> = Set(stateNames.values)
private let stateRes: [(String, Rx)] = stateNames.keys.map { ($0, Rx("\\b" + $0 + "\\b")) }

/// The 50 states plus DC, sorted by name, for pickers.
public let usStates: [(code: String, name: String)] = stateNames
    .filter { $0.value != "PR" }
    .map { (code: $0.value, name: $0.key.capitalized) }
    .sorted { $0.name < $1.name }

let reRemote = Rx(#"(?i)\b(remote|virtual|work[- ]from[- ]home|wfh|telecommut|telework|anywhere in the (us|u\.s\.|united states)|home[- ]based|work at home)"#)
let reHybrid = Rx(#"(?i)\bhybrid\b|\bon[- ]?site\b|\bin[- ]office\b"#)
let reForeign = Rx(#"(?i)\b(canada|(?<!new )mexico|india|philippines|united kingdom|\buk\b|ireland|germany|poland|brazil|colombia|costa rica|argentina|south africa|australia|singapore|japan|china|spain|portugal|netherlands|france|romania|egypt|kenya|nigeria|jamaica|honduras|guatemala|el salvador|dominican|latam|emea|apac|europe)\b"#)
let reUS = Rx(#"(?i)\b(united states|usa|u\.s\.a?\.?|\bus\b|nationwide|anywhere in the (us|u\.s\.|united states))"#)
/// Canadian provinces and big foreign cities that show up in locations without the country name.
let reForeignPlace = Rx(#"(?i)\b(ontario|british columbia|alberta|qu[eé]bec|manitoba|saskatchewan|nova scotia|new brunswick|newfoundland|prince edward island|yukon|nunavut|northwest territories|toronto|vancouver|montr[eé]al|calgary|ottawa|edmonton|winnipeg|halifax|mississauga|brampton|hamilton, on|kitchener|waterloo, on|victoria, bc|surrey, bc|burnaby|mexico city|ciudad de m[eé]xico|guadalajara|monterrey|tijuana|bogot[aá]|medell[ií]n|manila|cebu|makati|quezon city|bangalore|bengaluru|hyderabad|pune|chennai|mumbai|noida|gurgaon|gurugram|london, uk|dublin|berlin|warsaw|krak[oó]w|lisbon|madrid|barcelona|s[aã]o paulo|buenos aires|lima, peru|santiago, chile|cairo|nairobi|lagos|johannesburg|cape town)\b|(?-i:,\s*(ON|BC|AB|QC|MB|SK|NS|NB|NL|PE)\b(?![\w-]))|\bcanadian\b"#)
/// Descriptions that say only people in another country can apply.
let reForeignOnlyDesc = Rx(#"(?i)((must|required to|need to|should) (currently )?(reside|live|be located|be based|be a resident) (in|within) (canada|mexico|the uk|the united kingdom|india|the philippines|latin america|europe|the eu|colombia|brazil|argentina)|(canadian|mexican|uk|indian|filipino|philippine|eu) (residents?|citizens?|applicants?|candidates?) (only|are eligible)|eligible to work in (canada|mexico|the uk|the united kingdom|india|the philippines)|(open|available) (only )?to (candidates|applicants|residents|people) (in|from|across|based in|located in) (canada|mexico|the uk|india|the philippines|latin america|europe|latam)|(anywhere|based|located|residing|living|work(ing)? remotely) (in|within|across|from) canada\b|remote[- ,(]+canada|canada[- ,(]+remote|this (role|position) is based in (canada|mexico|the uk|india|the philippines))"#, anyOf: ["canad", "mexic", "the uk", "united kingdom", "india", "philippin", "filipino", "latin america", "europe", "the eu", "eu ", "uk ", "colombia", "brazil", "argentina", "latam"])
/// Clear signs US residents can apply.
let reUSOK = Rx(#"(?-i:\bUS\b|\bUSA\b)|(?i)(united states|\bu\.s\.(a\.)?|\busa\b|\bus[- ]based|\bus residents?|in the us\b|anywhere in the us|us or canada|canada or (the )?us|north america)"#)
/// Pay in another currency.
let reForeignPay = Rx(#"(?i)\b(CAD|C\$|CA\$|MXN|INR|PHP|GBP|EUR|BRL|COP|ARS)\b|[£€₹₱]|CA\$"#)

/// True when the posting is only open to people outside the US (from the location, description or pay).
public func foreignOnly(location: String, desc: String, pay: String) -> Bool {
    if !pay.isEmpty && reForeignPay.matches(pay) { return true }
    if reForeignPlace.matches(location) && !reUSOK.matches(location) && statesIn(location).isEmpty { return true }
    let d = head(desc, 6000)
    if reForeignOnlyDesc.matches(d, lower: LowerText(d)) && !reUSOK.matches(d) { return true }
    return false
}
let reStateLimit = Rx(#"(?i)(eligible states|following states|must (reside|live) in|residents? of|approved states|hiring in the following|states? (we|where we) (can )?hire|not able to hire in|cannot hire in)"#, anyOf: ["state", "reside", "live in", "resident", "hiring", "hire"])
private let reNationwide = Rx(#"(?i)(any|all|anywhere in the) (us|u\.s\.|united states|states)|nationwide|us[- ]remote|remote[- ,(]+(us|usa|united states)\b"#)

private let reLocationOnly = Rx(#"(?i)\bonly\b"#)

// State abbreviations can be lowercase in city/state pairs or ISO-style regions.
// Require structured context for lowercase codes so words such as "in", "or" and
// "me" in descriptions are not interpreted as state abbreviations.
private let reStructuredStateCode = Rx(#"(?i)(?:\b(?:US|USA)[-_]\s*([a-z]{2})\b|,\s*([a-z]{2})(?=\s*(?:\d{5}(?:-\d{4})?\b|[,;|/)]|$)))"#)
private let reDistrict = Rx(#"(?i)\bWashington\s*,?\s*D\.?\s*C\.?(?![a-z])"#)


/// US state codes mentioned in a location string.
func statesIn(_ loc: String) -> Set<String> {
    var found = Set<String>()
    let district = reDistrict.matches(loc)
    if district { found.insert("DC") }
    let normalized = reDistrict.replace(loc, with: "District of Columbia")
    let low = normalized.lowercased()
    for (name, re) in stateRes where low.contains(name) {
        var text = low
        if name == "virginia" { text = text.replacingOccurrences(of: "west virginia", with: "") }
        if name == "washington" {
            text = text.replacingOccurrences(of: "washington, d.c", with: "").replacingOccurrences(of: "washington dc", with: "")
        }
        if re.matches(text), let code = stateNames[name] { found.insert(code) }
    }
    // Split on separators so back-to-back codes like "US-FL | US-MI" are all read.
    let seps = CharacterSet(charactersIn: " ,-/()|;:.")
    for tok in normalized.components(separatedBy: seps) where tok.count == 2 && tok == tok.uppercased() && stateCodes.contains(tok) && tok != "US" {
        found.insert(tok)
    }
    for g in reStructuredStateCode.allGroups(normalized) {
        for value in g.dropFirst() {
            let code = value.uppercased()
            if stateCodes.contains(code) { found.insert(code) }
        }
    }
    return found
}

/// A precise location statement, not a generic mention of offices or customers.
private let reLocalDescription = Rx(#"(?i)(?:^|\n\s*|[.!?]\s+)(?:job location|work location|office location|position location)\s*:\s*([^\n.!?;]{1,120})|(?:^|\n\s*|[.!?]\s+)(?:this|the) (?:job|role|position) (?:is|will be) (?:based|located) in\s+([^\n.!?;]{1,120})"#)

/// Find an explicit local job location, preferring the structured location field,
/// then a city/state title suffix, then a dedicated location statement.
func localPostingStates(location: String, title: String, description: String = "") -> Set<String> {
    let located = statesIn(location)
    if !located.isEmpty { return located }
    if reForeign.matches(location) || reForeignPlace.matches(location) { return [] }
    if let suffix = title.range(of: #"(?:[-–—|]\s+|\()\s*[^()|]{1,100},\s*[A-Za-z]{2}\s*\)?\s*$"#, options: .regularExpression) {
        let codes = statesIn(String(title[suffix]))
        if !codes.isEmpty { return codes }
    }
    for groups in reLocalDescription.allGroups(description) {
        for value in groups.dropFirst() where !value.isEmpty {
            // Require a clean city/state address or a bare state. Do not use
            // incidental states in longer prose about customers or travel.
            let candidate = value.trimmed
            if let code = stateNames[candidate.lowercased()] { return [code] }
            if stateCodes.contains(candidate) { return [candidate] }
            if candidate.range(of: #"^[\p{L} .'-]{1,80},\s*(?:[A-Za-z]{2}|[A-Za-z]+(?: [A-Za-z]+){0,3})(?:\s+\d{5}(?:-\d{4})?)?$"#, options: .regularExpression) != nil,
               !reForeign.matches(candidate), !reForeignPlace.matches(candidate) {
                let codes = statesIn(candidate)
                if codes.count == 1 { return codes }
            }
        }
    }
    return []
}

// A nationwide listing can explicitly exclude a small list of states. Those
// names must not be mistaken for an allowlist of the only eligible states.
private let reNationwideException = Rx(#"(?i)\b(?:all\s+(?:50\s+)?(?:US\s+)?states|(?:the\s+)?(?:US|USA|United States)|nationwide|anywhere in the (?:US|United States))\s*[,–—-]?\s*(?:except(?: for)?|excluding|with the exception of)\s*:?\s*"#)

func nationwideExcludedStates(_ text: String) -> Set<String>? {
    guard let r = reNationwideException.firstRange(text) else { return nil }
    let end = text.index(r.upperBound, offsetBy: 400, limitedBy: text.endIndex) ?? text.endIndex
    let tail = String(text[r.upperBound..<end])
    guard let codes = parseEligibilityList(tail), !codes.isEmpty else { return nil }
    return codes
}

/// Whether a job is fully remote and open to someone in your state.
/// Returns the scope ("US-wide", your state's name, or "N states (incl. XX)") or nil.
public func locationCheck(_ location: String, remoteFlag: Bool, workplace: String = "", state: String = Home.state) -> String? {
    let loc = location.trimmed
    let wp = workplace.lowercased()
    if ["hybrid", "onsite", "on-site", "on site"].contains(where: { wp.contains($0) }) { return nil }
    let isRemote = remoteFlag || wp.contains("remote") || reRemote.matches(loc)
    if !isRemote || reHybrid.matches(loc) { return nil }
    if let excluded = nationwideExcludedStates(loc) {
        return excluded.contains(state) ? nil : "US remote with state exceptions (incl. \(state))"
    }
    let st = statesIn(loc)
    if !st.isEmpty {
        let h = state
        if st.contains(h) { return st.count == 1 ? Home.nameOf(h) : "\(st.count) states (incl. \(h))" }
        // A list of several states without yours means you can't apply, even with a generic "US-Remote" tag.
        if st.count >= 2 || reLocationOnly.matches(loc) { return nil }
        return reNationwide.matches(loc) ? "US-wide" : nil
    }
    if (reForeign.matches(loc) || reForeignPlace.matches(loc)) && !reUS.matches(loc) { return nil }
    return "US-wide"
}

// Explicit state allowlists in remote job descriptions. A plain mention of a state
// (office headquarters, customers, benefits, etc.) must not restrict eligibility.
private let reStateAllowlist = Rx(#"(?i)\b(?:eligible states|approved states|(?:we are |we're )?hiring (?:only )?in the following states|(?:candidates|applicants|employees) must (?:currently )?(?:reside|live|be based|be located) in(?: one of)? the following states|(?:candidates|applicants) (?:from|in) the following states (?:only|are eligible))\s*:?\s*"#)
private let reStateListItem = Rx(#"(?i)^\s*(?:and\s+|or\s+)?(?:[a-z]{2}|[a-z]+(?:\s+[a-z]+){0,3})\s*$"#)

/// Return an explicit allowlist when the entire introductory list can be parsed
/// as state names/codes. Unclear prose is not treated as a hard restriction.
func explicitEligibleStates(_ desc: String) -> Set<String>? {
    guard let match = reStateAllowlist.firstRange(desc) else { return nil }
    let end = desc.index(match.upperBound, offsetBy: 700, limitedBy: desc.endIndex) ?? desc.endIndex
    let tail = String(desc[match.upperBound..<end])
    return parseEligibilityList(tail)
}

/// Accept a state list on one line or an explicitly formatted bullet list.
/// Do not consume ordinary prose after the list or infer states from it.
private func parseEligibilityList(_ tail: String) -> Set<String>? {
    let cleaned = tail.trimmingCharacters(in: .whitespacesAndNewlines)
    let lines = cleaned.components(separatedBy: .newlines)
    guard let first = lines.first else { return nil }
    let bullet = #"^\s*(?:[-*•▪‣]|\d+[.)])\s+"#
    if first.range(of: bullet, options: .regularExpression) != nil {
        var states = Set<String>()
        for line in lines {
            let trimmed = line.trimmed
            if trimmed.isEmpty { continue }
            guard trimmed.range(of: bullet, options: .regularExpression) != nil else { break }
            let item = trimmed.replacingOccurrences(of: bullet, with: "", options: .regularExpression)
            guard let codes = parseStateList(item.trimmingCharacters(in: CharacterSet(charactersIn: ".;"))) else { return nil }
            states.formUnion(codes)
        }
        return states.isEmpty ? nil : states
    }
    let line = String(first.prefix { !".!?".contains($0) })
    return parseStateList(line)
}

private func parseStateList(_ line: String) -> Set<String>? {
    let normalized = line
        .replacingOccurrences(of: #"(?i)\s+(?:and|or)\s+|\s*[;/|&]\s*"#, with: ",", options: .regularExpression)
        .replacingOccurrences(of: #"(?i)(^|,)\s*(?:and|or)\s+"#, with: "$1", options: .regularExpression)
    let parts = normalized.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    guard !parts.isEmpty else { return nil }
    var result = Set<String>()
    for part in parts {
        guard reStateListItem.matches(part) else { return nil }
        if let code = stateNames[part.lowercased()] {
            result.insert(code)
        } else if part.count == 2, part == part.uppercased(), stateCodes.contains(part) {
            result.insert(part)
        } else { return nil }
    }
    return result.isEmpty ? nil : result
}

/// Evaluate each state with the same location, title and description rules used
/// for a new listing. Store the result before the display location is shortened.
func eligibleRemoteStateCodes(location: String, workplace: String, title: String, description: String) -> [String] {
    let all = allEligibilityStateCodes
    let loc = location.trimmed
    let wp = workplace.lowercased()
    if ["hybrid", "onsite", "on-site", "on site"].contains(where: { wp.contains($0) }) || reHybrid.matches(loc) { return [] }
    if (reForeign.matches(loc) || reForeignPlace.matches(loc)) && !reUS.matches(loc) { return [] }
    let locationStates = statesIn(loc)
    var eligible = all
    if let exceptions = nationwideExcludedStates(loc) {
        eligible.subtract(exceptions)
    } else if !locationStates.isEmpty {
        // An explicit state in a location is a restriction, not an unrestricted
        // US-wide search. A broad "US remote" label does not widen a state list.
        eligible.formIntersection(locationStates)
    }
    if let allowed = explicitEligibleStates(description) { eligible.formIntersection(allowed) }
    eligible.subtract(nationwideExcludedStates(description) ?? [])
    eligible.subtract(hiringExcludedStates(description))
    eligible.formIntersection(titleEligibleStates(title))
    return eligible.sorted()
}

private let allEligibilityStateCodes = Set(usStates.map(\.code))

/// Format the actual overlap with the active state selection.
func eligibilityScope(_ eligible: Set<String>, selected: Set<String>, mode: WorkMode) -> String {
    if mode == .remote && eligible == allEligibilityStateCodes { return "US-wide" }
    let matches = eligible.intersection(selected).sorted()
    if mode != .remote || eligible.count == 1 {
        return matches.map { Home.nameOf($0) }.joined(separator: ", ")
    }
    if eligible.count >= 45 { return "US remote with state exceptions (incl. \(matches.joined(separator: ", ")))" }
    return "\(eligible.count) eligible states (incl. \(matches.joined(separator: ", ")))"
}

/// Match remote listings eligible for the same nationwide area used by the
/// scanner. Prefer stored state coverage over an older display label.
func isNationwideRemote(_ job: Job) -> Bool {
    guard job.workMode == .remote else { return false }
    guard let codes = job.eligibleStateCodes else { return job.scope == "US-wide" }
    return codes.count >= allEligibilityStateCodes.count && Set(codes) == allEligibilityStateCodes
}

/// Restriction filter excludes unknown legacy coverage and nationwide jobs.
func hasRestrictedRemoteCoverage(_ job: Job) -> Bool {
    guard job.workMode == .remote, let codes = job.eligibleStateCodes else { return false }
    let covered = Set(codes).intersection(allEligibilityStateCodes)
    return !covered.isEmpty && covered != allEligibilityStateCodes
}

public func scopeForSearchState(_ job: Job, settings: Settings) -> String {
    guard job.eligibleStateCodes != nil else { return job.scope }
    return matchingSearchScope(job, selected: settings.searchStates) ?? job.scope
}

/// Recheck cached jobs against any selected state. Older records keep their
/// conservative single-state fallbacks until a new search refreshes them.
public func jobMatchesSearchState(_ job: Job, settings: Settings) -> Bool {
    jobMatchesEligibleStates(job, selected: settings.searchStates)
}

func jobMatchesEligibleStates(_ job: Job, selected: Set<String>) -> Bool {
    if let codes = job.eligibleStateCodes {
        return codes.contains(where: selected.contains)
    }
    return selected.contains { state in
        let name = Home.nameOf(state)
        if job.workMode != .remote { return job.scope == name }
        if excludesHomeState(job.snippet, state: state) { return false }
        if nationwideExcludedStates(job.location)?.contains(state) == true || nationwideExcludedStates(job.snippet)?.contains(state) == true { return false }
        if let eligible = explicitEligibleStates(job.snippet), !eligible.contains(state) { return false }
        if job.scope == "US-wide" || job.scope == name { return true }
        if let excluded = nationwideExcludedStates(job.location), !excluded.contains(state), job.scope.hasPrefix("US remote with state exceptions") { return true }
        if job.scope.hasSuffix("(incl. \(state))") { return true }
        return job.scope.isEmpty && locationCheck(job.location, remoteFlag: true, state: state) != nil
    }
}

/// Filter and format in a single pass using the caller's precomputed state selection.
public func matchingSearchScope(_ job: Job, selected: Set<String>) -> String? {
    if let codes = job.eligibleStateCodes {
        guard codes.contains(where: selected.contains) else { return nil }
        return eligibilityScope(Set(codes), selected: selected, mode: job.workMode)
    }
    return jobMatchesEligibleStates(job, selected: selected) ? job.scope : nil
}

// Only reject explicit hiring exclusions, not a general mention of a state.
private let reHiringExclusion = Rx(#"(?i)\b(?:cannot|can not|can't|can’t|unable to|not able to|do not|don't|don’t) (?:currently )?(?:hire|employ) (?:candidates |employees |applicants |residents )?(?:in|from|of) (?:the following states:? )?"#)

func hiringExcludedStates(_ desc: String) -> Set<String> {
    var excluded = Set<String>()
    let lower = desc.lowercased()
    guard lower.contains("hire") || lower.contains("employ") else { return [] }
    let ns = desc as NSString
    for match in reHiringExclusion.re.matches(in: desc, range: NSRange(location: 0, length: ns.length)) {
        guard let r = Range(match.range, in: desc) else { continue }
        let end = desc.index(r.upperBound, offsetBy: 240, limitedBy: desc.endIndex) ?? desc.endIndex
        let tail = desc[r.upperBound..<end]
        var list = String(tail.prefix { !".;!?\n".contains($0) })
        // Don't interpret a later contrast ("but we hire in Georgia") as part of the exclusion.
        if let contrast = list.range(of: #"(?i)\b(?:but|however|although|except that|we hire|we employ)\b"#, options: .regularExpression) {
            list = String(list[..<contrast.lowerBound])
        }
        excluded.formUnion(statesIn(list))
    }
    return excluded
}

public func excludesHomeState(_ desc: String, state: String = Home.state) -> Bool {
    hiringExcludedStates(desc).contains(state)
}

/// A warning when the description limits which states can apply and yours isn't mentioned.
public func stateNote(_ desc: String, state: String = Home.state) -> String {
    guard reStateLimit.hints?.contains(where: LowerText(desc).contains) ?? true, let r = reStateLimit.firstRange(desc) else { return "" }
    let end = desc.index(r.upperBound, offsetBy: 900, limitedBy: desc.endIndex) ?? desc.endIndex
    let window = String(desc[r.lowerBound..<end])
    if statesIn(window).contains(state) { return "" }
    return "Only some states can apply — check that \(Home.nameOf(state)) is eligible"
}

// MARK: - Your state

/// The state whose residents must be able to apply (Georgia by default).
public enum Home {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var code = "GA"
    nonisolated(unsafe) private static var cachedMatcher = Rx(#"(?i)\bgeorgia\b|\bGA\b"#)
    nonisolated(unsafe) private static var cachedNameMatcher = Rx(#"(?i)\bgeorgia\b"#)

    public static func set(_ c: String) {
        var c = c.trimmed.uppercased()
        if !stateCodes.contains(c) || c == "US" { c = "GA" }
        lock.lock(); defer { lock.unlock() }
        code = c
        let name = NSRegularExpression.escapedPattern(for: nameOf(c).lowercased())
        cachedMatcher = Rx("(?i)\\b\(name)\\b|\\b\(c)\\b")
        cachedNameMatcher = Rx("(?i)\\b\(name)\\b")
    }
    public static var state: String { lock.lock(); defer { lock.unlock() }; return code }
    public static var name: String { nameOf(state) }
    static var matcher: Rx { lock.lock(); defer { lock.unlock() }; return cachedMatcher }
    static var nameMatcher: Rx { lock.lock(); defer { lock.unlock() }; return cachedNameMatcher }
    static func nameOf(_ c: String) -> String {
        if c == "DC" { return "District of Columbia" }
        return stateNames.first { $0.value == c }?.key.capitalized ?? c
    }
}

// MARK: - Pay

private let reMoney = Rx(#"(?i)\$\s?(\d{1,3}(?:,\d{3})+|\d+)(\.\d{1,2})?\s?(k)?(?:\s*(?:-|–|—|to|and)\s*(?:usd\s*)?\$?\s?(\d{1,3}(?:,\d{3})+|\d+)(\.\d{1,2})?\s?(k)?)?"#)
private let reHour = Rx(#"(?i)^.{0,40}?(per hour|an hour|/\s?hr|/\s?hour|hourly|\bhr\b|p/h)"#)
private let reYear = Rx(#"(?i)^.{0,40}?(per year|a year|annual|/\s?yr|/\s?year|yearly|salary|per annum)"#)
private let rePayCx = Rx(#"(?i)(pay|salary|compensation|wage|rate|range|earn|hourly|base|starting|\bhr\b)"#)
private let reSalaryBefore = Rx(#"(?i)(salary|annual)"#)
private let reBonusBefore = Rx(#"(?i)(bonus|stipend|reimburse|referral|tuition|allowance|401|match|fee)\W*$"#)

func toNum(_ s: String, _ dec: String, _ k: String) -> Double {
    var f = Double(s.replacingOccurrences(of: ",", with: "") + dec) ?? 0
    if !k.isEmpty { f *= 1000 }
    return f
}

func fmtMoney(_ f: Double, hourly: Bool) -> String {
    if hourly {
        return f == f.rounded(.towardZero) ? "$\(Int(f))" : String(format: "$%.2f", f)
    }
    let nf = NumberFormatter()
    nf.numberStyle = .decimal
    nf.locale = Locale(identifier: "en_US")
    nf.maximumFractionDigits = 0
    return "$" + (nf.string(from: NSNumber(value: Int(f + 0.5))) ?? "\(Int(f))")
}

/// A believable pay figure or range found in text, like "$18–$21/hr", or "".
public func parsePay(_ text: String) -> String {
    let ns = text as NSString
    var best: (s: String, score: Int)?
    for m in reMoney.re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
        func g(_ i: Int) -> String { m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i)) }
        var lo = toNum(g(1), g(2), g(3))
        var hi = 0.0
        if !g(4).isEmpty {
            hi = toNum(g(4), g(5), g(6))
            // A trailing K can apply to both ends, as in $80–100K.
            if g(3).isEmpty && !g(6).isEmpty && lo < 1000 && hi >= 15000 { lo *= 1000 }
            if !g(3).isEmpty && g(6).isEmpty && hi < 1000 { hi *= 1000 }
        }
        let end = m.range.location + m.range.length
        let after = ns.substring(with: NSRange(location: end, length: min(45, ns.length - end)))
        let bStart = max(0, m.range.location - 60)
        let before = ns.substring(with: NSRange(location: bStart, length: m.range.location - bStart))
        var hourly = reHour.matches(after)
        var yearly = reYear.matches(after) || reSalaryBefore.matches(before)
        if !hourly && !yearly {
            if lo >= 8 && lo <= 150 { hourly = true } else if lo >= 18000 { yearly = true }
        }
        func ok(_ v: Double) -> Bool { v == 0 || (hourly ? (v >= 7.25 && v <= 150) : (v >= 15000 && v <= 400000)) }
        if !(hourly || yearly) || lo <= 0 || !ok(lo) || !ok(hi) || (hi != 0 && hi < lo) { continue }
        if after.prefix(15).lowercased().contains("bonus") || reBonusBefore.matches(before) { continue }
        let ceilingOnly = hi == 0 && before.range(of: #"(?i)\b(?:up\s+to|maximum(?:\s+of)?|max|as much as)\s*:?\s*$"#, options: .regularExpression) != nil
        var s = (ceilingOnly ? "Up to " : "") + fmtMoney(lo, hourly: hourly)
        if hi != 0 && hi != lo { s += "–" + fmtMoney(hi, hourly: hourly) }
        s += hourly ? "/hr" : "/yr"
        var score = 1
        if rePayCx.matches(before) { score += 2 }
        if hi != 0 { score += 1 }
        if best == nil || score > best!.score { best = (s, score) }
    }
    return best?.s ?? ""
}

/// Formats min/max numbers given by a job feed.
public func formatRange(_ lo: Double, _ hi: Double, interval: String) -> String {
    // Feed values are untrusted: avoid non-finite values, integer conversion overflow,
    // and impossible ranges before formatting. Zero is the missing-bound sentinel.
    guard lo.isFinite, hi.isFinite, lo >= 0, hi >= 0,
          lo <= 1_000_000_000, hi <= 1_000_000_000,
          lo > 0 || hi > 0, hi == 0 || lo <= hi else { return "" }
    let iv = interval.lowercased()
    let first = lo > 0 ? lo : hi
    let hourly = iv.contains("hour") || (iv.isEmpty && first < 200)
    var s = (lo == 0 ? "Up to " : "") + fmtMoney(first, hourly: hourly)
    if lo > 0 && hi > lo { s += "–" + fmtMoney(hi, hourly: hourly) }
    return s + (hourly ? "/hr" : "/yr")
}

/// Formats a range with a period such as "hourly" or "monthly", converting monthly/weekly/daily to yearly.
public func formatPeriodRange(_ lo: Double, _ hi: Double, period: String) -> String {
    let p = period.lowercased().filter { $0.isLetter }
    if ["hr", "hrs"].contains(p) || p.contains("hour") { return formatRange(lo, hi, interval: "hour") }
    // Check compound periods before matching "week" or "month".
    if ["biweekly", "biweek", "fortnight", "fortnightly", "everytwoweeks"].contains(p) {
        return formatRange(lo * 26, hi * 26, interval: "year")
    }
    if ["semimonthly", "semimonth", "twiceamonth"].contains(p) {
        return formatRange(lo * 24, hi * 24, interval: "year")
    }
    if p == "daily" || p.contains("day") { return formatRange(lo * 260, hi * 260, interval: "year") }
    if p.contains("month") { return formatRange(lo * 12, hi * 12, interval: "year") }
    if p.contains("week") { return formatRange(lo * 52, hi * 52, interval: "year") }
    if p.isEmpty { return formatRange(lo, hi, interval: "") }
    return formatRange(lo, hi, interval: "year")
}

private let reFirstNum = Rx(#"\$([\d,]+(?:\.\d+)?)"#)

/// "$45,000–$55,000/yr" → hourly figure for the low end (21.63).
public func payHourly(_ pay: String) -> Double {
    // A ceiling is not a guaranteed minimum; do not use it for minimum-pay matching.
    guard !pay.lowercased().hasPrefix("up to "), let g = reFirstNum.groups(pay) else { return 0 }
    var v = Double(g[1].replacingOccurrences(of: ",", with: "")) ?? 0
    if pay.hasSuffix("/yr") { v /= 2080 }
    return (v * 100).rounded() / 100
}

/// A known salary ceiling can rule a job out even when the minimum is unknown.
public func belowMinimumPay(_ pay: String, minimum: Double) -> Bool {
    guard minimum > 0 else { return false }
    if pay.lowercased().hasPrefix("up to ") {
        let maximum = payHourly(String(pay.dropFirst(6)))
        return maximum > 0 && maximum < minimum
    }
    let low = payHourly(pay)
    return low > 0 && low < minimum
}

// MARK: - Degree

// Remove only the negated phrase. A separate requirement can still apply.
let reDegreeWaived = Rx(#"(?i)\b(?:no\s+(?:(?:college|university|four[- ]year|4[- ]year|bachelor['’]?s?)\s+)?degree(?:\s+(?:is\s+)?(?:required|necessary|needed))?|(?:(?:college|university|bachelor['’]?s?)\s+)?degree\s+(?:is\s+)?not\s+(?:required|needed|necessary)|(?:do|does)\s+not\s+require\s+(?:a\s+)?(?:college\s+)?degree)\b"#)
private let reDegreeReq = Rx(#"(?i)\b(?:bachelor['’]?s?|(?:associate['’]?s?|master['’]?s?|doctoral|university|college|(?:4|four)[- ]year)\s+degree|b\.?a\.?/b\.?s\.?|degree\s+(?:(?:is\s+)?required|in))\b"#)
private let reDegreeAlt = Rx(#"(?i)\b(?:or equivalent (work )?experience|or equivalent combination|degree (is )?(?:preferred|optional)|preferred:? .{0,40}degree|in lieu of (a )?degree|degree or equivalent)\b"#)
private let reHighSchool = Rx(#"(?i)\b(high school diploma|ged|high school education|hs diploma)\b"#, anyOf: ["school", "ged", "diploma"])

public func degreeStatus(_ raw: String) -> String {
    let desc = Rx.prepare(raw)
    let lower = LowerText(raw)
    let mentionsDegree = lower.contains("degree")
    let waived = mentionsDegree && reDegreeWaived.matches(desc)
    let remaining = waived ? reDegreeWaived.replace(desc, with: " ") : desc
    if (mentionsDegree || lower.contains("bachelor") || lower.contains("/b")) && reDegreeReq.matches(remaining) {
        return reDegreeAlt.matches(remaining) ? "Degree preferred / or experience" : "Degree required"
    }
    if waived || reHighSchool.matches(desc, lower: lower) { return "No degree required" }
    if mentionsDegree && reDegreeAlt.matches(desc) {
        return "Degree preferred / or experience"
    }
    return "Degree not stated"
}

// MARK: - Text helpers

private let reBreaks = Rx(#"(?i)<\s*(br|/p|/li|/div|/h\d)[^>]*>"#)
private let reTags = Rx(#"(?s)<[^>]*>"#)
private let reListItem = Rx(#"(?i)<\s*li\b[^>]*>"#)
private let reSpace = Rx(#"\s+"#)

/// Decodes HTML entities like &amp; and &#39;.
public func unescapeHTML(_ s: String) -> String {
    guard s.contains("&") else { return s }
    var out = s
    let named = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
                 "&rsquo;": "’", "&lsquo;": "‘", "&ldquo;": "“", "&rdquo;": "”", "&mdash;": "—", "&ndash;": "–", "&hellip;": "…", "&bull;": "•"]
    for (k, v) in named where k != "&amp;" { out = out.replacingOccurrences(of: k, with: v) }
    let num = Rx(#"&#(x?[0-9a-fA-F]+);"#)
    for g in num.allGroups(out) {
        let code = g[1].hasPrefix("x") ? UInt32(g[1].dropFirst(), radix: 16) : UInt32(g[1])
        if let c = code, let u = Unicode.Scalar(c) { out = out.replacingOccurrences(of: g[0], with: String(Character(u))) }
    }
    return out.replacingOccurrences(of: "&amp;", with: "&")
}

public func stripHTML(_ s: String) -> String {
    var s = unescapeHTML(s) // feeds sometimes double-escape
    s = reBreaks.replace(s, with: "\n")
    s = reListItem.replace(s, with: " • ")   // keep list items apart, so a posting's requirements can be read as a list
    s = reTags.replace(s, with: " ")
    s = unescapeHTML(s)
    return reSpace.replace(s, with: " ").trimmed
}

private let reRelativePosted = Rx(#"\b(\d{1,5})(\s*\+)?\s*(minute|hour|day|week|month)s?\b"#)

/// "Posted 3 Days Ago" → a date.
public func parseWorkdayPosted(_ s: String, now: Date = Date()) -> Date? {
    let l = s.lowercased()
    let cal = Calendar.current
    if l.contains("today") { return now }
    if l.contains("yesterday") { return cal.date(byAdding: .day, value: -1, to: now) }
    if let g = reRelativePosted.groups(l), let n = Int(g[1]) {
        let units: [String: Calendar.Component] = ["minute": .minute, "hour": .hour, "day": .day, "week": .weekOfYear, "month": .month]
        if let unit = units[g[3]] {
            // "30+ days" means older than 30 days, not exactly 30.
            return cal.date(byAdding: unit, value: -(n + (g[2].isEmpty ? 0 : 1)), to: now)
        }
    }
    return nil
}

/// Reads the many date formats job sites use.
public func parseAnyTime(_ raw: String) -> Date? {
    let s = raw.trimmed
    if s.isEmpty { return nil }
    if let n = Int64(s) {
        // Current job feeds use epoch seconds or milliseconds. Reject implausible values
        // instead of turning malformed timestamps into permanently fresh listings.
        let seconds = n >= 100_000_000_000 ? Double(n) / 1000 : Double(n)
        guard seconds >= 946_684_800, seconds < 4_102_444_800 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = iso.date(from: s) { return d }
    iso.formatOptions = [.withInternetDateTime]
    if let d = iso.date(from: s) { return d }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(identifier: "UTC")
    for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss.SSSZ", "yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd",
                "EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "MM/dd/yyyy", "MMMM d, yyyy", "MMM d, yyyy"] {
        f.dateFormat = fmt
        if let d = f.date(from: s) { return d }
    }
    if s.count >= 10 {
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(s.prefix(10)))
    }
    return nil
}

private let reSnippetStart = Rx(#"(?i)(job summary|position summary|position overview|role overview|job overview|about the (role|job|position|opportunity)|overview|what you('|’)?ll do|what you will do|responsibilities|job description|the role|primary duties)"#)

/// A short, readable piece of the description.
public func snippet(_ desc: String) -> String {
    var d = desc.trimmed
    if let r = reSnippetStart.firstRange(d), d.distance(from: r.lowerBound, to: d.endIndex) > 200 { d = String(d[r.lowerBound...]) }
    guard d.count > 650 else { return d }
    var cut = String(d.prefix(650))
    if let r = cut.range(of: ". ", options: .backwards), cut.distance(from: cut.startIndex, to: r.lowerBound) > 300 {
        cut = String(cut[..<r.upperBound]).trimmed
    }
    return cut + " …"
}
