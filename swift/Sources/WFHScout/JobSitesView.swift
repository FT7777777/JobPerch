import SwiftUI
import ScoutCore

/// Opens job sites JobPerch can't read, already searched for your keywords.
struct JobSitesView: View {
    @Environment(AppModel.self) private var model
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
                    QuickTopicsEditor()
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
                Text("Tip: jobs you find on these sites can be tracked too — add the company under Add Companies and JobPerch will check it on every search.")
                    .font(.sCaption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
    }

    private func open(_ site: JobSite, _ q: String, _ days: Int) {
        model.open(site.searchURL(q, days, model.settings.workModes, state: model.settings.searchStateName, states: model.settings.searchStateNames))
        model.tally(Counter.sitesOpened)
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

/// One editable set of topics feeds every site on this page.
struct QuickTopicsEditor: View {
    @Environment(AppModel.self) private var model
    @State private var newTopic = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Search topics").font(.sHeadline)
            Text("Choose a topic, then open one site, the top five or all sites.").font(.sCaption).foregroundStyle(.secondary)
            FlowLayout(spacing: 6) {
                ForEach(model.settings.quickTopics, id: \.self) { t in
                    HStack(spacing: 4) {
                        Button(t) { var x = model.settings; x.siteKeywords = t; model.settings = x }
                            .buttonStyle(.plain)
                            .fontWeight(model.settings.siteKeywords == t ? .bold : .regular)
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
    }
    private func add() {
        let t = newTopic.trimmingCharacters(in: .whitespaces).lowercased()
        guard !t.isEmpty, !model.settings.quickTopics.contains(t) else { return }
        var x = model.settings; x.quickTopics.append(t); model.settings = x; newTopic = ""
    }
}
