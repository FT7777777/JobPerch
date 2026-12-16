import Foundation

// Hiring systems ("ATS") that list an employer's openings, and checking that one really answers.

let atsPatterns: [(String, Rx)] = [
    ("Workday", Rx("https?://([a-z0-9-]+\\.wd\\d+\\.myworkdayjobs\\.com/(?:[a-z]{2}-[A-Z]{2}/)?[A-Za-z0-9_\\-]+)")),
    ("Greenhouse", Rx("https?://(?:job-)?boards(?:-api)?\\.greenhouse\\.io/(?:v1/boards/|embed/job_board\\?for=)?([A-Za-z0-9_\\-]+)")),
    ("Lever", Rx("https?://jobs\\.lever\\.co/([A-Za-z0-9_\\-.]+)")),
    ("Ashby", Rx("https?://jobs\\.ashbyhq\\.com/([A-Za-z0-9_\\-.%]+)")),
    ("Workable", Rx("https?://apply\\.workable\\.com/([A-Za-z0-9_\\-]+)")),
    ("SmartRecruiters", Rx("https?://(?:jobs|careers)\\.smartrecruiters\\.com/([A-Za-z0-9_\\-]+)")),
    ("Recruitee", Rx("https?://([a-z0-9\\-]+)\\.recruitee\\.com")),
    ("Breezy", Rx("https?://([a-z0-9\\-]+)\\.breezy\\.hr")),
]
let skipTokens: Set<String> = ["embed", "v1", "api", "jobs", "careers", "job_board", "j", "o", "p", "www", "app"]

struct Hit: Hashable { let ats: String; let token: String; var key: String { ats + "|" + token } }

/// Hiring-system boards mentioned in a page or link.
func detect(_ text: String) -> [Hit] {
    var found: [Hit] = []
    for (name, rx) in atsPatterns {
        for m in rx.all(text) where !skipTokens.contains(m[1].lowercased()) { found.append(Hit(ats: name, token: m[1])) }
    }
    return found
}

func boardURL(_ h: Hit) -> String {
    switch h.ats {
    case "Workday": return "https://" + h.token
    case "Greenhouse": return "https://boards.greenhouse.io/\(h.token)"
    case "Lever": return "https://jobs.lever.co/\(h.token)"
    case "Ashby": return "https://jobs.ashbyhq.com/\(h.token)"
    case "Workable": return "https://apply.workable.com/\(h.token)"
    case "SmartRecruiters": return "https://jobs.smartrecruiters.com/\(h.token)"
    case "Recruitee": return "https://\(h.token).recruitee.com"
    default: return "https://\(h.token).breezy.hr"
    }
}

private let reRemote = Rx("(?i)\\b(remote|work from home|anywhere)\\b")
// The same location patterns the app uses (swift/Sources/ScoutCore/Filters.swift), so the list and the app agree.
private let reForeign = Rx(#"(?i)\b(canada|mexico|india|philippines|united kingdom|\buk\b|ireland|germany|poland|brazil|colombia|costa rica|argentina|south africa|australia|singapore|japan|china|spain|portugal|netherlands|france|romania|egypt|kenya|nigeria|jamaica|honduras|guatemala|el salvador|dominican|latam|emea|apac|europe)\b"#)
private let reUS = Rx(#"(?i)\b(united states|usa|u\.s\.a?\.?|\bus\b|nationwide|anywhere in the (us|u\.s\.|united states))"#)
let reForeignPlace = Rx(#"(?i)\b(ontario|british columbia|alberta|qu[eé]bec|manitoba|saskatchewan|nova scotia|new brunswick|newfoundland|prince edward island|yukon|nunavut|northwest territories|toronto|vancouver|montr[eé]al|calgary|ottawa|edmonton|winnipeg|halifax|mississauga|brampton|hamilton, on|kitchener|waterloo, on|victoria, bc|surrey, bc|burnaby|mexico city|ciudad de m[eé]xico|guadalajara|monterrey|tijuana|bogot[aá]|medell[ií]n|manila|cebu|makati|quezon city|bangalore|bengaluru|hyderabad|pune|chennai|mumbai|noida|gurgaon|gurugram|london, uk|dublin|berlin|warsaw|krak[oó]w|lisbon|madrid|barcelona|s[aã]o paulo|buenos aires|lima, peru|santiago, chile|cairo|nairobi|lagos|johannesburg|cape town)\b|(?-i:,\s*(ON|BC|AB|QC|MB|SK|NS|NB|NL|PE)\b(?![\w-]))|\bcanadian\b"#)
private let reUSOK = Rx(#"(?-i:\bUS\b|\bUSA\b)|(?i)(united states|\bu\.s\.(a\.)?|\busa\b|\bus[- ]based|\bus residents?|in the us\b|anywhere in the us|us or canada|canada or (the )?us|north america)"#)

/// Another country, a Canadian province or a big foreign city, with no sign that US residents can apply.
func foreignOnly(_ loc: String) -> Bool {
    (reForeign.matches(loc) || reForeignPlace.matches(loc)) && !reUS.matches(loc) && !reUSOK.matches(loc)
}

func usRemote(_ loc: String, _ remoteFlag: Bool = false) -> Bool {
    if !(remoteFlag || reRemote.matches(loc)) { return false }
    return !foreignOnly(loc)
}

/// Evidence of US hiring also qualifies employers with hybrid and office openings.
/// Read location fields only, never company descriptions or job titles.
func explicitUSLocation(_ text: String) -> Bool {
    if foreignOnly(text) { return false }
    if reUS.matches(text) { return true }
    return Rx(#",\s*(AL|AK|AZ|AR|CA|CO|CT|DE|DC|FL|GA|HI|ID|IL|IN|IA|KS|KY|LA|ME|MD|MA|MI|MN|MS|MO|MT|NE|NV|NH|NJ|NM|NY|NC|ND|OH|OK|OR|PA|RI|SC|SD|TN|TX|UT|VT|VA|WA|WV|WI|WY)\b"#).matches(text)
}

final class USOpeningStore: @unchecked Sendable {
    private var counts: [String: Int] = [:]
    private let lock = NSLock()
    func keep(_ h: Hit, _ jobs: [J]) {
        func strings(_ value: Any?) -> [String] {
            if let value = value as? String { return [value] }
            if let values = value as? [Any] { return values.flatMap { strings($0) } }
            if let object = value as? J { return object.values.flatMap { strings($0) } }
            return []
        }
        let count = jobs.filter { job in
            let fields = [job["location"], job["locations"], job["locationsText"],
                          dict(job["categories"])["location"], job["country"], job["city"]]
            return explicitUSLocation(fields.flatMap { strings($0) }.joined(separator: ", "))
        }.count
        lock.lock(); counts[h.key] = count; lock.unlock()
    }
    func get(_ h: Hit) -> Int {
        lock.lock(); defer { lock.unlock() }; return counts[h.key] ?? 0
    }
}
let usOpenings = USOpeningStore()

/// Sample job titles per board, used to work out each company's industry.
final class TitleStore: @unchecked Sendable {
    private var titles: [String: [String]] = [:]
    private let lock = NSLock()
    func keep(_ h: Hit, _ t: [String]) { lock.lock(); titles[h.key] = Array(t.filter { !$0.isEmpty }.prefix(200)); lock.unlock() }
    func get(_ h: Hit) -> [String] { lock.lock(); defer { lock.unlock() }; return titles[h.key] ?? [] }
}
let sampleTitles = TitleStore()

private let reLocale = Rx("^[a-z]{2}-[A-Z]{2}$")

/// (company name if the system gives one, total openings, US-remote openings). Zeros when it doesn't answer.
func verify(_ h: Hit) -> (name: String?, total: Int, usRemote: Int) {
    let tok = h.token
    func count(_ jobs: [J], _ f: (J) -> Bool) -> Int { jobs.filter(f).count }
    switch h.ats {
    case "Workday":
        let parts = tok.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2,
              let site = parts[1].split(separator: "/").map(String.init).first(where: { !$0.isEmpty && !reLocale.matches($0) }) else { return (nil, 0, 0) }
        let host = parts[0], tenant = host.split(separator: ".").first.map(String.init) ?? host
        let api = "https://\(host)/wday/cxs/\(tenant)/\(site)/jobs"
        let all = dict(jget(api, json: ["appliedFacets": [String: Any](), "limit": 20, "offset": 0, "searchText": ""]))
        let rem = dict(jget(api, json: ["appliedFacets": [String: Any](), "limit": 20, "offset": 0, "searchText": "remote"]))
        let posts = dicts(rem["jobPostings"])
        usOpenings.keep(h, dicts(all["jobPostings"]) + posts)
        sampleTitles.keep(h, (dicts(all["jobPostings"]) + posts).map { str($0["title"]) })
        let usr = count(posts) { j in
            let rt = str(j["remoteType"])
            return usRemote(str(j["locationsText"]) + " " + rt, rt.lowercased().contains("remote"))
        }
        // Workday often says only "Remote" or "3 Locations", so remote results count for one opening,
        // unless most of them are plainly in another country (a Canadian employer's "Remote" means Canada).
        let abroad = (dicts(all["jobPostings"]) + posts).filter { foreignOnly(str($0["locationsText"]) + " " + str($0["title"])) }.count
        let mostlyAbroad = abroad * 2 >= max(1, dicts(all["jobPostings"]).count + posts.count)
        return (nil, int(all["total"]), max(usr, int(rem["total"]) > 0 && !posts.isEmpty && !mostlyAbroad ? 1 : 0))
    case "Greenhouse":
        let jobs = dicts(dict(jget("https://boards-api.greenhouse.io/v1/boards/\(tok)/jobs"))["jobs"])
        let meta = dict(jget("https://boards-api.greenhouse.io/v1/boards/\(tok)"))
        usOpenings.keep(h, jobs)
        sampleTitles.keep(h, jobs.map { str($0["title"]) })
        let name = str(meta["name"])
        return (name.isEmpty ? nil : name, jobs.count, count(jobs) { usRemote(str(dict($0["location"])["name"])) })
    case "Lever":
        let jobs = dicts(jget("https://api.lever.co/v0/postings/\(tok)?mode=json"))
        usOpenings.keep(h, jobs)
        sampleTitles.keep(h, jobs.map { str($0["text"]) })
        return (nil, jobs.count, count(jobs) { usRemote(str(dict($0["categories"])["location"]), str($0["workplaceType"]) == "remote") })
    case "Ashby":
        let jobs = dicts(dict(jget("https://api.ashbyhq.com/posting-api/job-board/\(tok)"))["jobs"])
        usOpenings.keep(h, jobs)
        sampleTitles.keep(h, jobs.map { str($0["title"]) })
        return (nil, jobs.count, count(jobs) { usRemote(str($0["location"]), truthy($0["isRemote"])) })
    case "Workable":
        let d = dict(jget("https://apply.workable.com/api/v3/accounts/\(tok)/jobs",
                          json: ["query": "", "location": [Any](), "department": [Any](), "worktype": [Any](), "remote": [Any]()]))
        let jobs = dicts(d["results"])
        usOpenings.keep(h, jobs)
        sampleTitles.keep(h, jobs.map { str($0["title"]) })
        return (nil, d["total"] != nil ? int(d["total"]) : jobs.count, count(jobs) { usRemote(str(dict($0["location"])["country"]), truthy($0["remote"])) })
    case "SmartRecruiters":
        let d = dict(jget("https://api.smartrecruiters.com/v1/companies/\(tok)/postings?limit=100"))
        let jobs = dicts(d["content"])
        usOpenings.keep(h, jobs)
        sampleTitles.keep(h, jobs.map { str($0["name"]) })
        let name = jobs.first.map { str(dict($0["company"])["name"]) } ?? ""
        return (name.isEmpty ? nil : name, d["totalFound"] != nil ? int(d["totalFound"]) : jobs.count,
                count(jobs) { usRemote(str(dict($0["location"])["fullLocation"]), truthy(dict($0["location"])["remote"])) })
    case "Recruitee":
        let jobs = dicts(dict(jget("https://\(tok).recruitee.com/api/offers/"))["offers"])
        usOpenings.keep(h, jobs)
        sampleTitles.keep(h, jobs.map { str($0["title"]) })
        let name = jobs.first.map { str($0["company_name"]) } ?? ""
        return (name.isEmpty ? nil : name, jobs.count, count(jobs) { usRemote(str($0["location"]), truthy($0["remote"])) })
    case "Breezy":
        let jobs = dicts(jget("https://\(tok).breezy.hr/json"))
        usOpenings.keep(h, jobs)
        sampleTitles.keep(h, jobs.map { str($0["name"]) })
        return (nil, jobs.count, count(jobs) { usRemote(str(dict($0["location"])["name"]), truthy(dict($0["location"])["is_remote"])) })
    default:
        return (nil, 0, 0)
    }
}
