import SwiftUI
import ScoutCore

// MARK: - Company sheet

/// Everything about one company: its open jobs, whether it's verified, its hiring site, and what you can do with it.
struct CompanySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let name: String

    var body: some View {
        let key = name.lowercased()
        let company = model.companies.first { $0.name.lowercased() == key }
        let jobs = model.results.filter { $0.company.lowercased() == key && !model.isHidden($0) }
            .sorted { $0.stars > $1.stars }
        let verified = jobs.first.flatMap { verification($0) }
        let fav = model.isFavorite(name)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                CompanyBadge(name: name, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.sLargeTitle.bold())
                    HStack(spacing: 8) {
                        if let v = verified { Chip(text: "Verified employer", color: .green, icon: "checkmark.seal.fill").help(v) }
                        else if company != nil { Chip(text: "Checked on every search", color: .teal, icon: "building.2") }
                        else { Chip(text: "Not verified", color: .orange, icon: "questionmark.diamond") }
                        if let c = company { Chip(text: industryOf(c.group), color: .blue, icon: "building.columns") }
                        if fav { Chip(text: "Favorite", color: .green, icon: "heart.fill") }
                    }
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Facts
                    VStack(alignment: .leading, spacing: 6) {
                        if let c = company {
                            fact("building.2", c.origin == "auto" ? "Found automatically on job boards" : c.origin == "catalog" ? "From the shared list" : "In your companies")
                            if !c.ats.isEmpty { fact("server.rack", "Hires through \(c.ats)") }
                            if let when = c.lastCheck {
                                fact("clock", "Last checked " + when.formatted(.relative(presentation: .named)) + (c.lastFound > 0 ? ", \(c.lastFound) matching jobs" : ""))
                            }
                        } else {
                            fact("info.circle", "Not in your companies yet. Its jobs came from job boards.")
                        }
                        fact("briefcase", jobs.isEmpty ? "No open jobs for you right now" : "\(jobs.count) open job\(jobs.count == 1 ? "" : "s") for you right now")
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()

                    // Actions
                    FlowLayout(spacing: 8) {
                        Button { model.toggleFavorite(name) } label: { Label(fav ? "Unfavorite" : "Favorite", systemImage: fav ? "heart.slash" : "heart") }
                        if let c = company {
                            Button { model.open(c.atsUrl.isEmpty ? c.url : c.atsUrl) } label: { Label("Open careers site", systemImage: "safari") }
                        } else if let link = jobs.first.map({ $0.followUrl.isEmpty ? $0.applyURL : $0.followUrl }), let board = companyBoardLink(link) {
                            Button { _ = model.addCompany(name: name, url: board.url); model.show("\(name) added: it'll be checked on every search") } label: { Label("Add to my companies", systemImage: "plus.circle") }
                        }
                        Button(role: .destructive) {
                            if let j = jobs.first { model.reportScam(j) } else {
                                var x = model.settings; if !x.blockedCompanies.contains(name) { x.blockedCompanies.append(name) }; model.settings = x
                            }
                            dismiss()
                        } label: { Label("Never show this company", systemImage: "hand.raised") }
                    }
                    .controlSize(.large)

                    // Research: what employees and others say.
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Research \(name)").font(.sHeadline)
                        Text("See what employees and others say before you apply or interview.").font(.sCallout).foregroundStyle(.secondary)
                        FlowLayout(spacing: 8) {
                            let links = companyResearchLinks(name)
                            ForEach(links.indices, id: \.self) { i in
                                Button { model.open(links[i].url) } label: { Label(links[i].label, systemImage: links[i].icon) }
                            }
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()

                    // Jobs
                    if !jobs.isEmpty {
                        Text("Open jobs").font(.sTitle2.bold())
                        VStack(spacing: 0) {
                            ForEach(jobs) { j in
                                JobRow(job: j, showCategory: true)
                                if j.id != jobs.last?.id { Divider() }
                            }
                        }
                        .glassCard()
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 760, height: 640)
        .background { AppBackdrop() }
    }

    private func fact(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon).font(.sCallout)
    }
}

// MARK: - Job alerts

/// Alerts on the Saved page: saved searches that notify you about new matches.
struct AlertsSection: View {
    @Environment(AppModel.self) private var model
    @State private var editing: JobAlert?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Job alerts").font(.sTitle2.bold())
                Spacer()
                Button { editing = JobAlert(name: "New alert", minStars: 4) } label: { Label("New alert", systemImage: "bell.badge") }
                    .buttonStyle(.borderedProminent)
            }
            Text("Alerts count open jobs you haven’t hidden or applied to. Enabled alerts announce new matches after a search.")
                .font(.sCallout).foregroundStyle(.secondary)
            if model.settings.alerts.isEmpty {
                Text("No alerts yet. Click New alert to make one.").foregroundStyle(.secondary).padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading).glassCard()
            } else {
                VStack(spacing: 0) {
                    let hits = model.alertMatches(model.settings.alerts)
                    ForEach(model.settings.alerts) { a in
                        let n = (all: hits.positions[a.id]?.count ?? 0, new: hits.fresh[a.id] ?? 0)
                        HStack(spacing: 12) {
                            Toggle("", isOn: Binding(get: { a.enabled }, set: { on in update(a.id) { $0.enabled = on } })).labelsHidden()
                                .help(a.enabled ? "On: you'll be told about new matches" : "Off")
                            Image(systemName: "bell.fill").foregroundStyle(a.enabled ? Color.yellow : Color.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.name).font(.sHeadline)
                                Text(a.summary).font(.sCallout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if n.new > 0 { Chip(text: "\(n.new) new", color: .green, icon: "sparkles") }
                            Button("Show \(n.all) job\(n.all == 1 ? "" : "s")") {
                                var x = model.settings; x.activeAlert = a.id; model.settings = x; model.page = .jobs
                            }
                            .disabled(n.all == 0)
                            Button { editing = a } label: { Image(systemName: "pencil") }.help("Edit")
                            Button(role: .destructive) { var x = model.settings; x.alerts.removeAll { $0.id == a.id }; if x.activeAlert == a.id { x.activeAlert = "" }; model.settings = x } label: { Image(systemName: "trash") }
                                .help("Delete")
                        }
                        .padding(12)
                        if a.id != model.settings.alerts.last?.id { Divider() }
                    }
                }
                .glassCard()
            }
        }
        .sheet(item: $editing) { a in
            AlertEditor(alert: a) { saved in
                var x = model.settings
                if let i = x.alerts.firstIndex(where: { $0.id == saved.id }) { x.alerts[i] = saved } else { x.alerts.append(saved) }
                model.settings = x
            }
            .environment(model)
        }
    }

    private func update(_ id: String, _ f: (inout JobAlert) -> Void) {
        var x = model.settings
        if let i = x.alerts.firstIndex(where: { $0.id == id }) { f(&x.alerts[i]) }
        model.settings = x
    }
}

struct AlertEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var alert: JobAlert
    @State private var titleInput: String? = nil
    let onSave: (JobAlert) -> Void

    var body: some View {
        let n = model.alertMatches([alert]).positions[alert.id]?.count ?? 0
        VStack(alignment: .leading, spacing: 12) {
            Text("Job alert").font(.sTitle2.bold())
            Form {
                TextField("Name", text: $alert.name)
                TextField("Title words (any of them, comma-separated)", text: Binding(
                    get: { titleInput ?? alert.words.joined(separator: ", ") },
                    set: { titleInput = $0; alert.words = JobAlert.titleTerms($0) }))
                Picker("At least", selection: $alert.minStars) {
                    Text("Any stars").tag(0.0); Text("3 stars").tag(3.0); Text("4 stars").tag(4.0); Text("4.5 stars").tag(4.5); Text("5 stars").tag(5.0)
                }
                Stepper(alert.minPayHourly == 0 ? "Any pay" : "At least $\(Int(alert.minPayHourly))/hr", value: $alert.minPayHourly, in: 0...60, step: 1)
                Toggle("Only verified employers", isOn: $alert.onlyVerified)
                if model.state.resumeProfile != nil {
                    Picker("Resume match", selection: $alert.minMatch) {
                        Text("Any match").tag(0); Text("50% or better").tag(50); Text("60% or better").tag(60)
                        Text("70% or better").tag(70); Text("80% or better").tag(80); Text("90% or better").tag(90)
                    }
                }
                Section("Job types (none = any)") {
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 6) {
                        ForEach(model.settings.categories, id: \.self) { c in
                            Toggle(isOn: Binding(get: { alert.categories.contains(c) }, set: { on in
                                if on { alert.categories.append(c) } else { alert.categories.removeAll { $0 == c } }
                            })) { Label(c, systemImage: categoryIcon(c)) }.toggleStyle(.checkbox)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Text("\(n) current job\(n == 1 ? "" : "s") match").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { onSave(alert); dismiss() }.keyboardShortcut(.defaultAction)
                    .disabled(alert.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520, height: 600)
    }
}
