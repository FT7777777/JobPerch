import SwiftUI
import ScoutCore

struct JobsView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var onlyNew = false
    @State private var onlyMine = false
    @State private var showApplied = true
    @State private var showFilters = false

    var body: some View {
        let s = model.settings
        let jobs = filtered(model.shownJobs, s)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if model.hasStatus { ProgressCard() }
                if let h = model.viewingHistory {
                    HStack {
                        Label("Viewing the search from \(h.started.formatted(date: .abbreviated, time: .shortened)) — \(h.found) jobs", systemImage: "clock.arrow.circlepath")
                        Spacer()
                        Button("Back to latest results") { model.viewingHistory = nil }
                    }.padding(12).glassCard()
                }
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
                } else if s.sortBy == "stars" {
                    JobSection(title: "All jobs by stars", jobs: jobs, showCategory: true)
                } else {
                    ForEach(Categories.all + [Cat.extra], id: \.self) { cat in
                        let list = jobs.filter { $0.category == cat }
                        if !list.isEmpty { JobSection(title: cat, jobs: list, showCategory: false) }
                    }
                }
            }
            .padding(20)
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Filter by title, company or pay")
        .toolbar {
            ToolbarItemGroup {
                Toggle(isOn: $onlyNew) { Label("Only new", systemImage: "sparkles") }
                Toggle(isOn: $onlyMine) { Label("Only my companies", systemImage: "star") }
                Toggle(isOn: $showApplied) { Label("Show applied", systemImage: "checkmark.circle") }
                Picker("Sort", selection: model.binding(\.sortBy)) {
                    Text("Most stars").tag("stars")
                    Text("Newest first").tag("new")
                    Text("Highest pay").tag("pay")
                    Text("Company A–Z").tag("company")
                }.pickerStyle(.menu).frame(width: 150)
                Button { showFilters.toggle() } label: { Label("Filters", systemImage: "line.3.horizontal.decrease.circle") }
                    .popover(isPresented: $showFilters, arrowEdge: .bottom) { FiltersPanel().environment(model) }
            }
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
        let q = query.lowercased()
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
            if let cut = hideAppliedBefore, let when = model.appliedDate(j), when < cut { return false }
            if model.isHidden(j) { return false }
            if !showApplied && model.isApplied(j) { return false }
            if onlyNew && !j.isNew { return false }
            if onlyMine && !j.saved { return false }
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
        default: list.sort(by: moreStars)
        }
        return list
    }
}

struct ProgressCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let p = model.progress
        VStack(alignment: .leading, spacing: 8) {
            if p.running {
                HStack {
                    Text(p.current.isEmpty ? p.message : "Checking " + p.current).lineLimit(1).truncationMode(.tail)
                    Spacer()
                    Text("\(p.found) jobs found").bold()
                }
                ProgressView(value: Double(p.done), total: Double(max(p.total, 1)))
                Text("\(p.done) of \(p.total) companies and job boards checked — you can keep working while this runs")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Label(p.message, systemImage: "checkmark.circle").font(.callout)
            }
        }
        .padding(14).glassCard()
    }
}

struct JobSection: View {
    let title: String
    let jobs: [Job]
    let showCategory: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(title).font(.title3.bold()); Text("\(jobs.count)").foregroundStyle(.secondary) }
            VStack(spacing: 0) {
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
        .font(.caption)
        .padding(.horizontal, 7).padding(.vertical, 3)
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
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if s.showCompanyBadges { CompanyBadge(name: j.company) }
                if j.saved { Image(systemName: "star.fill").foregroundStyle(.yellow).font(.caption).help("One of your companies") }
                Text(j.title).font(.headline).lineLimit(2)
                if j.isNew { Text("NEW").font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 1).background(.red, in: Capsule()).foregroundStyle(.white) }
                if s.showStars { StarsView(stars: j.stars).help(j.starWhy.joined(separator: "\n")) }
                Spacer()
                Button(applied ? "Apply again" : "Apply") { model.apply(j) }
                    .buttonStyle(.borderedProminent)
                    .help(j.followUrl.isEmpty ? "Opens the listing" : "Opens the job on \(j.company)'s own careers site")
                if applied {
                    Button { model.unmarkApplied(j) } label: { Label("Applied", systemImage: "checkmark") }
                } else {
                    Button("Mark applied") { model.markApplied(j) }
                }
                Button("Hide") { model.hide(j) }
            }
            Text(([j.company] + (s.showLocation ? [j.location] : []) + [j.source]).joined(separator: " · ")).font(.callout).foregroundStyle(.secondary).lineLimit(1)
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
        .opacity(applied ? 0.7 : 1)
    }
}

struct FlowChips: View {
    @Environment(AppModel.self) private var model
    let job: Job
    let showCategory: Bool
    var body: some View {
        let j = job
        let s = model.settings
        HStack(spacing: 6) {
            if showCategory { Chip(text: j.category, icon: "tag") }
            if s.showPay && !j.pay.isEmpty { Chip(text: payText(j, s.payDisplay), color: .green, icon: "dollarsign.circle").help(j.pay) }
            if !j.jobType.isEmpty { Chip(text: j.jobType, color: j.jobType == "Full-time" ? .secondary : .purple) }
            if s.showApplyTime && j.applyMins > 0 { Chip(text: "~\(j.applyMins) min to apply", icon: "timer").help("Applications go through \(j.applyVia)") }
            if s.showLocation { Chip(text: "Remote · " + j.scope) }
            Chip(text: j.degree, color: j.degree == "Degree required" ? .orange : .secondary)
            if let p = j.posted { Chip(text: "Posted " + p.formatted(.relative(presentation: .named))) }
        }
        .lineLimit(1)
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
        let hue = Double(abs(name.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 })) / 360
        Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [Color(hue: hue, saturation: 0.6, brightness: 0.85), Color(hue: hue, saturation: 0.75, brightness: 0.6)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .help(name)
    }
}
