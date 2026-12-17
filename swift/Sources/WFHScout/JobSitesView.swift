import SwiftUI
import ScoutCore

/// A job site the app can't read itself, opened in your browser with your keywords.
struct JobSite: Identifiable {
    let name: String
    let icon: String
    let color: Color
    let note: String
    let url: (_ q: String, _ days: Int) -> String
    var id: String { name }
}

private func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }

/// A Google search of one site, for sites without a search address JobPerch can fill in. Keeps working when sites redesign.
func siteSearchURL(_ host: String, _ q: String, _ days: Int, modes: Set<WorkMode> = [.remote], state: String = Home.name, states: [String] = []) -> String {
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

extension JobSite {
    var remoteOnly: Bool { note.hasPrefix("Remote-only") || name == "Virtual Vocations" }

    func searchURL(_ q: String, _ days: Int, _ modes: Set<WorkMode>, state: String = Home.name, states: [String] = []) -> String {
        if modes == [.remote] || remoteOnly { return url(q.isEmpty ? "jobs" : q, days) }
        let base = URLComponents(string: url("", days))
        let target = base?.queryItems?.first(where: { $0.name == "q" })?.value ?? ""
        let domain = target.hasPrefix("site:") ? String(target.dropFirst(5).prefix { !$0.isWhitespace }) : (base?.host ?? "")
        return siteSearchURL(name == "Google Jobs" ? "" : domain, q, days, modes: modes, state: state, states: states)
    }
}

func availableSites(_ modes: Set<WorkMode>) -> [JobSite] {
    jobSites.filter { modes.contains(.remote) || !$0.remoteOnly }
}

let jobSites: [JobSite] = [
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

]

/// Opens job sites JobPerch can't read, already searched for your keywords.
struct JobSitesView: View {
    @Environment(AppModel.self) private var model
    private let quick = ["remote", "call center", "customer service", "chat support", "data entry", "contact center", "virtual assistant",
                         "medical billing", "claims", "insurance", "bank", "work from home"]

    var body: some View {
        let s = model.settings
        let sites = availableSites(s.workModes)
        let q = s.siteKeywords.trimmingCharacters(in: .whitespaces)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    WorkModePicker().disabled(model.searching)
                    Text("Opens browser searches. Hybrid and in-office searches use your state and site-specific Google results. In-office searches also include local listings without an explicit attendance label. Check each listing for the actual schedule.")
                        .foregroundStyle(.secondary)
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Keywords, e.g. call center", text: model.binding(\.siteKeywords))
                            .textFieldStyle(.roundedBorder).font(.sTitle3)
                        Picker("Posted within", selection: model.binding(\.siteDays)) {
                            Text("1 day").tag(1); Text("3 days").tag(3); Text("1 week").tag(7); Text("2 weeks").tag(14); Text("1 month").tag(30)
                        }.frame(width: 190)
                    }
                    FlowLayout(spacing: 6) {
                        ForEach(quick, id: \.self) { k in
                            Button(k) { var x = model.settings; x.siteKeywords = k; model.settings = x }
                                .buttonStyle(.bordered).controlSize(.small)
                                .tint(k == q ? .accentColor : .secondary)
                        }
                    }
                    HStack(spacing: 10) {
                        Button { openAll(q, s.siteDays, count: sites.count) } label: { Label("“\(q.isEmpty ? "jobs" : q)” on all sites", systemImage: "rectangle.stack.badge.plus") }
                            .controlSize(.large)
                        Button { openAll(q, s.siteDays, count: 5) } label: { Label("Top 5 only", systemImage: "5.circle") }
                            .controlSize(.large)
                    }
                }
                .padding(16).glassCard()

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 14)], spacing: 14) {
                    ForEach(sites) { site in
                        Button { open(site, q, s.siteDays) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: site.icon).font(.sTitle2).foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .background(LinearGradient(colors: [site.color, site.color.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 11))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(site.name).font(.sHeadline).foregroundStyle(.primary)
                                    Text(s.workModes == [.remote] || site.remoteOnly ? site.note : "Search with selected arrangements").font(.sCaption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "arrow.up.right.square").foregroundStyle(.secondary)
                            }
                            .padding(12).frame(maxWidth: .infinity).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).glassCard(cornerRadius: 14)
                        .help("Search \(site.name) for “\(q.isEmpty ? "jobs" : q)”")
                    }
                }
                let found = Discovery.foundSites(model.store).filter { h in !jobSites.contains { $0.url("x", 7).contains(h) } }
                if !found.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Job sites JobPerch found", systemImage: "sparkle.magnifyingglass").font(.sHeadline)
                            Spacer()
                            Button { for h in found { model.open(siteSearchURL(h, q, s.siteDays, modes: s.workModes, state: s.searchStateName, states: s.searchStateNames)) } } label: {
                                Label("Search all \(found.count)", systemImage: "rectangle.stack.badge.plus")
                            }
                        }
                        Text("Job sites it came across that it can't read. Each opens a Google search of that site for your keywords. Right-click one to remove it.")
                            .font(.sCaption).foregroundStyle(.secondary)
                        FlowLayout(spacing: 8) {
                            ForEach(found, id: \.self) { h in
                                Button { model.open(siteSearchURL(h, q, s.siteDays, modes: s.workModes, state: s.searchStateName, states: s.searchStateNames)) } label: {
                                    Label(h, systemImage: "arrow.up.right.square")
                                }
                                .buttonStyle(.bordered)
                                .help("Search \(h) for “\(q.isEmpty ? "jobs" : q)”")
                                .contextMenu { Button("Remove") { Discovery.removeSite(h, model.store); model.reload() } }
                            }
                        }
                    }
                    .padding(16).glassCard()
                }
                QuickTopicsEditor()
                Text("Tip: jobs you find on these sites can be tracked too — add the company under Add Companies and JobPerch will check it on every search.")
                    .font(.sCaption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
    }

    private func open(_ site: JobSite, _ q: String, _ days: Int) {
        model.open(site.searchURL(q, days, model.settings.workModes, state: model.settings.searchStateName, states: model.settings.searchStateNames))
        model.store.write { _, s, _ in s.bump(Counter.sitesOpened) }
        model.store.persistSoon()
    }
    private func openAll(_ q: String, _ days: Int, count: Int) {
        JobSitesView.openSites(model, q, days, count: count)
    }

    /// Opens several sites at once (also used by the Jobs toolbar button).
    @MainActor static func openSites(_ model: AppModel, _ q: String, _ days: Int, count: Int = jobSites.count) {
        let modes = model.settings.workModes
        let sites = availableSites(modes).prefix(count)
        for site in sites { model.open(site.searchURL(q, days, modes, state: model.settings.searchStateName, states: model.settings.searchStateNames)) }
        model.store.write { _, s, _ in s.bump(Counter.sitesOpened, by: sites.count) }
        model.store.persistSoon(); model.reload()
        model.show("Opened \(sites.count) job sites in your browser")
    }
}

/// Edit the topics shown under Quick searches in the sidebar.
struct QuickTopicsEditor: View {
    @Environment(AppModel.self) private var model
    @State private var newTopic = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick searches in the sidebar").font(.sHeadline)
            Text("Each topic appears in the sidebar. Click it to search every site above (or just one) for that topic.").font(.sCaption).foregroundStyle(.secondary)
            FlowLayout(spacing: 6) {
                ForEach(model.settings.quickTopics, id: \.self) { t in
                    HStack(spacing: 4) {
                        Text(t)
                        Button { var x = model.settings; x.quickTopics.removeAll { $0 == t }; model.settings = x } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.borderless).help("Remove")
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.15), in: Capsule())
                }
            }
            HStack {
                TextField("Add a topic, e.g. claims processor", text: $newTopic).textFieldStyle(.roundedBorder).onSubmit(add)
                Button("Add", action: add).disabled(newTopic.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Reset") { var x = model.settings; x.quickTopics = ScoutSettings().quickTopics; model.settings = x }
            }
        }
        .padding(16).glassCard()
    }
    private func add() {
        let t = newTopic.trimmingCharacters(in: .whitespaces).lowercased()
        guard !t.isEmpty, !model.settings.quickTopics.contains(t) else { return }
        var x = model.settings; x.quickTopics.append(t); model.settings = x; newTopic = ""
    }
}
