import SwiftUI

/// A job site the app can't read itself, opened in your browser with your keywords.
public struct JobSite: Identifiable {
    public let name: String
    public let icon: String
    public let color: Color
    public let note: String
    public let url: (_ q: String, _ days: Int) -> String
    public var id: String { name }
}

private func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }

/// A Google search of one site, for sites without a search address JobPerch can fill in. Keeps working when sites redesign.
public func siteSearchURL(_ host: String, _ q: String, _ days: Int, modes: Set<WorkMode> = [.remote], state: String = Home.name, states: [String] = []) -> String {
    let recent = days <= 1 ? "&tbs=qdr:d" : days <= 7 ? "&tbs=qdr:w" : days <= 31 ? "&tbs=qdr:m" : ""
    let query = q.trimmingCharacters(in: .whitespacesAndNewlines)
    let topic = ["remote", "work from home"].contains(query.lowercased()) ? "" : query
    var options: [String] = []
    if modes.contains(.remote) { options.append("remote") }
    let selected = states.isEmpty ? [state] : states
    let region = "(" + selected.map { "\"\($0)\"" }.joined(separator: " OR ") + ")"
    if modes.contains(.hybrid) { options.append("hybrid " + region) }
    // Many ordinary office postings list a location but never say “on-site”. Include those
    // in browser searches; users confirm the actual arrangement on the employer’s page.
    if modes.contains(.office) { options.append(region) }
    let words = topic + " jobs" + (options.isEmpty ? "" : " (" + options.joined(separator: " OR ") + ")")
    return "https://www.google.com/search?q=" + enc(host.isEmpty ? words : "site:\(host) \(words)") + recent
}

public extension JobSite {
    var remoteOnly: Bool { note.hasPrefix("Remote-only") || name == "Virtual Vocations" }

    func searchURL(_ q: String, _ days: Int, _ modes: Set<WorkMode>, state: String = Home.name, states: [String] = []) -> String {
        if modes == [.remote] || remoteOnly { return url(q.isEmpty ? "jobs" : q, days) }
        let base = URLComponents(string: url("", days))
        let target = base?.queryItems?.first(where: { $0.name == "q" })?.value ?? ""
        let domain = target.hasPrefix("site:") ? String(target.dropFirst(5).prefix { !$0.isWhitespace }) : (base?.host ?? "")
        return siteSearchURL(name == "Google Jobs" ? "" : domain, q, days, modes: modes, state: state, states: states)
    }
}

public func availableSites(_ modes: Set<WorkMode>, matching query: String = "") -> [JobSite] {
    let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
    return jobSites.filter { site in
        guard modes.contains(.remote) || !site.remoteOnly else { return false }
        let text = site.name + " " + site.note
        return terms.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

public let jobSites: [JobSite] = [
    JobSite(name: "LinkedIn", icon: "person.2.wave.2", color: .blue, note: "Remote, United States") { q, d in
        "https://www.linkedin.com/jobs/search/?keywords=\(enc(q))&f_WT=2&geoId=103644278&f_TPR=r\(d * 86400)" },
    JobSite(name: "Indeed", icon: "magnifyingglass.circle", color: .indigo, note: "Remote") { q, d in
        "https://www.indeed.com/jobs?q=\(enc(q))&l=Remote&fromage=\(min(d, 14))" },
    JobSite(name: "ZipRecruiter", icon: "bolt.circle", color: .green, note: "Remote (USA)") { q, d in
        "https://www.ziprecruiter.com/jobs-search?search=\(enc(q))&location=Remote+%28USA%29&days=\(d)" },
    JobSite(name: "Glassdoor", icon: "building.2", color: .mint, note: "Remote") { q, _ in
        "https://www.glassdoor.com/Job/jobs.htm?sc.keyword=\(enc(q))&locKeyword=Remote" },
    JobSite(name: "Google Jobs", icon: "globe", color: .cyan, note: "Jobs from across the web") { q, _ in
        "https://www.google.com/search?q=\(enc(q + " remote jobs"))&ibp=htl;jobs" },
    JobSite(name: "Monster", icon: "m.circle", color: .teal, note: "Remote") { q, _ in
        "https://www.monster.com/jobs/search?q=\(enc(q))&where=remote" },
    JobSite(name: "SimplyHired", icon: "s.circle", color: .blue, note: "Remote") { q, _ in
        "https://www.simplyhired.com/search?q=\(enc(q))&l=remote" },
    JobSite(name: "CareerBuilder", icon: "hammer.circle", color: .orange, note: "Remote") { q, _ in
        "https://www.careerbuilder.com/jobs?keywords=\(enc(q))&location=remote" },
    JobSite(name: "Snagajob", icon: "clock.badge.checkmark", color: .yellow, note: "Hourly and part-time") { q, _ in
        "https://www.snagajob.com/search?q=\(enc(q))&w=remote" },
    JobSite(name: "FlexJobs", icon: "checkmark.seal", color: .green, note: "Hand-screened (paid site)") { q, _ in
        "https://www.flexjobs.com/search?search=\(enc(q))" },
    JobSite(name: "Virtual Vocations", icon: "laptopcomputer", color: .teal, note: "Telecommute jobs") { q, _ in
        "https://www.virtualvocations.com/jobs/q-\(enc(q))" },
    JobSite(name: "Remote.co", icon: "house.and.flag", color: .mint, note: "Remote-only") { q, _ in
        "https://remote.co/remote-jobs/search/?search_keywords=\(enc(q))" },
    JobSite(name: "We Work Remotely", icon: "network", color: .indigo, note: "Remote-only") { q, _ in
        "https://weworkremotely.com/remote-jobs/search?term=\(enc(q))" },
    JobSite(name: "Remotive", icon: "airplane.circle", color: .cyan, note: "Remote-only") { q, _ in
        "https://remotive.com/remote-jobs?query=\(enc(q))" },
    JobSite(name: "USAJOBS", icon: "flag", color: .blue, note: "Federal government, remote") { q, _ in
        "https://www.usajobs.gov/search/results/?k=\(enc(q))&wfh=true" },
    JobSite(name: "Dice", icon: "die.face.5", color: .orange, note: "Tech, remote") { q, _ in
        "https://www.dice.com/jobs?q=\(enc(q))&filters.workplaceTypes=Remote" },
    JobSite(name: "Built In", icon: "square.stack.3d.up", color: .teal, note: "Tech companies, remote") { q, _ in
        "https://builtin.com/jobs/remote?search=\(enc(q))" },
    JobSite(name: "Idealist", icon: "leaf", color: .green, note: "Nonprofits") { q, _ in
        "https://www.idealist.org/en/jobs?q=\(enc(q))&locationType=REMOTE" },
    JobSite(name: "Talent.com", icon: "person.crop.square", color: .blue, note: "Remote, United States") { q, _ in
        "https://www.talent.com/jobs?k=\(enc(q))&l=Remote" },
    JobSite(name: "Jooble", icon: "j.circle", color: .indigo, note: "Remote") { q, _ in
        "https://jooble.org/SearchResult?ukw=\(enc(q))&rgns=Remote" },
    JobSite(name: "Careerjet", icon: "paperplane.circle", color: .teal, note: "Remote") { q, _ in
        "https://www.careerjet.com/search/jobs?s=\(enc(q))&l=Remote" },
    JobSite(name: "Jobgether", icon: "person.3.sequence", color: .mint, note: "Remote-only") { q, _ in
        "https://jobgether.com/search-offers?keywords=\(enc(q))" },
    JobSite(name: "Remote Rocketship", icon: "paperplane", color: .cyan, note: "Remote-only") { q, _ in
        "https://www.remoterocketship.com/?jobTitle=\(enc(q))" },
    JobSite(name: "Himalayas", icon: "mountain.2", color: .green, note: "Remote-only") { q, _ in
        "https://himalayas.app/jobs?q=\(enc(q))" },
    JobSite(name: "Working Nomads", icon: "figure.walk", color: .orange, note: "Remote-only") { q, _ in
        "https://www.workingnomads.com/jobs?tag=\(enc(q))" },
    JobSite(name: "RemoteOK", icon: "checkmark.circle", color: .teal, note: "Remote-only") { q, _ in
        "https://remoteok.com/remote-\(q.lowercased().split(separator: " ").joined(separator: "-"))-jobs" },
    JobSite(name: "SkipTheDrive", icon: "car.side", color: .green, note: "Remote-only, many support jobs") { q, _ in
        "https://www.skipthedrive.com/?s=\(enc(q))" },
    JobSite(name: "Dynamite Jobs", icon: "bolt.circle", color: .orange, note: "Remote-only, hand-checked") { q, d in siteSearchURL("dynamitejobs.com", q, d) },
    JobSite(name: "PowerToFly", icon: "bird", color: .indigo, note: "Remote, diversity hiring") { q, _ in
        "https://powertofly.com/jobs/?keywords=\(enc(q))&location=Remote" },
    JobSite(name: "JustRemote", icon: "laptopcomputer.and.iphone", color: .teal, note: "Remote-only") { q, d in siteSearchURL("justremote.co", q, d) },
    JobSite(name: "Wellfound", icon: "sparkles", color: .blue, note: "Startups, remote") { q, d in siteSearchURL("wellfound.com/jobs", q, d) },
    JobSite(name: "Hiring Cafe", icon: "cup.and.saucer", color: .mint, note: "Jobs straight from company sites") { q, d in siteSearchURL("hiring.cafe", q, d) },
    JobSite(name: "GovernmentJobs", icon: "building.columns", color: .blue, note: "State and local government") { q, _ in
        "https://www.governmentjobs.com/jobs?keyword=\(enc(q))&location=remote" },
    JobSite(name: "HigherEdJobs", icon: "graduationcap", color: .cyan, note: "Colleges and universities") { q, d in siteSearchURL("higheredjobs.com", q, d) },
    JobSite(name: "Health eCareers", icon: "cross.case", color: .green, note: "Healthcare, incl. billing and coding") { q, d in siteSearchURL("healthecareers.com", q, d) },
    JobSite(name: "Remote.io", icon: "wifi", color: .teal, note: "Remote-only") { q, d in siteSearchURL("remote.io", q, d) },
    JobSite(name: "Handshake", icon: "graduationcap", color: .blue, note: "Students and early careers") { q, d in siteSearchURL("joinhandshake.com/jobs", q, d) },
    JobSite(name: "The Muse", icon: "briefcase", color: .purple, note: "Company profiles and jobs") { q, d in siteSearchURL("themuse.com/jobs", q, d) },
    JobSite(name: "Robert Half", icon: "person.2", color: .red, note: "Office, finance and support") { q, d in siteSearchURL("roberthalf.com/us/en/jobs", q, d) },
    JobSite(name: "Randstad", icon: "person.3", color: .blue, note: "Operations and administration") { q, d in siteSearchURL("randstadusa.com/jobs", q, d) },
    JobSite(name: "Kelly", icon: "briefcase", color: .green, note: "Staffing and customer service") { q, d in siteSearchURL("kellyservices.com", q, d) },
    JobSite(name: "InsuranceJobs", icon: "shield", color: .indigo, note: "Insurance and claims") { q, d in siteSearchURL("insurancejobs.com", q, d) },
    JobSite(name: "Work for Good", icon: "heart", color: .pink, note: "Nonprofits and community work") { q, d in siteSearchURL("workforgood.org", q, d) },
    JobSite(name: "YubHub", icon: "globe", color: .teal, note: "Jobs from employer sites") { q, d in siteSearchURL("yubhub.co", q, d) },
    JobSite(name: "AARP Job Board", icon: "person.2", color: .orange, note: "Experienced workers") { q, d in siteSearchURL("jobs.aarp.org", q, d) },
    JobSite(name: "SchoolSpring", icon: "books.vertical", color: .blue, note: "Education and school support") { q, d in siteSearchURL("schoolspring.com", q, d) },
    JobSite(name: "CareerCircle", icon: "person.2.circle", color: .teal, note: "Customer support and business operations") { q, d in siteSearchURL("careercircle.com/browse-jobs", q, d) },
    JobSite(name: "iHire", icon: "briefcase.circle", color: .indigo, note: "Industry-specific job boards") { q, d in siteSearchURL("ihire.com", q, d) },
    JobSite(name: "National Labor Exchange", icon: "building.columns", color: .blue, note: "Employer and public workforce listings") { q, d in siteSearchURL("usnlx.com", q, d) },
    JobSite(name: "CareerOneStop", icon: "globe", color: .mint, note: "Public workforce resources") { q, d in siteSearchURL("careeronestop.org", q, d) },
    JobSite(name: "AAPC Healthcare Careers", icon: "cross.case", color: .green, note: "Medical coding & billing · web search") { q, d in siteSearchURL("jobs.aapc.com", q, d) },
    JobSite(name: "ACM Career Center", icon: "desktopcomputer", color: .blue, note: "Computing & technology · web search") { q, d in siteSearchURL("jobs.acm.org", q, d) },
    JobSite(name: "SHRM HR Jobs", icon: "person.2", color: .indigo, note: "Human resources & recruiting · web search") { q, d in siteSearchURL("jobs.shrm.org", q, d) },
    JobSite(name: "Greenhouse career pages", icon: "building.2", color: .green, note: "Employer career pages · web search") { q, d in siteSearchURL("job-boards.greenhouse.io", q, d) },
    JobSite(name: "Lever career pages", icon: "building.2", color: .teal, note: "Employer career pages · web search") { q, d in siteSearchURL("jobs.lever.co", q, d) },
    JobSite(name: "Ashby career pages", icon: "building.2", color: .indigo, note: "Employer career pages · web search") { q, d in siteSearchURL("jobs.ashbyhq.com", q, d) },
    JobSite(name: "Workday career pages", icon: "building.2", color: .orange, note: "Employer career pages · web search") { q, d in siteSearchURL("myworkdayjobs.com", q, d) },
    JobSite(name: "SmartRecruiters career pages", icon: "building.2", color: .blue, note: "Employer career pages · web search") { q, d in siteSearchURL("jobs.smartrecruiters.com", q, d) },
    JobSite(name: "iCIMS career pages", icon: "building.2", color: .cyan, note: "Employer career pages · web search") { q, d in siteSearchURL("icims.com/jobs", q, d) },
    JobSite(name: "BambooHR career pages", icon: "building.2", color: .mint, note: "Employer career pages · web search") { q, d in siteSearchURL("bamboohr.com/careers", q, d) },
    JobSite(name: "Workable career pages", icon: "building.2", color: .purple, note: "Employer career pages · web search") { q, d in siteSearchURL("apply.workable.com", q, d) },

]
