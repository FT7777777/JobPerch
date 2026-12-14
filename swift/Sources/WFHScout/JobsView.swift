import SwiftUI
import ScoutCore

struct JobsView: View {
    @Environment(AppModel.self) private var model
    @State private var showFilters = false

    var body: some View {
        let s = model.settings
        let jobs = filtered(model.shownJobs, s)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ProgressCard()
                if let h = model.viewingHistory {
                    HStack {
                        Label("Viewing the search from \(h.started.formatted(date: .abbreviated, time: .shortened)) — \(h.found) jobs", systemImage: "clock.arrow.circlepath")
                        Spacer()
                        Button("Back to latest results") { model.viewingHistory = nil }
                    }.padding(12).glassCard()
                }
                ListControls()
                HStack(spacing: 8) {
                    Text("\(jobs.count) jobs").font(.headline)
                    Text("· \(Set(jobs.map(\.company)).count) companies · \(jobs.filter(\.isNew).count) new").foregroundStyle(.secondary)
                    Spacer()
                }
                if jobs.isEmpty {
                    ContentUnavailableView(model.results.isEmpty ? "No jobs yet" : "No jobs match",
                                           systemImage: "magnifyingglass",
                                           description: Text(model.results.isEmpty ? "Click Find Remote Jobs (⌘R) to search \(model.companies.filter(\.enabled).count) companies and the job boards." : "Try fewer filters."))
                        .padding(.top, 40)
                } else {
                    ForEach(sections(jobs, s), id: \.title) { sec in
                        JobSection(title: sec.title, jobs: sec.jobs, showCategory: s.groupBy != "type")
                    }
                }
            }
            .padding(20)
        }
        .searchable(text: model.binding(\.viewQuery), placement: .toolbar, prompt: "Filter by title, company or pay")
        .toolbar {
            ToolbarItemGroup {
                Menu {
                    Button("Remote jobs on all \(jobSites.count) other sites") { JobSitesView.openSites(model, "remote", model.settings.siteDays) }
                    Button("“\(model.settings.siteKeywords)” on all other sites") { JobSitesView.openSites(model, model.settings.siteKeywords, model.settings.siteDays) }
                    Divider()
                    ForEach(jobSites) { site in
                        Button(site.name) { model.open(site.url("remote", model.settings.siteDays)) }
                    }
                } label: { Label("Other Sites", systemImage: "globe.americas") }
                .help("Search LinkedIn, Indeed and other sites WFH Scout can't read, in your browser")
                Toggle(isOn: model.binding(\.viewOnlyNew)) { Label("Only new", systemImage: "sparkles") }
                Toggle(isOn: model.binding(\.viewOnlyMine)) { Label("Only my companies", systemImage: "star") }
                Toggle(isOn: model.binding(\.viewShowApplied)) { Label("Show applied", systemImage: "checkmark.circle") }
                Picker("Sort", selection: model.binding(\.sortBy)) {
                    Text("Most stars").tag("stars")
                    Text("Newest first").tag("new")
                    Text("Highest pay").tag("pay")
                    Text("Company A–Z").tag("company")
                    Text("Job type").tag("type")
                    Text("Industry").tag("industry")
                    Text("Quickest to apply").tag("quick")
                    Text("Least competition").tag("competition")
                }.pickerStyle(.menu).frame(width: 170)
                Button { showFilters.toggle() } label: { Label("Filters", systemImage: "line.3.horizontal.decrease.circle") }
                    .popover(isPresented: $showFilters, arrowEdge: .bottom) { FiltersPanel().environment(model) }
            }
        }
    }

    private struct ListSection { let title: String; let jobs: [Job] }

    /// Splits the (already sorted) list into sections by the chosen grouping.
    private func sections(_ jobs: [Job], _ s: ScoutSettings) -> [ListSection] {
        func by(_ key: (Job) -> String, order: [String]) -> [ListSection] {
            var buckets: [String: [Job]] = [:]
            for j in jobs { buckets[key(j), default: []].append(j) }
            let extra = buckets.keys.filter { !order.contains($0) }.sorted()
            return (order + extra).compactMap { k in buckets[k].map { ListSection(title: k, jobs: $0) } }
        }
        switch s.groupBy {
        case "type": return by({ $0.category }, order: Categories.all + [Cat.extra])
        case "industry": return by({ model.industry(of: $0) }, order: industries)
        case "company": return by({ $0.company }, order: [])
        case "employment": return by({ $0.jobType.isEmpty ? "Not stated" : $0.jobType }, order: ["Full-time", "Part-time", "Contract", "Temporary", "Seasonal", "Internship", "Not stated"])
        default:
            let label = ["stars": "All jobs by stars", "new": "Newest first", "pay": "Highest pay first", "company": "Companies A–Z",
                         "type": "By job type", "industry": "By industry", "quick": "Quickest to apply first", "competition": "Least competition first"][s.sortBy] ?? "All jobs"
            return [ListSection(title: label, jobs: jobs)]
        }
    }

    private func newer(_ a: Job, _ b: Job) -> Bool {
        if a.isNew != b.isNew { return a.isNew }
        return (a.posted ?? .distantPast) > (b.posted ?? .distantPast)
    }
    private func moreStars(_ a: Job, _ b: Job) -> Bool {
        if a.stars != b.stars { return a.stars > b.stars }
        if model.settings.callCenterFirst {
            let x = a.category == Cat.callCenter, y = b.category == Cat.callCenter
            if x != y { return x }
        }
        return a.payHourly > b.payHourly
    }

    private func filtered(_ all: [Job], _ s: ScoutSettings) -> [Job] {
        let q = s.viewQuery.trimmingCharacters(in: .whitespaces).lowercased()
        let blocked = Set(s.blockedCompanies.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty })
        let must = s.mustIncludeWords.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        let types = Set(s.jobTypesShown)
        let hideAppliedBefore = s.autoHideAppliedDays > 0 ? Date().addingTimeInterval(-Double(s.autoHideAppliedDays) * 86400) : nil
        var list = all.filter { j in
            if !blocked.isEmpty && blocked.contains(where: { j.company.lowercased().contains($0) }) { return false }
            if !must.isEmpty && !must.contains(where: { j.title.lowercased().contains($0) }) { return false }
            if s.onlyUSWide && j.scope != "US-wide" { return false }
            if s.maxApplyMinutes > 0 && j.applyMins > s.maxApplyMinutes { return false }
            if !types.isEmpty && !j.jobType.isEmpty && !types.contains(j.jobType) { return false }
            if s.hideUnknownType && j.jobType.isEmpty { return false }
            if !s.filterIndustries.isEmpty && !s.filterIndustries.contains(model.industry(of: j)) { return false }
            if !s.filterCategories.isEmpty && !s.filterCategories.contains(j.category) { return false }
            if s.onlyFavorites && !model.isFavorite(j.company) { return false }
            if s.onlyVerified && verification(j) == nil { return false }
            if let cut = hideAppliedBefore, let when = model.appliedDate(j), when < cut { return false }
            if model.isHidden(j) { return false }
            if !s.viewShowApplied && model.isApplied(j) { return false }
            if s.viewOnlyNew && !j.isNew { return false }
            if s.viewOnlyMine && !j.saved { return false }
            if s.hideDegreeRequired && j.degree == "Degree required" { return false }
            if j.stars < s.minStars { return false }
            if s.minPayHourly > 0 && j.payHourly > 0 && j.payHourly < s.minPayHourly { return false }
            if !q.isEmpty && !(j.title + " " + j.company + " " + j.pay + " " + j.location).lowercased().contains(q) { return false }
            return true
        }
        switch s.sortBy {
        case "new": list.sort(by: newer)
        case "pay": list.sort { $0.payHourly > $1.payHourly }
        case "company": list.sort { $0.company.localizedCaseInsensitiveCompare($1.company) == .orderedAscending }
        case "type":
            let order = Dictionary(uniqueKeysWithValues: (Categories.all + [Cat.extra]).enumerated().map { ($1, $0) })
            list.sort { a, b in
                let x = order[a.category] ?? 99, y = order[b.category] ?? 99
                return x != y ? x < y : moreStars(a, b)
            }
        case "industry":
            let order = Dictionary(uniqueKeysWithValues: industries.enumerated().map { ($1, $0) })
            list.sort { a, b in
                let x = order[model.industry(of: a)] ?? 99, y = order[model.industry(of: b)] ?? 99
                return x != y ? x < y : moreStars(a, b)
            }
        case "competition":
            let score = Dictionary(list.map { ($0.id, competition($0).score) }, uniquingKeysWith: { a, _ in a })
            list.sort { a, b in
                let x = score[a.id] ?? 0, y = score[b.id] ?? 0
                return x != y ? x < y : moreStars(a, b)
            }
        case "quick": list.sort { a, b in
            let x = a.applyMins == 0 ? 999 : a.applyMins, y = b.applyMins == 0 ? 999 : b.applyMins
            return x != y ? x < y : moreStars(a, b)
        }
        default: list.sort(by: moreStars)
        }
        if s.favoritesFirst && !model.state.favoriteCompanies.isEmpty {
            let fav = list.filter { model.isFavorite($0.company) }
            if !fav.isEmpty { list = fav + list.filter { !model.isFavorite($0.company) } }
        }
        return list
    }
}

/// The big search button at the top of Jobs, which becomes a live progress panel while searching.
struct ProgressCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let p = model.progress
        let pct = p.total > 0 ? Int(Double(p.done) / Double(p.total) * 100) : 0
        VStack(alignment: .leading, spacing: 12) {
            if p.running {
                HStack(spacing: 14) {
                    ProgressView().controlSize(.large)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Searching for remote jobs… \(pct)%").font(.title2.bold())
                        Text(p.current.isEmpty ? p.message : "Checking " + p.current)
                            .foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(p.found)").font(.largeTitle.bold().monospacedDigit()).contentTransition(.numericText())
                        Text("jobs found so far").font(.caption).foregroundStyle(.secondary)
                    }
                    Button(role: .destructive) { model.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                        .controlSize(.large)
                }
                ProgressView(value: Double(p.done), total: Double(max(p.total, 1))).controlSize(.large)
                Text("\(p.done) of \(p.total) companies and job boards checked. New jobs appear below as they're found, and you can keep working.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 14) {
                    Button { model.search() } label: {
                        Label("Find Remote Jobs", systemImage: "magnifyingglass")
                            .font(.title3.bold()).padding(.horizontal, 10).padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.extraLarge)
                    .help("Search every company and job board for new remote jobs (⌘R)")
                    VStack(alignment: .leading, spacing: 2) {
                        if let last = model.state.lastScan {
                            Text("Last searched " + last.formatted(.relative(presentation: .named))).font(.headline)
                        } else {
                            Text("You haven't searched yet").font(.headline)
                        }
                        Text(p.message.isEmpty ? "Checks \(model.companies.filter(\.enabled).count) companies and the job boards, usually in 1–2 minutes." : p.message)
                            .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                }
            }
        }
        .padding(16).glassCard()
        .animation(.default, value: p.running)
    }
}

struct JobSection: View {
    let title: String
    let jobs: [Job]
    let showCategory: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(categoryColor(title) == .gray ? Color.accentColor : categoryColor(title)).frame(width: 10, height: 10)
                Text(title).font(.title2.bold())
                Text("\(jobs.count)").font(.callout.bold().monospacedDigit()).padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.15), in: Capsule())
            }
            .padding(.top, 6)
            LazyVStack(spacing: 0) {   // only rows on screen are built, so long lists stay fast
                ForEach(jobs) { j in
                    JobRow(job: j, showCategory: showCategory)
                    if j.id != jobs.last?.id { Divider() }
                }
            }
            .glassCard()
        }
    }
}

struct StarsView: View {
    let stars: Double
    var size: CGFloat = 12
    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<6, id: \.self) { i in
                let v = stars - Double(i)
                Image(systemName: v >= 1 ? "star.fill" : v >= 0.5 ? "star.leadinghalf.filled" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(v >= 0.5 ? (stars >= 4.5 ? Color.yellow : Color.orange) : Color.secondary.opacity(0.5))
            }
            Text(stars.formatted(.number.precision(.fractionLength(0...1)))).font(.caption.bold()).foregroundStyle(.secondary).padding(.leading, 4)
        }
    }
}

struct Chip: View {
    let text: String
    var color: Color = .secondary
    var icon: String?
    var body: some View {
        HStack(spacing: 3) {
            if let icon { Image(systemName: icon) }
            Text(text)
        }
        .font(.footnote)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .foregroundStyle(color == .secondary ? Color.primary.opacity(0.8) : color)
        .background(color.opacity(color == .secondary ? 0.12 : 0.15), in: Capsule())
    }
}

struct JobRow: View {
    @Environment(AppModel.self) private var model
    let job: Job
    let showCategory: Bool
    @State private var expanded = false

    var body: some View {
        let j = job
        let applied = model.isApplied(j)
        let s = model.settings
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                if s.showCompanyBadges { CompanyBadge(name: j.company, size: 30).padding(.top, 2) }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(j.title).font(.title3.weight(.semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        if j.isNew { Text("NEW").font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 1).background(Color.accentColor, in: Capsule()).foregroundStyle(.white) }
                        if applied { Label("Applied", systemImage: "checkmark.circle.fill").font(.caption.bold()).foregroundStyle(.green) }
                    }
                    HStack(spacing: 6) {
                        Text(j.company).font(.body.weight(.medium))
                        if model.isFavorite(j.company) { Image(systemName: "heart.fill").foregroundStyle(.green).font(.caption).help("A favorite company") }
                        if j.saved { Image(systemName: "star.fill").foregroundStyle(.yellow).font(.caption).help("One of your companies") }
                        if s.showLocation { Text("· " + j.location).foregroundStyle(.secondary).lineLimit(1) }
                        if s.showStars { StarsView(stars: j.stars).help(j.starWhy.joined(separator: "\n")).padding(.leading, 4) }
                    }
                    .font(.callout)
                }
                Spacer(minLength: 12)
                HStack(spacing: 8) {
                    Button(applied ? "Apply again" : "Apply") { model.apply(j) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .help(j.followUrl.isEmpty ? "Opens the listing" : "Opens the job on \(j.company)'s own careers site")
                    Button { model.toggleSaved(j) } label: {
                        Image(systemName: model.isSaved(j) ? "bookmark.fill" : "bookmark")
                    }
                    .controlSize(.large)
                    .help(model.isSaved(j) ? "Saved — click to remove" : "Save to apply later")
                    Menu {
                        Button(applied ? "Mark as not applied" : "Mark as applied") { applied ? model.unmarkApplied(j) : model.markApplied(j) }
                        Button(model.isFavorite(j.company) ? "Unfavorite \(j.company)" : "Favorite \(j.company)") { model.toggleFavorite(j.company) }
                        Button("Hide this job") { model.hide(j) }
                        Button("Report as a scam…", role: .destructive) { model.reportScam(j) }
                        Divider()
                        Button("Copy link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(j.applyURL, forType: .string); model.show("Link copied") }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help("More")
                }
            }
            if s.showSummaries && !j.summary.isEmpty && !s.compactRows {
                Text(j.summary).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            FlowChips(job: j, showCategory: showCategory)
            if !j.note.isEmpty { Label(j.note, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.red) }
            if expanded { JobDetails(job: j) }
            Button(expanded ? "Less" : "Details") { withAnimation { expanded.toggle() } }
                .buttonStyle(.link).font(.caption)
        }
        .padding(.horizontal, 14).padding(.vertical, s.compactRows ? 8 : 12)
        .opacity(applied ? 0.85 : 1)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Apply") { model.apply(j) }
            Button(model.isSaved(j) ? "Remove from Saved" : "Save to apply later") { model.toggleSaved(j) }
            Button(model.isFavorite(j.company) ? "Unfavorite \(j.company)" : "Favorite \(j.company)") { model.toggleFavorite(j.company) }
            Divider()
            Button(applied ? "Not applied" : "Mark applied") { applied ? model.unmarkApplied(j) : model.markApplied(j) }
            Button("Hide") { model.hide(j) }
            Button("Copy link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(j.applyURL, forType: .string) }
        }
    }
}

struct FlowChips: View {
    @Environment(AppModel.self) private var model
    let job: Job
    let showCategory: Bool
    var body: some View {
        let j = job
        let s = model.settings
        FlowLayout(spacing: 6) {
            if showCategory { Chip(text: j.category, color: categoryColor(j.category), icon: "tag") }
            if s.showVerified {
                if let v = verification(j) { Chip(text: "Verified employer", color: .green, icon: "checkmark.seal.fill").help(v) }
                else { Chip(text: "Not verified", color: .orange, icon: "questionmark.diamond").help("WFH Scout couldn't confirm this listing goes to the employer's own hiring site. Check the company before sharing personal details.") }
            }
            if s.showPay && !j.pay.isEmpty { Chip(text: payText(j, s.payDisplay), color: .green, icon: "dollarsign.circle").help(j.pay) }
            if !j.jobType.isEmpty { Chip(text: j.jobType, color: j.jobType == "Full-time" ? .secondary : .teal) }
            if s.showApplyTime && j.applyMins > 0 { Chip(text: "~\(j.applyMins) min to apply", icon: "timer").help("Applications go through \(j.applyVia)") }
            if s.showLocation { Chip(text: "Remote · " + j.scope) }
            Chip(text: j.degree, color: j.degree == "Degree required" ? .orange : .secondary)
            if let p = j.posted { Chip(text: "Posted " + p.formatted(.relative(presentation: .named))) }
            if s.showCompetition {
                let c = competition(j)
                Chip(text: "\(c.level) competition (est.)", color: c.level == "Low" ? .green : c.level == "High" ? .orange : .secondary, icon: "person.3")
                    .help("Estimated from the posting. Hiring sites don't share applicant counts.\n• " + c.why.joined(separator: "\n• "))
            }
        }
    }
}

struct JobDetails: View {
    @Environment(AppModel.self) private var model
    let job: Job
    var body: some View {
        let j = job
        VStack(alignment: .leading, spacing: 8) {
            if !j.snippet.isEmpty { Text(j.snippet).font(.callout).textSelection(.enabled) }
            if model.settings.showSkills && !j.skills.isEmpty {
                let mine = Set(model.state.resumeSkills)
                HStack(spacing: 6) {
                    Text("Skills:").font(.caption.bold())
                    ForEach(j.skills.prefix(10), id: \.self) { sk in
                        Chip(text: (mine.contains(sk) ? "✓ " : "") + sk, color: mine.contains(sk) ? .green : .secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Is it real?").font(.caption.bold())
                Text("• " + (verification(j) ?? "Employer not verified: be careful before sharing personal details")).font(.caption).foregroundStyle(.secondary)
                Text("• Passed WFH Scout's scam checks (messaging-app interviews, checks or equipment purchases, fees, form or chat links, look-alike brands, unrealistic pay)").font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                let c = competition(j)
                Text("Competition: \(c.level) (estimate)").font(.caption.bold())
                ForEach(c.why, id: \.self) { Text("• " + $0).font(.caption).foregroundStyle(.secondary) }
                Text("Hiring sites don't share how many people applied, so this is an estimate.").font(.caption2).foregroundStyle(.tertiary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Why \(j.stars.formatted()) stars").font(.caption.bold())
                ForEach(j.starWhy, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
            }
            HStack {
                if !j.followUrl.isEmpty && j.followUrl != j.url { Button("Open the original listing") { model.open(j.url) }.buttonStyle(.link) }
                Button("Copy link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(j.applyURL, forType: .string); model.show("Link copied") }.buttonStyle(.link)
            }.font(.caption)
        }
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Everything that decides which jobs a search finds and shows.
struct FiltersPanel: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let s = model.settings
        Form {
            Picker("I live in", selection: model.binding(\.homeState)) {
                ForEach(usStates, id: \.code) { Text($0.name).tag($0.code) }
            }
            Picker("Posted within", selection: model.binding(\.days)) {
                Text("1 day").tag(1); Text("3 days").tag(3); Text("1 week").tag(7); Text("2 weeks").tag(14); Text("30 days").tag(30); Text("Any time").tag(365)
            }
            LabeledContent("Job types") {
                VStack(alignment: .leading) {
                    HStack {
                        Button("Select all") { var x = s; x.categories = Categories.all; model.settings = x }
                        Button("Clear") { var x = s; x.categories = []; model.settings = x }
                    }.buttonStyle(.link)
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading) {
                        ForEach(Categories.all, id: \.self) { c in
                            Toggle(c, isOn: Binding(get: { s.categories.contains(c) }, set: { on in
                                var x = model.settings
                                if on { x.categories.append(c) } else { x.categories.removeAll { $0 == c } }
                                model.settings = x
                            })).toggleStyle(.checkbox)
                        }
                    }
                }
            }
            Toggle("Include senior and manager roles", isOn: model.binding(\.includeSenior))
            Toggle("Only jobs that list pay", isOn: model.binding(\.requirePay))
            Toggle("Hide jobs that need a degree", isOn: model.binding(\.hideDegreeRequired))
            LabeledContent("Minimum pay") {
                HStack {
                    Slider(value: model.binding(\.minPayHourly), in: 0...50, step: 1)
                    Text(s.minPayHourly == 0 ? "Any" : "$\(Int(s.minPayHourly))/hr").frame(width: 60)
                }
            }
            LabeledContent("Minimum stars") {
                HStack {
                    Slider(value: model.binding(\.minStars), in: 0...6, step: 0.5)
                    Text(s.minStars == 0 ? "Any" : s.minStars.formatted()).frame(width: 60)
                }
            }
            Toggle("Search my companies", isOn: model.binding(\.useSaved))
            Toggle("Search job boards", isOn: model.binding(\.useFeeds))
            HStack {
                Text("Job types, state and dates apply to the next search.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Search now") { model.search() }.disabled(model.searching)
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 640)
    }
}

/// Pay as listed, or converted to per hour / per year (2,080 work hours a year).
func payText(_ j: Job, _ mode: String) -> String {
    guard j.payHourly > 0 else { return j.pay }
    switch mode {
    case "hourly": return "$" + j.payHourly.formatted(.number.precision(.fractionLength(0...2))) + "/hr"
    case "yearly": return "$" + (j.payHourly * 2080).formatted(.number.precision(.fractionLength(0))) + "/yr"
    default: return j.pay
    }
}

/// A colored circle with the company's initials (no logos, so no trademark issues).
struct CompanyBadge: View {
    let name: String
    var size: CGFloat = 22
    var body: some View {
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).prefix(2)
        let initials = words.map { String($0.prefix(1)).uppercased() }.joined()
        let hue = 0.30 + Double(abs(name.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 })) / 360 * 0.32   // greens to blues
        Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [Color(hue: hue, saturation: 0.6, brightness: 0.85), Color(hue: hue, saturation: 0.75, brightness: 0.6)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .help(name)
    }
}

/// Industry, job type and grouping menus above the job list.
struct ListControls: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let s = model.settings
        HStack(spacing: 10) {
            Menu {
                Button("All industries") { update { $0.filterIndustries = [] } }
                Divider()
                ForEach(industries, id: \.self) { i in
                    Toggle(i, isOn: Binding(get: { s.filterIndustries.contains(i) }, set: { on in
                        update { x in if on { x.filterIndustries.append(i) } else { x.filterIndustries.removeAll { $0 == i } } }
                    }))
                }
            } label: { Label(summary(s.filterIndustries, all: "All industries"), systemImage: "building.2") }
            .fixedSize()
            Menu {
                Button("All job types") { update { $0.filterCategories = [] } }
                Divider()
                ForEach(s.categories, id: \.self) { c in
                    Toggle(c, isOn: Binding(get: { s.filterCategories.contains(c) }, set: { on in
                        update { x in if on { x.filterCategories.append(c) } else { x.filterCategories.removeAll { $0 == c } } }
                    }))
                }
            } label: { Label(summary(s.filterCategories, all: "All job types"), systemImage: "tag") }
            .fixedSize()
            Picker(selection: model.binding(\.groupBy)) {
                Text("No groups").tag("none")
                Text("Group by job type").tag("type")
                Text("Group by industry").tag("industry")
                Text("Group by company").tag("company")
                Text("Group by full/part-time").tag("employment")
            } label: { Image(systemName: "square.grid.2x2") }
            .fixedSize()
            Toggle(isOn: model.binding(\.onlyVerified)) { Label("Verified", systemImage: "checkmark.seal") }
                .toggleStyle(.button)
                .help("Only jobs whose employer WFH Scout could verify")
            Toggle(isOn: model.binding(\.onlyFavorites)) { Label("Favorites", systemImage: "heart") }
                .toggleStyle(.button)
                .help("Only jobs at your favorite companies")
            if s.viewIsCustom {
                Button("Reset view") { model.resetView() }.buttonStyle(.link)
                    .help("Sorting, grouping and filters back to how they start")
            }
            Spacer()
        }
        .menuStyle(.button)
        .controlSize(.regular)
    }
    private func summary(_ list: [String], all: String) -> String {
        list.isEmpty ? all : list.count == 1 ? list[0] : "\(list.count) selected"
    }
    private func update(_ f: (inout ScoutSettings) -> Void) { var x = model.settings; f(&x); model.settings = x }
}

/// Jobs saved to apply to later, and favorite companies.
struct SavedView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let saved = model.state.savedJobs.values.sorted { $0.saved > $1.saved }
        let favs = model.state.favoriteCompanies.sorted()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Text("Saved to apply later").font(.title2.bold())
                if saved.isEmpty {
                    Text("Click the bookmark on any job to save it here. Saved jobs stay even after new searches.")
                        .foregroundStyle(.secondary).padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                } else {
                    VStack(spacing: 0) {
                        ForEach(saved) { sj in
                            JobRow(job: sj.job, showCategory: true)
                            Text("Saved " + sj.saved.formatted(.relative(presentation: .named))).font(.caption2).foregroundStyle(.secondary)
                                .padding(.horizontal, 14).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading)
                            if sj.id != saved.last?.id { Divider() }
                        }
                    }.glassCard()
                }
                Text("Favorite companies").font(.title2.bold()).padding(.top, 8)
                if favs.isEmpty {
                    Text("Right-click a job (or use the heart on My Companies) to favorite a company. Their jobs show first and can be filtered with Favorites.")
                        .foregroundStyle(.secondary).padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                } else {
                    VStack(spacing: 0) {
                        ForEach(favs, id: \.self) { f in
                            let name = model.companies.first { $0.name.lowercased() == f }?.name ?? f.capitalized
                            let open = model.results.filter { $0.company.lowercased() == f }.count
                            HStack {
                                CompanyBadge(name: name)
                                Text(name).font(.headline)
                                Text(open == 0 ? "no open jobs right now" : "\(open) open job\(open == 1 ? "" : "s")").foregroundStyle(.secondary)
                                Spacer()
                                Button("Unfavorite") { model.toggleFavorite(name) }
                            }
                            .padding(12)
                            if f != favs.last { Divider() }
                        }
                    }.glassCard()
                }
            }
            .padding(20)
        }
    }
}

/// Lays out views left to right, wrapping onto new lines when they don't fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let sz = v.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > width { y += line + spacing; x = 0; line = 0 }
            x += sz.width + spacing; line = max(line, sz.height); widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + line)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for v in subviews {
            let sz = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { y += line + spacing; x = bounds.minX; line = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; line = max(line, sz.height)
        }
    }
}
