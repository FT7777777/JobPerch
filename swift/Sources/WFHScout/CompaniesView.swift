import SwiftUI
import ScoutCore

struct CompaniesView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var filter = "all"
    @State private var editing: Company?
    @State private var confirmRemove: Company?

    var body: some View {
        let list = filtered
        VStack(spacing: 0) {
            HStack {
                Button { model.page = .add } label: { Label("Add Companies", systemImage: "plus.circle.fill").font(.sHeadline) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .help("Add employers by link, a pasted list or your bookmarks")
                Spacer()
            }
            .padding(.horizontal, 16).padding(.top, 12)
            DiscoveryPanel().padding(.horizontal, 16).padding(.top, 10)
            HStack(spacing: 10) {
                Picker("Show", selection: $filter) {
                    Text("All").tag("all"); Text("With jobs").tag("ok"); Text("None right now").tag("nomatch")
                    Text("Problems").tag("error"); Text("Can't read").tag("unsupported"); Text("Found automatically").tag("auto")
                    Text("Shared list").tag("catalog"); Text("Switched off").tag("off")
                }.pickerStyle(.menu).frame(width: 200)
                Text("\(list.count) of \(model.companies.count) companies").foregroundStyle(.secondary)
                Spacer()
                Button("Re-check problems") { model.search(problemsOnly: true) }.disabled(model.searching)
            }
            .padding(14)
            Table(list) {
                TableColumn("On") { c in
                    Toggle("", isOn: Binding(get: { c.enabled }, set: { v in model.setCompany(c.id) { $0.enabled = v } })).labelsHidden()
                }.width(34)
                TableColumn("♥") { c in
                    Button { model.toggleFavorite(c.name) } label: {
                        Image(systemName: model.isFavorite(c.name) ? "heart.fill" : "heart").foregroundStyle(model.isFavorite(c.name) ? Color.green : Color.secondary)
                    }
                    .buttonStyle(.borderless).help(model.isFavorite(c.name) ? "Favorite — click to remove" : "Add to favorites")
                }.width(30)
                TableColumn("Company") { c in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(c.name).bold()
                            if c.origin == "auto" { Chip(text: "found automatically", color: .blue) }
                            if c.origin == "catalog" { Chip(text: "shared list", color: .blue) }
                        }
                        Text(c.group).font(.sCaption).foregroundStyle(.secondary)
                    }
                }.width(min: 220, ideal: 300)
                TableColumn("Job system") { c in Text(c.ats.isEmpty ? "—" : c.ats).foregroundStyle(.secondary) }.width(110)
                TableColumn("Last check") { c in StatusCell(c: c) }.width(min: 200, ideal: 280)
                TableColumn("") { c in
                    HStack(spacing: 6) {
                        Button { model.open(c.url) } label: { Image(systemName: "safari") }.help("Open careers page")
                        Button("Edit") { editing = c }
                        Button("Remove", role: .destructive) { confirmRemove = c }
                    }
                    .buttonStyle(.borderless)
                    .fixedSize()
                }.width(170)
            }
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Find a company")
        .sheet(item: $editing) { c in EditCompanySheet(company: c) }
        .confirmationDialog("Remove \(confirmRemove?.name ?? "")?", isPresented: Binding(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } }), titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let c = confirmRemove {
                    model.remove(c)
                    model.show("Removed \(c.name) — it won't come back with updates. Undo with ⌘Z")
                    lastRemoved = c
                }
            }
        } message: { Text("It won't be searched anymore.") }
        .background(UndoCatcher(onUndo: { if let c = lastRemoved { model.restore(c); model.show("\(c.name) is back"); lastRemoved = nil } }))
    }

    @State private var lastRemoved: Company?

    private var filtered: [Company] {
        let q = query.lowercased()
        return model.companies.filter { c in
            if !q.isEmpty && !(c.name + " " + c.group + " " + c.url).lowercased().contains(q) { return false }
            switch filter {
            case "all": return true
            case "auto": return c.origin == "auto"
            case "catalog": return c.origin == "catalog"
            case "off": return !c.enabled
            default: return c.lastStatus == filter
            }
        }.sorted { ($0.group, $0.name) < ($1.group, $1.name) }
    }
}

/// Lets ⌘Z (Edit › Undo) bring back the last removed company.
struct UndoCatcher: View {
    let onUndo: () -> Void
    var body: some View {
        Button("") { onUndo() }.keyboardShortcut("z").opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
    }
}

struct StatusCell: View {
    let c: Company
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch c.lastStatus {
            case "ok": Chip(text: "\(c.lastFound) job\(c.lastFound == 1 ? "" : "s")", color: .green)
            case "nomatch": Chip(text: "Checked, none right now")
            case "error": Chip(text: "Problem", color: .red)
            case "unsupported": Chip(text: "Can't read", color: .orange)
            default: Chip(text: "Not checked yet")
            }
            if !c.lastNote.isEmpty { Text(c.lastNote).font(.sCaption).foregroundStyle(.secondary).lineLimit(2) }
        }
    }
}

struct EditCompanySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let company: Company
    @State private var name = ""
    @State private var url = ""
    @State private var group = ""

    var body: some View {
        Form {
            TextField("Name", text: $name)
            TextField("Careers link", text: $url)
            TextField("Group", text: $group)
            Text("Tip: paste a link from the company's job listings that contains myworkdayjobs.com, greenhouse.io, lever.co, ashbyhq.com, icims.com, oraclecloud.com, smartrecruiters.com or workable.com — those can always be read.")
                .font(.sCaption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .onAppear { name = company.name; url = company.url; group = company.group }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    model.setCompany(company.id) { c in
                        if normURL(c.url) != normURL(url) { c.ats = ""; c.atsUrl = ""; c.lastStatus = "" }   // new link: detect again
                        c.name = name; c.url = url; c.group = group
                    }
                    dismiss()
                }.disabled(!url.hasPrefix("http") || name.isEmpty)
            }
        }
    }
}

struct AddCompaniesView: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var url = ""
    @State private var testing = false
    @State private var testResult = ""
    @State private var pasted = ""
    @State private var importing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Button { model.page = .companies } label: { Label("Back to My Companies", systemImage: "chevron.left") }
                    .buttonStyle(.link)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Add one company").font(.sTitle3.bold())
                    HStack {
                        TextField("Company name", text: $name).frame(width: 220)
                        TextField("Careers page link (https://…)", text: $url)
                        Button("Test link") {
                            testing = true; testResult = ""
                            Task {
                                let d = await detectATS(url)
                                testResult = d.ats.isEmpty ? "⚠️ " + d.problem : "✓ Works — uses \(d.ats)"
                                testing = false
                            }
                        }.disabled(!url.hasPrefix("http") || testing)
                        Button("Add") {
                            if model.addCompany(name: name, url: url) { model.show("Added \(name)"); name = ""; url = ""; testResult = "" }
                            else { model.show("Enter a new company name and a link starting with https://") }
                        }.buttonStyle(.borderedProminent)
                    }
                    if testing { ProgressView().controlSize(.small) }
                    if !testResult.isEmpty { Text(testResult).font(.sCallout) }
                }
                .padding(16).glassCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Paste a list or import bookmarks").font(.sTitle3.bold())
                    Text("Paste careers links (one per line, optionally \"Name – link\"), or import a bookmarks file from Raindrop, Chrome or Safari.")
                        .foregroundStyle(.secondary)
                    TextEditor(text: $pasted).font(.sCallout.monospaced()).frame(height: 140).scrollContentBackground(.hidden)
                        .padding(6).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                    HStack {
                        Button("Add all") {
                            let n = parseCompanyList(pasted).filter { model.addCompany(name: $0.name, url: $0.url, group: "Imported") }.count
                            model.show("Added \(n) compan\(n == 1 ? "y" : "ies")"); pasted = ""
                        }.disabled(pasted.isEmpty)
                        Button("Import bookmarks file…") { importing = true }
                    }
                }
                .padding(16).glassCard()

                if !model.state.suggestions.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Employers found on job boards").font(.sTitle3.bold())
                        ForEach(model.state.suggestions, id: \.url) { s in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(s.company).bold()
                                    Text("\(s.jobs) matching job(s), e.g. \(s.example) · \(s.ats)").font(.sCaption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Add") { _ = model.addCompany(name: s.company, url: s.url, group: "Found on job boards") }
                            }
                        }
                    }.padding(16).glassCard()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Label("JobPerch adds companies by itself", systemImage: "wand.and.stars").font(.sHeadline)
                    Text("Every day it downloads a shared list of employers that post US remote jobs. A robot checks each one first: its hiring site works, it has several openings, it posts on more than one job board, its listings show pay and pass the scam checks, and its website isn't brand new. Employers you find on job boards are added automatically too. You can change all of this in Settings › Companies & sources.")
                        .foregroundStyle(.secondary)
                }.padding(16).glassCard()
            }
            .padding(20)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.html, .commaSeparatedText, .plainText]) { r in
            guard let u = try? r.get() else { return }
            let scoped = u.startAccessingSecurityScopedResource()
            defer { if scoped { u.stopAccessingSecurityScopedResource() } }
            let text = (try? String(contentsOf: u, encoding: .utf8)) ?? ""
            let n = parseCompanyList(text).filter { model.addCompany(name: $0.name, url: $0.url, group: "Imported") }.count
            model.show("Added \(n) compan\(n == 1 ? "y" : "ies") from \(u.lastPathComponent)")
        }
    }
}

/// Reads company names and links from pasted text, a bookmarks HTML file, or a Raindrop CSV export.
func parseCompanyList(_ text: String) -> [(name: String, url: String)] {
    var out: [(String, String)] = []
    var seen = Set<String>()
    func add(_ name: String, _ url: String) {
        let u = url.trimmingCharacters(in: CharacterSet(charactersIn: " .,;)\"'"))
        guard u.hasPrefix("http"), !seen.contains(normURL(u)) else { return }
        seen.insert(normURL(u))
        var n = unescapeHTML(name).trimmingCharacters(in: CharacterSet(charactersIn: " -–—:|\t"))
        if n.isEmpty || n.hasPrefix("http") { n = nameFromURL(u) }
        out.append((n, u))
    }
    // Bookmarks HTML: <A HREF="...">Name</A>
    let anchors = Rx(#"(?is)<a[^>]+href="([^"]+)"[^>]*>(.*?)</a>"#).allGroups(text)
    if !anchors.isEmpty {
        for g in anchors { add(stripHTML(g[2]), g[1]) }
        return out
    }
    for line in text.components(separatedBy: .newlines) {
        guard let r = line.range(of: #"https?://[^\s,"]+"#, options: .regularExpression) else { continue }
        let url = String(line[r])
        var name = String(line[..<r.lowerBound])
        if name.contains(",") { name = name.components(separatedBy: ",").first(where: { !$0.trimmed.isEmpty && !$0.allSatisfy(\.isNumber) }) ?? name }   // CSV
        add(name, url)
    }
    return out
}

func nameFromURL(_ u: String) -> String {
    guard let host = URL(string: u)?.host else { return u }
    var parts = host.split(separator: ".").map(String.init)
    parts.removeAll { ["www", "careers", "jobs", "job", "apply", "boards", "com", "org", "net", "io", "co", "wd1", "wd3", "wd5", "wd12", "myworkdayjobs", "greenhouse", "lever", "icims"].contains($0) }
    return (parts.first ?? host).capitalized
}

private extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }

/// Shows what JobPerch has found on its own, and lets you look now.
struct DiscoveryPanel: View {
    @Environment(AppModel.self) private var model
    @State private var running = false
    @State private var summary: Discovery.Summary?
    var body: some View {
        let sum = summary ?? Discovery.summary(model.store)
        let auto = model.companies.filter { $0.origin == "auto" }.count
        let shared = model.companies.filter { $0.origin == "catalog" }.count
        HStack(spacing: 14) {
            Image(systemName: "binoculars.fill").font(.sTitle2).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(LinearGradient(colors: [.teal, .blue], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text("Finds companies and job boards on its own").font(.sHeadline)
                Text("\(auto) companies found on job boards · \(shared) from the shared list · \(sum.boards.count) job board\(sum.boards.count == 1 ? "" : "s") found on this Mac · \(sum.checkedCompanies + sum.checkedSites) checked so far")
                    .font(.sCallout).foregroundStyle(.secondary)
                Text(sum.lastRun.map { "Last looked " + $0.formatted(.relative(presentation: .named)) + ". Looks again after your searches." } ?? "Looks after your next search.")
                    .font(.sCaption).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                running = true
                Task {
                    let r = await Discovery.run(model.store, force: true)
                    model.reload(); running = false; summary = Discovery.summary(model.store)
                    model.show(r.companies.isEmpty && r.boards.isEmpty ? "Nothing new this time — it'll keep looking" : "Found \(r.companies.count) companies and \(r.boards.count) job boards")
                }
            } label: {
                if running { ProgressView().controlSize(.small) } else { Label("Look now", systemImage: "sparkle.magnifyingglass") }
            }
            .disabled(running || !model.settings.discoverOnDevice)
            .help(model.settings.discoverOnDevice ? "Look for new companies and job boards now" : "Turned off in Settings › Companies & sources")
        }
        .padding(14).glassCard()
        .task { if summary == nil { summary = Discovery.summary(model.store) } }
    }
}
