import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ScoutCore

@main
struct JobPerchMobile: App {
    @State private var model = MobileModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            MobileHome().environment(model)
                .onChange(of: phase) { _, next in
                    if next == .background { model.store.persist() }
                }
        }
    }
}

@Observable @MainActor
final class MobileModel {
    let store: Store
    let scanner: ScoutCore.Scanner
    var progress = ScanProgress()
    var state = AppState()
    var revision = 0
    var resultRevision = 0
    var results: [Job] = []
    var companies: [Company] = []
    var badges: [Achievement] = []
    var stats: Stats? 
    var matcher: ResumeMatcher?

    init() {
        let data = Store()
        store = data
        scanner = ScoutCore.Scanner(store: data)
        scanner.onChange = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let next = self.scanner.progress
                if self.progress.running && !next.running { self.refresh() }
                if self.progress != next { self.progress = next }
            }
        }
        refresh()
    }

    func refresh(reloadResults: Bool = true) {
        var snapshot = store.state
        let computed = computeStats(snapshot)
        stats = computed
        let earned = achievements(&snapshot, stats: computed)
        if !earned.fresh.isEmpty {
            store.write { _, s, _ in s.unlocked = snapshot.unlocked }
            store.persistSoon()
        }
        badges = earned.all
        let profileChanged = state.resumeProfile != snapshot.resumeProfile
        state = snapshot
        companies = store.companies
        if profileChanged { matcher = snapshot.resumeProfile.map(ResumeMatcher.init) }
        if reloadResults { results = store.results }
        if reloadResults || profileChanged { resultRevision += 1 }
        revision += 1
    }

    func change(_ edit: (inout AppState) -> Void) {
        store.write { _, state, _ in edit(&state) }
        store.persistSoon()
        refresh(reloadResults: false)
    }

    func search(_ settings: ScoutCore.Settings) {
        guard !progress.running, !scanner.progress.running else { return }
        Home.set(settings.homeState)
        store.write { _, state, _ in
            state.settings = settings
        }
        state.settings = store.settings
        store.persistSoon()
        if scanner.start() {
            let next = scanner.progress
            if !next.running { refresh() }
            progress = next
        }
    }

    func setCompanyEnabled(_ id: String, enabled: Bool) {
        guard !progress.running else { return }
        store.write { companies, _, _ in
            if let index = companies.firstIndex(where: { $0.id == id }) { companies[index].enabled = enabled }
        }
        store.persistSoon()
        companies = store.companies
    }

    func addEmployer(name: String, url: String) -> Bool {
        guard !progress.running else { return false }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, let parts = URLComponents(string: cleanURL),
              parts.scheme?.lowercased() == "https", parts.host != nil,
              parts.user == nil, parts.password == nil else { return false }
        let added = store.write { companies, state, _ -> Bool in
            guard !companies.contains(where: { $0.name.caseInsensitiveCompare(cleanName) == .orderedSame || $0.url.caseInsensitiveCompare(cleanURL) == .orderedSame }) else { return false }
            companies.append(Company(id: UUID().uuidString, name: cleanName, group: "Added by me", url: cleanURL))
            state.removed.removeAll { $0 == cleanName.lowercased() || $0 == cleanURL.lowercased() }
            state.counters[Counter.myAdded, default: 0] += 1
            return true
        }
        if added { store.persistSoon(); refresh(reloadResults: false) }
        return added
    }

    func toggleSave(_ job: Job) {
        change { s in
            if s.savedJobs.removeValue(forKey: job.id) == nil {
                s.savedJobs[job.id] = SavedJob(job: job)
                s.counters[Counter.saved, default: 0] += 1
            }
        }
    }
}

private enum SectionChoice: String, CaseIterable, Identifiable {
    case today = "Today", jobs = "Jobs", saved = "Saved", applied = "Applied", badges = "Badges", profile = "Profile"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .today: return "sun.max"
        case .jobs: return "magnifyingglass"
        case .saved: return "bookmark"
        case .applied: return "paperplane"
        case .badges: return "medal"
        case .profile: return "person.crop.circle"
        }
    }
}

private struct MobileHome: View {
    @Environment(\.horizontalSizeClass) private var width
    @Environment(MobileModel.self) private var model
    @State private var section: SectionChoice? = .today

    var body: some View {
        if width == .regular {
            NavigationSplitView {
                List(SectionChoice.allCases, selection: $section) { item in
                    Label(item.rawValue, systemImage: item.icon).tag(item)
                }.navigationTitle("JobPerch")
            } detail: {
                NavigationStack { page(section ?? .jobs) }.id(section)
            }
        } else {
            TabView {
                ForEach(SectionChoice.allCases) { item in
                    NavigationStack { page(item) }
                        .tabItem { Label(item.rawValue, systemImage: item.icon) }
                }
            }
        }
    }

    @ViewBuilder func page(_ item: SectionChoice) -> some View {
        VStack(spacing: 0) {
            if model.progress.running {
                SearchProgressPanel(progress: model.progress, stop: { model.scanner.stop() })
                    .padding(.horizontal, 12).padding(.vertical, 8)
            }
            switch item {
            case .today: MobileTodayPage()
            case .profile: ProfilePage()
            case .badges: BadgePage()
            default: JobsPage(section: item)
            }
        }
    }
}

private struct MobileTodayPage: View {
    @Environment(MobileModel.self) private var model
    var body: some View {
        let stats = model.stats
        let goal = model.state.settings.dailyGoal
        let today = stats?.today ?? 0
        let key = Date().formatted(.iso8601.year().month().day().dateSeparator(.dash))
        let tracked = Array(model.state.tracker.values)
        let upcoming = tracked.filter { $0.interviewAt.map { $0 >= Date() } ?? false }
            .sorted { ($0.interviewAt ?? .distantFuture) < ($1.interviewAt ?? .distantFuture) }
        let offers = tracked.filter { $0.status == "Offer" && $0.offerDeadline != nil }
            .sorted { ($0.offerDeadline ?? .distantFuture) < ($1.offerDeadline ?? .distantFuture) }
        let followups = tracked.filter { $0.needsFollowUp() }.sorted { $0.applied < $1.applied }
        List {
            Section("Daily application goal") {
                Text("\(today) of \(goal) applications").font(.title2.bold())
                if goal > 0 { ProgressView(value: Double(min(today, goal)), total: Double(goal)) }
                Stepper("Goal: \(goal)", value: Binding(get: { model.state.settings.dailyGoal }, set: { n in
                    model.change { $0.settings.dailyGoal = n }
                }), in: 0...50)
                LabeledContent("This week", value: "\(stats?.week ?? 0)")
                LabeledContent("Day streak", value: "\(stats?.streak ?? 0)")
            }
            Section("Energy check-in") {
                Picker("How are you feeling?", selection: Binding(get: { model.state.energyLog[key] ?? 0 }, set: { value in
                    model.change { state in
                        if value == 0 { state.energyLog.removeValue(forKey: key) }
                        else { state.energyLog[key] = value }
                    }
                })) {
                    Text("Not recorded").tag(0)
                    ForEach(1...5, id: \.self) { level in Text(["Fresh", "Good", "Okay", "Tired", "Drained"][level - 1]).tag(level) }
                }
            }
            Section("Coming up") {
                if upcoming.isEmpty && offers.isEmpty && followups.isEmpty { Text("No upcoming deadlines or follow-ups").foregroundStyle(.secondary) }
                ForEach(upcoming, id: \.job.id) { entry in
                    NavigationLink { JobPage(job: entry.job) } label: {
                        VStack(alignment: .leading) {
                            Text("Interview · " + entry.job.company)
                            if let date = entry.interviewAt { Text(date.formatted(date: .abbreviated, time: .shortened)).font(.caption) }
                        }
                    }
                }
                ForEach(offers, id: \.job.id) { entry in
                    NavigationLink { JobPage(job: entry.job) } label: {
                        VStack(alignment: .leading) {
                            Text("Offer · " + entry.job.company)
                            if let date = entry.offerDeadline { Text(date.formatted(date: .abbreviated, time: .omitted)).font(.caption) }
                        }
                    }
                }
                ForEach(followups, id: \.job.id) { entry in
                    NavigationLink { JobPage(job: entry.job) } label: { Label("Follow up · " + entry.job.company, systemImage: "arrow.turn.up.right") }
                }
            }
            Section("Tools") {
                NavigationLink { MobileWeekPage() } label: { Label("Weekly report", systemImage: "chart.bar") }
                NavigationLink { MobileScamPage() } label: { Label("Check a job or offer", systemImage: "checkmark.shield") }
                NavigationLink { MobileCompaniesPage() } label: { Label("Employers & discovery", systemImage: "building.2") }
                NavigationLink { MobileBoardsPage() } label: { Label("Job boards", systemImage: "globe") }
            }
        }.navigationTitle("Today")
    }
}

private struct MobileCompaniesPage: View {
    @Environment(MobileModel.self) private var model
    @State private var query = ""
    @State private var enabledOnly = false
    @State private var name = ""
    @State private var url = ""
    @State private var busy = false
    @State private var message = ""
    var body: some View {
        let companies = model.companies
        let visible = companies.filter { company in
            (!enabledOnly || company.enabled) &&
            (query.isEmpty || company.name.localizedCaseInsensitiveContains(query) || company.group.localizedCaseInsensitiveContains(query))
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        List {
            Section("Discovery") {
                Toggle("Enabled employers only", isOn: $enabledOnly)
                Toggle("Use shared employer catalog", isOn: Binding(get: { model.state.settings.useCatalog }, set: { value in model.change { $0.settings.useCatalog = value } })).disabled(busy || model.progress.running)
                Toggle("Discover new employers on device", isOn: Binding(get: { model.state.settings.discoverOnDevice }, set: { value in model.change { $0.settings.discoverOnDevice = value } })).disabled(busy || model.progress.running)
                Button("Refresh employer catalog") {
                    busy = true
                    Task {
                        let added = await Catalog.refresh(model.store, force: true)
                        model.refresh(reloadResults: false)
                        message = "Catalog refresh returned \(added.count) new employers."
                        busy = false
                    }
                }.disabled(busy || model.progress.running || !model.state.settings.useCatalog)
                Button("Discover employers and boards") {
                    busy = true
                    Task {
                        let found = await Discovery.run(model.store, force: true)
                        model.refresh(reloadResults: false)
                        message = "Discovered \(found.companies.count) employers and \(found.boards.count) boards."
                        busy = false
                    }
                }.disabled(busy || model.progress.running || !model.state.settings.discoverOnDevice)
                if busy { Text("Working…").foregroundStyle(.secondary) }
                if !message.isEmpty { Text(message).font(.caption) }
            }
            Section("Add employer") {
                TextField("Employer name", text: $name)
                TextField("HTTPS careers URL", text: $url).keyboardType(.URL).textInputAutocapitalization(.never)
                Button("Add employer") {
                    if model.addEmployer(name: name, url: url) {
                        message = "Employer added."
                        name = ""; url = ""
                    } else { message = "Enter a unique employer name and valid HTTPS careers URL." }
                }.disabled(busy || model.progress.running || name.isEmpty || url.isEmpty)
            }
            Section("\(visible.count) of \(companies.count) employers") {
                ForEach(visible) { company in
                    NavigationLink {
                        List {
                            Toggle("Include in searches", isOn: Binding(get: {
                                model.companies.first(where: { $0.id == company.id })?.enabled ?? false
                            }, set: { model.setCompanyEnabled(company.id, enabled: $0) })).disabled(model.progress.running || busy)
                            LabeledContent("Industry", value: company.group)
                            LabeledContent("Last matching jobs", value: "\(company.lastFound)")
                            if !company.lastNote.isEmpty { Text(company.lastNote) }
                            if let date = company.lastCheck { LabeledContent("Last checked", value: date.formatted(date: .abbreviated, time: .shortened)) }
                            if let link = URL(string: company.url), link.scheme?.lowercased() == "https" { Link("Open careers site", destination: link) }
                            if !model.progress.running {
                                Section("Matching results") {
                                    ForEach(model.results.filter { $0.company.caseInsensitiveCompare(company.name) == .orderedSame }, id: \.id) { job in
                                        NavigationLink(job.title) { JobPage(job: job) }
                                    }
                                }
                            }
                        }.navigationTitle(company.name)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(company.name).font(.headline)
                            Text(company.group + (company.enabled ? "" : " · Disabled")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Employers")
        .searchable(text: $query, prompt: "Company or industry")
    }
}

private struct MobileBoardsPage: View {
    @Environment(MobileModel.self) private var model
    @State private var sources: [SourceSpec] = []
    @State private var query = ""
    var body: some View {
        List {
            Section {
                Toggle("Search job boards", isOn: Binding(get: { model.state.settings.useFeeds }, set: { value in model.change { $0.settings.useFeeds = value } })).disabled(model.progress.running)
            }
            Section("Sources") {
                ForEach(sources.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }, id: \.name) { source in
                    VStack(alignment: .leading) {
                        Toggle(source.name, isOn: Binding(get: { !model.state.settings.disabledBoards.contains(source.name) }, set: { enabled in
                            model.change { state in
                                state.settings.disabledBoards.removeAll { $0 == source.name }
                                if !enabled { state.settings.disabledBoards.append(source.name) }
                            }
                        })).disabled(model.progress.running)
                        if !source.credentialsConfigured(model.state.settings) { Text("Credentials required").font(.caption).foregroundStyle(.secondary) }
                        if let note = source.note, !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        .navigationTitle("Job boards")
        .searchable(text: $query)
        .task {
            let store = model.store
            sources = await Task.detached(priority: .utility) {
                var seen = Set<String>()
                return Catalog.activeSources(store).filter { seen.insert($0.name).inserted }.sorted { $0.name < $1.name }
            }.value
        }
    }
}

private struct MobileWeekPage: View {
    @Environment(MobileModel.self) private var model
    @State private var report: WeekReport?
    var body: some View {
        List {
            if let report {
                Section { Text(report.headline).font(.headline) }
                Section("This week") {
                    LabeledContent("Applications", value: "\(report.applied)")
                    LabeledContent("Previous week", value: "\(report.appliedBefore)")
                    LabeledContent("Interviews", value: "\(report.interviews)")
                    LabeledContent("Offers", value: "\(report.offers)")
                    LabeledContent("New jobs", value: "\(report.newJobs)")
                    LabeledContent("Scams blocked", value: "\(report.scamsBlocked)")
                    LabeledContent("Follow-ups waiting", value: "\(report.followUpsWaiting)")
                    LabeledContent("Minutes spent", value: "\(report.minutesSpent)")
                }
            } else { Text("Preparing weekly report…") }
        }
        .navigationTitle("Weekly report")
        .task {
            let state = model.state
            let store = model.store
            report = await Task.detached(priority: .utility) { weekReport(state, history: store.history()) }.value
        }
    }
}

private struct MobileScamPage: View {
    @State private var text = ""
    @State private var company = ""
    @State private var link = ""
    @State private var result: JobCheckResult?
    var body: some View {
        Form {
            Section("Job or offer") {
                TextField("Company (optional)", text: $company)
                TextField("Application URL (optional)", text: $link).textInputAutocapitalization(.never)
                TextEditor(text: $text).frame(minHeight: 140)
                Button("Check for scam signs") { result = checkJob(text: text, link: link, company: company) }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && link.isEmpty)
            }
            if let result {
                Section("Assessment") {
                    switch result.verdict {
                    case .empty: Text("Not enough information")
                    case .clear: Text("No obvious scam signs found")
                    case .caution: Text("Use caution").foregroundStyle(.orange)
                    case .danger: Text("High-risk warning").foregroundStyle(.red)
                    }
                    ForEach(result.redFlags, id: \.self) { flag in Label(flag, systemImage: "exclamationmark.triangle") }
                    ForEach(result.goodSigns, id: \.self) { sign in Label(sign, systemImage: "checkmark.circle") }
                    Text("This is a screening aid, not proof that a job is legitimate.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }.navigationTitle("Scam check")
    }
}

private struct JobsPage: View {
    @Environment(MobileModel.self) private var model
    let section: SectionChoice
    @State private var query = ""
    @State private var showingOptions = false
    @State private var bestFirst = false

    @State private var minimum = 0
    @State private var rows: [JobResultIndex.Row] = []
    @State private var index: JobResultIndex?
    @State private var published: Request?
    @State private var lastFilteredQuery = ""
    @State private var indexedRevision = -1
    @State private var filtering = true

    private struct Request: Equatable {
        let revision: Int
        let query: String
        let bestFirst: Bool
        let minimum: Int
        let waiting: Bool
    }

    @MainActor private func update(_ request: Request) async {
        guard !request.waiting else { return }
        filtering = true
        do {
            if !request.query.isEmpty && request.query != lastFilteredQuery { try await Task.sleep(for: .milliseconds(80)) }
            try Task.checkCancellation()
            if indexedRevision != request.revision {
                let source: [Job]
                switch section {
                case .saved: source = model.state.savedJobs.values.sorted { $0.saved > $1.saved }.map(\.job)
                case .applied: source = model.state.tracker.values.sorted { $0.applied > $1.applied }.map(\.job)
                default: source = model.results
                }
                index = JobResultIndex(source, profile: model.state.resumeProfile)
                indexedRevision = request.revision
            }
            guard let index else { return }
            let found = try await index.results(query: request.query, bestFirst: request.bestFirst, minimum: request.minimum)
            try Task.checkCancellation()
            lastFilteredQuery = request.query
            rows = found
            published = request
            filtering = false
        } catch is CancellationError {
            // A newer request owns the progress indicator.
        } catch {
            filtering = false
        }
    }

    var body: some View {
        let waiting = section == .jobs && model.progress.running
        let request = Request(revision: section == .jobs ? model.resultRevision : model.revision, query: query, bestFirst: bestFirst, minimum: minimum, waiting: waiting)
        Group {
        if waiting {
            SearchWaitingView()
        } else {
        List {
            if section == .jobs {
                ScanHeader(showingOptions: $showingOptions)
                SearchResultsActions(directory: model.store.dir, all: model.results,
                                     visible: published == request && !filtering ? rows.map(\.job) : nil)
            }
            if section == .saved {
                NavigationLink { ApplyQueue() } label: { Label("Application queue", systemImage: "list.number") }
            }
            if section == .applied {
                NavigationLink { OfferComparison() } label: { Label("Compare offers", systemImage: "chart.bar") }
            }
            if model.matcher != nil {
                Toggle("Best matches first", isOn: $bestFirst)
                Picker("Minimum match", selection: $minimum) {
                    Text("Any").tag(0)
                    ForEach([50, 60, 70, 75, 80, 90], id: \.self) { Text("\($0)%").tag($0) }
                }
            }
            HStack {
                SearchShortcutsMenu(query: $query)
                Spacer()
                if filtering || published != request {
                    Text("Preparing results…").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(rows.count == 1 ? "1 job" : "\(rows.count) jobs")
                        .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            if !query.isEmpty {
                HStack {
                    Text(verbatim: query).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless).accessibilityLabel("Clear search text")
                }
            }
            if rows.isEmpty && !filtering && published == request {
                if !query.isEmpty || minimum > 0 {
                    Button("Clear search and minimum match") {
                        query = ""
                        minimum = 0
                    }
                }
                ContentUnavailableView(query.isEmpty && minimum == 0 ? "No jobs here yet" : "No matching jobs",
                                       systemImage: section.icon,
                                       description: Text(query.isEmpty && minimum == 0 ? "Start a search in Jobs, then open a listing to save or track it." : "Try fewer filters."))
            }
            ForEach(published == request ? rows : []) { row in
                let job = row.job
                NavigationLink {
                    JobPage(job: job)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(job.title).font(.headline)
                        Text(job.company).font(.subheadline.bold()).foregroundStyle(.teal)
                        Text([job.workMode.rawValue, job.location, job.pay].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            if job.isNew && section == .jobs { Text("NEW").bold().foregroundStyle(.teal) }
                            if job.applyMins > 0 { Label("~\(job.applyMins) min", systemImage: "clock") }
                            if let closes = job.closes {
                                Text(closes < Date() ? "Closed" : "Closes " + closes.formatted(date: .abbreviated, time: .omitted))
                            }
                        }.font(.caption)
                        if let percent = row.percent {
                            Text("\(percent)% résumé match").font(.caption.bold())
                        }
                        if let tracked = model.state.tracker[job.id] {
                            Label(tracked.status, systemImage: "checkmark.circle").font(.caption)
                        }
                    }.padding(.vertical, 4)
                }
                .swipeActions {
                    Button(model.state.savedJobs[job.id] == nil ? "Save" : "Unsave") {
                        model.toggleSave(job)
                    }.tint(.teal)
                }
            }
        }
        .modifier(PullToSearch(enabled: section == .jobs && model.state.settings.pullSearchSensitivity != .off))
        .searchable(text: $query, prompt: "Try is:new has:pay -is:expired")
        }
        }
        .task(id: request) { await update(request) }
        .navigationTitle(section.rawValue)
        .sheet(isPresented: $showingOptions) { SearchOptions(settings: model.store.settings) }
    }
}

private struct PullToSearch: ViewModifier {
    @Environment(MobileModel.self) private var model
    let enabled: Bool
    @State private var confirmSearch = false

    func body(content: Content) -> some View {
        if enabled {
            content.refreshable {
                await MainActor.run {
                    let settings = model.store.settings
                    guard !model.progress.running, !model.scanner.progress.running, settings.pullSearchSensitivity != .off else { return }
                    if settings.pullSearchSensitivity == .standard {
                        model.search(settings)
                    } else {
                        confirmSearch = true
                    }
                }
            }
            .confirmationDialog("Search for jobs again?", isPresented: $confirmSearch, titleVisibility: .visible) {
                Button("Start search") {
                    guard !model.progress.running, !model.scanner.progress.running,
                          model.store.settings.pullSearchSensitivity != .off else { return }
                    model.search(model.store.settings)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("A deliberate pull requires confirmation to prevent accidental searches.")
            }
        } else {
            content
        }
    }
}

private struct ScanHeader: View {
    @Environment(MobileModel.self) private var model
    @Binding var showingOptions: Bool

    var body: some View {
        let p = model.progress
        if !p.running {
            Button { showingOptions = true } label: {
                Label("New job search", systemImage: "slider.horizontal.3")
            }
            if !p.message.isEmpty { Text(p.message).font(.caption) }
            if model.store.settings.pullSearchSensitivity != .off {
                Text("Pull down to search again with your saved options.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct SearchOptions: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var settings: ScoutCore.Settings
    var body: some View {
        NavigationStack {
            Form {
                Section("Work arrangement") {
                    ForEach(WorkMode.allCases, id: \.self) { mode in
                        Toggle(mode.rawValue, isOn: Binding(get: { settings.workModes.contains(mode) }, set: { enabled in
                            if enabled { settings.workModes.insert(mode) } else { settings.workModes.remove(mode) }
                        }))
                    }
                    NavigationLink {
                        SearchStatesPage(settings: $settings)
                    } label: {
                        LabeledContent("Search states", value: settings.searchStates.count == 1
                            ? settings.searchStateName : "\(settings.searchStates.count) selected")
                    }
                }
                Section("Search presets") {
                    Menu("Apply search preset") {
                        ForEach(JobSearchPreset.allCases) { preset in
                            Button(preset.title) { preset.apply(to: &settings) }
                        }
                    }
                    Text("Changes only the indicated options; your other filters stay unchanged.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Preferences") {
                    Picker("Pull to search", selection: $settings.pullSearchSensitivity) {
                        Text("Off").tag(PullSearchSensitivity.off)
                        Text("Standard · immediate").tag(PullSearchSensitivity.standard)
                        Text("Deliberate · confirm").tag(PullSearchSensitivity.deliberate)
                        Text("Extra firm · confirm").tag(PullSearchSensitivity.extraFirm)
                    }
                    Picker("Posted within", selection: $settings.days) {
                        ForEach(Array(Set([1, 3, 7, 14, 30, 90, 365, settings.days])).sorted(), id: \.self) { days in
                            Text(days == 365 ? "Any time" : "\(days) days").tag(days)
                        }
                    }
                    Picker("Search speed", selection: $settings.searchSpeed) {
                        Text("Gentle").tag("gentle")
                        Text("Normal").tag("normal")
                        Text("Fast").tag("fast")
                    }
                    Toggle("Require listed pay", isOn: $settings.requirePay)
                    Toggle("Include senior roles", isOn: $settings.includeSenior)
                    Toggle("Entry level only", isOn: $settings.searchEntryLevelOnly)
                    NavigationLink("Job types (\(settings.categories.count))") {
                        MobileJobTypes(settings: $settings)
                    }
                }
                Section("Advanced search") {
                    NavigationLink("Sources, pay, schedules and benefits") {
                        MobileAdvancedSearch(settings: $settings)
                    }
                }
                Button(settings.searchButtonTitle) { model.search(settings); dismiss() }
                    .disabled(settings.workModes.isEmpty || (settings.categories.isEmpty && settings.extraKeywords.isEmpty) || (!settings.useSaved && !settings.useFeeds))
            }
            .navigationTitle("Search options")
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}

private struct MobileAdvancedSearch: View {
    @Binding var settings: ScoutCore.Settings
    var body: some View {
        Form {
            Section("Sources and safety") {
                Toggle("Company career sites", isOn: $settings.useSaved)
                Toggle("Job boards", isOn: $settings.useFeeds)
                Toggle("Recheck all employers", isOn: $settings.recheckAll)
                Toggle("Require direct application link", isOn: $settings.requireDirectLink)
                Toggle("Require known posting date", isOn: $settings.requirePostingDate)
                Picker("Scam screening", selection: $settings.scamLevel) {
                    Text("Relaxed").tag("relaxed")
                    Text("Normal").tag("normal")
                    Text("Strict").tag("strict")
                }
            }
            Section("Pay and requirements") {
                Text(settings.minPayHourly == 0 ? "Any hourly pay" : "Minimum $\(Int(settings.minPayHourly))/hr")
                Slider(value: $settings.minPayHourly, in: 0...100, step: 1)
                Toggle("Hide degree-required jobs", isOn: $settings.hideDegreeRequired)
                Toggle("Equipment provided", isOn: $settings.searchEquipmentProvided)
                Toggle("Hide remote jobs requiring in-person attendance", isOn: $settings.searchNoInPerson)
            }
            Section("Posting phrases") {
                TextField("Required phrases", text: $settings.requiredPostingPhrases, axis: .vertical)
                Toggle("Match all required phrases", isOn: $settings.matchAllPostingPhrases)
                TextField("Excluded phrases", text: $settings.excludedPostingPhrases, axis: .vertical)
                Text("Separate phrases with commas or semicolons.").font(.caption)
            }
            Section("Title keywords") {
                TextField("Extra title keywords", text: Binding(get: { settings.extraKeywords.joined(separator: ", ") }, set: { settings.extraKeywords = $0.components(separatedBy: ",") }))
                TextField("Excluded title keywords", text: Binding(get: { settings.excludeWords.joined(separator: ", ") }, set: { settings.excludeWords = $0.components(separatedBy: ",") }))
            }
            Section("Employment, benefits and schedule") {
                NavigationLink("Employment types (\(settings.searchEmploymentTypes.count))") {
                    MobileSearchChoices(title: "Employment types", options: ["Full-time", "Part-time", "Contract", "Temporary", "Seasonal", "Not stated"], selected: $settings.searchEmploymentTypes)
                }
                NavigationLink("Required benefits (\(settings.searchRequiredBenefits.count))") {
                    MobileSearchChoices(title: "Required benefits", options: ["Health insurance", "Dental", "Vision", "401(k)", "Paid time off", "Paid training", "Tuition help", "Sign-on bonus", "Bonuses", "Home office stipend", "Paid weekly", "Parental leave", "Employee perks"], selected: $settings.searchRequiredBenefits)
                }
                NavigationLink("Schedules (\(settings.searchSchedules.count))") {
                    MobileSearchChoices(title: "Schedules", options: ["Monday–Friday", "Day shift", "Evening shift", "Night shift", "Overnight shift", "Swing shift", "Flexible schedule", "Weekends", "Rotating shifts", "On call"], selected: $settings.searchSchedules)
                }
            }
        }
        .navigationTitle("Advanced search")
    }
}

private struct MobileSearchChoices: View {
    let title: String
    let options: [String]
    @Binding var selected: [String]
    var body: some View {
        List {
            Button("Clear selection") { selected = [] }
            ForEach(options, id: \.self) { option in
                Toggle(option, isOn: Binding(get: { selected.contains(option) }, set: { enabled in
                    if enabled && !selected.contains(option) { selected.append(option) }
                    if !enabled { selected.removeAll { $0 == option } }
                }))
            }
        }
        .navigationTitle(title)
    }
}

private struct MobileJobTypes: View {
    @Binding var settings: ScoutCore.Settings
    @State private var query = ""
    @State private var selectedOnly = false

    var body: some View {
        let selected = Set(settings.categories)
        let matches = Categories.matchingSearchCategories(query)
        let visible = Set(selectedOnly ? matches.filter { selected.contains($0) } : matches)
        List {
            Section("Job type presets") {
                Menu("Choose job types") {
                    ForEach(JobTypePreset.allCases) { preset in
                        Button(preset.title) { preset.apply(to: &settings) }
                    }
                }
                Toggle("Selected only", isOn: $selectedOnly)
                Button("Select visible") {
                    settings.categories = Categories.updatingSelection(settings.categories, categories: Array(visible), enabled: true)
                }.disabled(visible.isEmpty)
                Button("Clear visible") {
                    settings.categories = Categories.updatingSelection(settings.categories, categories: Array(visible), enabled: false)
                }.disabled(visible.isEmpty)
            }
            ForEach(Categories.searchGroups.map(\.name), id: \.self) { name in
                if let group = Categories.searchGroups.first(where: { $0.name == name }) {
                    let types = group.categories.filter { visible.contains($0) }
                    if !types.isEmpty {
                        Section(name) {
                            ForEach(types, id: \.self) { type in
                                Toggle(type, isOn: Binding(get: { settings.categories.contains(type) }, set: { enabled in
                                    settings.categories = Categories.updatingSelection(settings.categories, categories: [type], enabled: enabled)
                                }))
                            }
                        }
                    }
                }
            }
            if visible.isEmpty { Text("No matching job types").foregroundStyle(.secondary) }
        }
        .navigationTitle("Job types")
        .searchable(text: $query, prompt: "Job type or keyword")
    }
}

private struct SearchStatesPage: View {
    @Binding var settings: ScoutCore.Settings
    @State private var query = ""

    var body: some View {
        let selected = settings.searchStates
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = usStates.filter { state in
            term.isEmpty || state.name.localizedCaseInsensitiveContains(term) || state.code.lowercased() == term.lowercased()
        }
        List {
            Section {
                Picker("Primary state", selection: $settings.homeState) {
                    ForEach(usStates.filter { selected.contains($0.code) }, id: \.code) { state in
                        Text(state.name).tag(state.code)
                    }
                }
                Button("Keep only \(settings.searchStateName)") {
                    let primary = settings.homeState
                    settings.setSearchStates([primary])
                    query = ""
                }.disabled(selected.count == 1)
            } footer: {
                Text("Search across selected states. Some sources use only the primary state. Keep at least one state selected.")
            }
            Section("\(selected.count) selected") {
                if shown.isEmpty { Text("No matching states").foregroundStyle(.secondary) }
                ForEach(shown, id: \.code) { state in
                    let checked = selected.contains(state.code)
                    Button {
                        var next = settings.searchStates
                        if next.contains(state.code) { next.remove(state.code) }
                        else { next.insert(state.code) }
                        settings.setSearchStates(next)
                    } label: {
                        HStack {
                            Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                            Text(state.name).foregroundStyle(.primary)
                            Spacer()
                            Text(state.code).foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }
                    .accessibilityValue(checked ? "Selected" : "Not selected")
                    .disabled(checked && selected.count == 1)
                }
            }
        }
        .navigationTitle("Search states")
        .searchable(text: $query, prompt: "State name or abbreviation")
    }
}

private struct JobPage: View {
    @Environment(MobileModel.self) private var model
    let job: Job
    var queued = false
    @State private var editing = false
    var body: some View {
        List {
            Section {
                Text(job.title).font(.title2.bold())
                Text(job.company).font(.headline).foregroundStyle(.teal)
                Text([job.workMode.rawValue, job.location, job.pay].filter { !$0.isEmpty }.joined(separator: " · "))
                if !job.scope.isEmpty && job.scope != job.location {
                    Label(job.scope, systemImage: "map").font(.subheadline)
                }
                if let url = URL(string: job.applyURL), applicationBrowserURLAllowed(url) {
                    MobileApplicationLink("Apply · \(job.company) · \(url.host ?? job.company)", url: url)
                    Link(destination: url) { Label("Open in external browser", systemImage: "arrow.up.right.square") }
                } else {
                    Text("No supported HTTPS link available.").foregroundStyle(.secondary)
                }
                Button(model.state.savedJobs[job.id] == nil ? "Save job" : "Remove from saved") {
                    model.toggleSave(job)
                }
                if let tracked = model.state.tracker[job.id] {
                    Button("Edit application · \(tracked.status)") { editing = true }
                    if !tracked.notes.isEmpty { Text(tracked.notes) }
                    if let date = tracked.interviewAt { Text("Interview \(date.formatted())") }
                } else {
                    Button("Mark as applied") {
                        model.change { s in
                            s.applied[job.id] = Date()
                            s.tracker[job.id] = Tracked(job: job)
                            if queued { s.bump(Counter.applyModeRuns) }
                        }
                    }
                }
            }
            Section("Application tools") {
                NavigationLink("Cover note and answers") { ApplicationDrafts(job: job) }
                NavigationLink("Prepare for interview") { PracticePage(job: job) }
                DisclosureGroup("Research \(job.company)") {
                    let links = companyResearchLinks(job.company)
                    ForEach(links.indices, id: \.self) { i in
                        if let url = URL(string: links[i].url) {
                            MobileApplicationLink(links[i].label, url: url)
                        }
                    }
                }
            }
            if let match = model.matcher?.match(job) {
                Section("\(match.percent)% résumé match") {
                    ForEach(match.good, id: \.self) { Text($0) }
                    ForEach(match.gaps, id: \.self) { Label($0, systemImage: "questionmark.circle") }
                }
            }
            if let hint = ghostHint(job) { Text(hint).foregroundStyle(.secondary) }
            Section("About the role") {
                Text(job.summary.isEmpty ? job.snippet : job.summary)
                ForEach(job.asks, id: \.self) { Text($0) }
            }
        }
        .navigationTitle("Job details")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editing) {
            if let tracked = model.state.tracker[job.id] { TrackerEditor(record: tracked) }
        }
    }
}

private struct TrackerEditor: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var record: Tracked
    @State private var confirm = false
    var body: some View {
        NavigationStack {
            Form {
                Picker("Status", selection: $record.status) {
                    ForEach(["Applied", "Interview", "Offer", "Rejected", "Withdrew"], id: \.self) { Text($0) }
                }
                TextField("Notes", text: $record.notes, axis: .vertical)
                Toggle("Followed up", isOn: $record.followedUp)
                OptionalDay(title: "Follow-up date", date: $record.followUp)
                if record.status == "Offer" || !record.offerPay.isEmpty || record.offerDeadline != nil || record.offerStart != nil {
                    Section("Offer") {
                        TextField("Offered pay", text: $record.offerPay)
                        OptionalDay(title: "Start date", date: $record.offerStart)
                        OptionalDay(title: "Decision deadline", date: $record.offerDeadline)
                    }
                }
                Toggle("Schedule interview", isOn: Binding(get: { record.interviewAt != nil }, set: {
                    record.interviewAt = $0 ? Date() : nil
                }))
                if let date = Binding($record.interviewAt) {
                    DatePicker("Interview", selection: date)
                    Stepper("Length: \(record.interviewMinutes) minutes", value: $record.interviewMinutes, in: 15...480, step: 15)
                    TextField("Meeting link", text: $record.interviewLink).keyboardType(.URL).textInputAutocapitalization(.never)
                    CalendarExport(record: record)
                }
                Button("Remove application", role: .destructive) { confirm = true }
                    .confirmationDialog("Remove this application and its notes?", isPresented: $confirm, titleVisibility: .visible) {
                        Button("Remove", role: .destructive) {
                            model.change { s in
                                s.tracker[record.job.id] = nil
                                s.applied[record.job.id] = nil
                            }
                            dismiss()
                        }
                    }
            }
            .navigationTitle("Application")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        record.updated = Date()
                        model.change { $0.tracker[record.job.id] = record }
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct BadgePage: View {
    @Environment(MobileModel.self) private var model
    @State private var mode = "All"
    @State private var group = ""
    @State private var query = ""
    var body: some View {
        let earned = model.badges.filter { $0.unlocked != nil }
        List {
            Section {
                Picker("Category", selection: $group) {
                    Text("All categories").tag("")
                    ForEach(achievementGroups, id: \.self) { Text($0).tag($0) }
                }
                Picker("Show badges", selection: $mode) {
                    ForEach(["All", "Next up", "One away", "Earned"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                ProgressView("\(earned.count) of \(model.badges.count) earned", value: Double(earned.count), total: Double(max(1, model.badges.count)))
            }
            let candidates = searchBadges(model.badges.filter { group.isEmpty || $0.group == group }, query: query)
            let visible = visibleBadges(candidates)
            if visible.isEmpty { Text("No badges match these filters.").foregroundStyle(.secondary) }
            ForEach(visible) { badge in
                VStack(alignment: .leading, spacing: 6) {
                    Label(badge.name, systemImage: badge.unlocked == nil ? badge.icon : "checkmark.seal.fill")
                        .font(.headline)
                    Text(badge.desc).font(.subheadline)
                    if let date = badge.unlocked {
                        Text("Earned \(date.formatted(date: .abbreviated, time: .omitted))").foregroundStyle(.teal)
                    } else {
                        ProgressView(value: Double(min(badge.have, badge.goal)), total: Double(badge.goal))
                        Text("\(badge.have) of \(badge.goal) · \(max(0, badge.goal - badge.have)) left").font(.caption.monospacedDigit())
                    }
                }.padding(.vertical, 4)
            }
        }.navigationTitle("Badges")
            .searchable(text: $query, prompt: "Search badges")
    }

    private func visibleBadges(_ badges: [Achievement]) -> [Achievement] {
        switch mode {
        case "Next up": return nextMilestones(badges, limit: 8)
        case "Earned": return badges.filter { $0.unlocked != nil }.sorted { ($0.unlocked ?? .distantPast) > ($1.unlocked ?? .distantPast) }
        case "One away": return badges.filter(\.oneAway)
        default: return badges
        }
    }
}

private struct ProfilePage: View {
    @Environment(MobileModel.self) private var model
    @State private var draft = ""
    var body: some View {
        Form {
            NavigationLink("Application browser and history") { MobileBrowserPreferences() }
            if let profile = model.state.resumeProfile {
                Section("Current match profile") {
                    Text(profile.categories.joined(separator: " · "))
                    Text(profile.skills.joined(separator: ", "))
                    Button("Remove profile", role: .destructive) {
                        model.change { s in
                            s.resumeProfile = nil
                            s.resumeSkills = []
                            s.resumeName = ""
                        }
                    }
                }
            }
            Section("Paste résumé text") {
                TextEditor(text: $draft).frame(minHeight: 170)
                Button("Build match profile") {
                    let profile = resumeProfile(draft)
                    model.change { s in
                        s.resumeProfile = profile
                        s.resumeSkills = profile.skills
                        s.resumeName = "Pasted résumé"
                        s.counters[Counter.resume] = 1
                    }
                    draft = ""
                }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text("Matching runs on this device. Only the extracted profile is saved. Jobs and progress stay on this device.").font(.footnote)
            }
            Text("JobPerch \(AppInfo.version)")
        }.navigationTitle("Profile")
    }
}

private struct ApplyQueue: View {
    @Environment(MobileModel.self) private var model
    var body: some View {
        let jobs = model.state.savedJobs.values.filter {
            let job = $0.job
            guard model.state.applied[job.id] == nil, model.state.tracker[job.id] == nil,
                  job.closes.map({ $0 >= Date() }) ?? true, let url = URL(string: job.applyURL) else { return false }
            return applicationBrowserURLAllowed(url)
        }.sorted { $0.saved < $1.saved }
        List {
            Text("Saved jobs with supported links, oldest first. Mark each one applied after submitting to remove it from the queue.")
                .font(.footnote).foregroundStyle(.secondary)
            if jobs.isEmpty { ContentUnavailableView("Queue empty", systemImage: "checkmark.circle") }
            ForEach(jobs, id: \.job.id) { saved in
                NavigationLink { JobPage(job: saved.job, queued: true) } label: {
                    VStack(alignment: .leading) {
                        Text(saved.job.title).font(.headline)
                        Text(saved.job.company).foregroundStyle(.teal)
                    }
                }
            }
        }.navigationTitle("To apply · \(jobs.count)")
    }
}

private struct ApplicationDrafts: View {
    @Environment(MobileModel.self) private var model
    let job: Job
    @State private var copied = ""
    @State private var cover = ""
    var body: some View {
        let settings = model.state.settings
        let context = AnswerContext(job: job, profile: model.state.resumeProfile, details: settings.myDetails)
        List {
            Text("Review every draft for accuracy before copying. Cover edits last until you leave this page. Saved answer templates apply to every job.")
                .font(.footnote).foregroundStyle(.secondary)
            Section("Cover note") {
                TextEditor(text: $cover).frame(minHeight: 220)
                Button(copied == "cover" ? "Copied" : "Copy cover note") {
                    UIPasteboard.general.string = cover
                    copied = "cover"
                    model.change { $0.bump(Counter.coverNotes) }
                }.disabled(cover.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Section("Common questions") {
                ForEach(applicationQuestions) { question in
                    DisclosureGroup(question.question) {
                        let answer = fillAnswer(question, saved: settings.answers[question.key], context)
                        Text(answer).textSelection(.enabled)
                        Button(copied == question.key ? "Copied" : "Copy answer") {
                            UIPasteboard.general.string = answer
                            copied = question.key
                        }
                        NavigationLink("Edit reusable template") {
                            AnswerEditor(question: question, draft: settings.answers[question.key] ?? question.draft)
                        }
                    }
                }
            }
        }
        .navigationTitle("Drafts")
        .task(id: job.id) {
            if cover.isEmpty { cover = applicationCoverNote(job, details: settings.myDetails, resumeSkills: model.state.resumeSkills) }
        }
    }
}

private struct AnswerEditor: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let question: ApplicationQuestion
    @State var draft: String
    var body: some View {
        Form {
            Text(question.question)
            TextEditor(text: $draft).frame(minHeight: 220)
            Text("Use {company} and {title} for the current listing.").font(.footnote)
            Button("Restore default") { draft = question.draft }
        }.navigationTitle("Answer template")
            .toolbar {
                Button("Save") {
                    let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    model.change { $0.settings.answers[question.key] = value.isEmpty || value == question.draft ? nil : value }
                    dismiss()
                }
            }
    }
}

private struct PracticePage: View {
    @Environment(MobileModel.self) private var model
    let job: Job
    @State private var counted = false
    var body: some View {
        List {
            Section("Practice questions") {
                ForEach(InterviewPrep.questions(category: job.category), id: \.self) { Text($0) }
            }
            Section("Before you join") {
                ForEach(InterviewPrep.checklist, id: \.self) { Text($0) }
            }
        }.navigationTitle("Interview prep")
            .onAppear {
                guard !counted else { return }
                counted = true
                model.change { $0.bump(Counter.prepOpened) }
            }
    }
}

private struct OptionalDay: View {
    let title: String
    @Binding var date: Date?
    var body: some View {
        Toggle(title, isOn: Binding(get: { date != nil }, set: { date = $0 ? Date() : nil }))
        if let value = Binding($date) { DatePicker(title, selection: value) }
    }
}

private struct CalendarExport: View {
    let record: Tracked
    @State private var exporting = false
    @State private var error = ""
    private struct Event: FileDocument {
        static var readableContentTypes: [UTType] { [UTType(filenameExtension: "ics") ?? .plainText] }
        let text: String
        init(_ text: String) { self.text = text }
        init(configuration: ReadConfiguration) throws {
            text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
        }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
            FileWrapper(regularFileWithContents: Data(text.utf8))
        }
    }
    var body: some View {
        if let event = interviewICS(record) {
            Button("Export calendar invitation") { exporting = true }
                .fileExporter(isPresented: $exporting, document: Event(event), contentType: UTType(filenameExtension: "ics") ?? .plainText, defaultFilename: "Interview.ics") { result in
                    if case .failure(let failure) = result { error = failure.localizedDescription }
                }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
        }
    }
}

private struct OfferComparison: View {
    @Environment(MobileModel.self) private var model
    var body: some View {
        let offers = model.state.tracker.values.filter { $0.status == "Offer" }.sorted { $0.applied > $1.applied }
        List {
            if offers.isEmpty {
                ContentUnavailableView("No offers yet", systemImage: "doc.text", description: Text("Set an application’s status to Offer and enter the offered pay."))
            } else {
                ForEach(compareOffers(offers, profile: model.state.resumeProfile)) { row in
                    Section(row.label) {
                        ForEach(offers.indices, id: \.self) { i in
                            LabeledContent(offers[i].job.company, value: row.values[i])
                                .fontWeight(row.best.contains(i) ? .bold : .regular)
                        }
                    }
                }
            }
        }.navigationTitle("Compare offers")
    }
}
