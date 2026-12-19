import SwiftUI
import UIKit
import UserNotifications
import UniformTypeIdentifiers
import ScoutCore

@main
struct JobPerchMobile: App {
    @State private var model = MobileModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            MobileHome().environment(model)
                .overlay(alignment: .top) {
                    VStack(spacing: 6) {
                        if let message = model.completionMessage {
                            Button { model.completionMessage = nil } label: {
                                Label(message, systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.bold()).padding(12)
                                    .background(.regularMaterial, in: Capsule())
                            }.accessibilityHint("Dismiss search summary")
                        }
                        if let message = model.achievementMessage {
                            Button { model.achievementMessage = nil } label: {
                                Label(message, systemImage: "trophy.fill")
                                    .font(.subheadline.bold()).padding(12)
                                    .background(.regularMaterial, in: Capsule())
                            }.accessibilityHint("Dismiss achievement notification")
                        }
                    }.padding(.top, 8)
                }
                .onChange(of: phase) { _, next in
                    if next == .background { model.store.persist() }
                }
        }
    }
}

@Observable @MainActor
final class MobileModel {
    let store: Store
    let checklist: ApplicationChecklistStore
    var alertMatches: AlertMatches?
    private var alertTask: Task<Void, Never>?
    var completionMessage: String?
    var achievementMessage: String?
    var dataBusy = false
    @ObservationIgnored private var achievementTask: Task<Void, Never>?
    @ObservationIgnored private var checkedKeys = Set<Int>()
    private var permission: Task<Bool, Never>?
    let scanner: ScoutCore.Scanner
    var progress = ScanProgress()
    var state = AppState()
    var revision = 0
    var hiddenIDs = Set<String>()
    var newCount = 0
    var resultRevision = 0
    var comparison: [Job] = []
    var results: [Job] = []
    var companies: [Company] = []
    var badges: [Achievement] = []
    var stats: Stats? 
    var matcher: ResumeMatcher?

    init() {
        let data = Store()
        store = data
        checklist = ApplicationChecklistStore(directory: data.dir)
        scanner = ScoutCore.Scanner(store: data)
        UNUserNotificationCenter.current().delegate = SearchNotificationPresenter.shared
        scanner.onSearchEnd = { [weak self] summary, _ in
            guard let summary else { return }
            Task { @MainActor in await self?.announce(summary) }
        }
        scanner.onChange = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let next = self.scanner.progress
                if self.progress.running && !next.running {
                    self.refresh()
                    let cache = self.store.dir.appendingPathComponent("cache")
                    Task.detached(priority: .utility) { Net.pruneCache(in: cache) }
                }
                if self.progress != next { self.progress = next }
            }
        }
        refresh(announceAchievements: false)
        let cache = data.dir.appendingPathComponent("cache")
        Task.detached(priority: .utility) { Net.pruneCache(in: cache) }
    }

    func refresh(reloadResults: Bool = true, announceAchievements: Bool = true) {
        var snapshot = store.state
        let computed = computeStats(snapshot)
        stats = computed
        let earned = achievements(&snapshot, stats: computed)
        if !earned.fresh.isEmpty {
            store.write { _, s, _ in s.unlocked = snapshot.unlocked }
            store.persistSoon()
            if announceAchievements, let first = earned.fresh.first {
                achievementTask?.cancel()
                let count = earned.fresh.count
                achievementMessage = count == 1 ? "Achievement earned: " + first.name : "\(count) achievements earned"
                achievementTask = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(5)); self?.achievementMessage = nil } catch {}
                }
            }
        }
        badges = earned.all
        let profileChanged = state.resumeProfile != snapshot.resumeProfile
        let updateAlerts = reloadResults || profileChanged || state.settings.alerts != snapshot.settings.alerts
            || state.applied != snapshot.applied || state.hidden != snapshot.hidden
            || Set(state.tracker.keys) != Set(snapshot.tracker.keys)
        state = snapshot
        companies = store.companies
        if profileChanged { matcher = snapshot.resumeProfile.map(ResumeMatcher.init) }
        if reloadResults { results = store.results }
        let hiddenChanged = hiddenIDs != Set(snapshot.hidden.keys)
        if reloadResults || hiddenChanged {
            hiddenIDs = Set(snapshot.hidden.keys)
            newCount = results.reduce(0) { sum, job in
                sum + (job.isNew && !hiddenIDs.contains(job.id) ? 1 : 0)
            }
        }
        if reloadResults || profileChanged { resultRevision += 1 }
        revision += 1
        if updateAlerts { refreshAlerts() }
    }

    private func refreshAlerts() {
        alertTask?.cancel()
        alertMatches = nil
        let jobs = results, alerts = state.settings.alerts, profileMatcher = matcher
        let excluded = Set(state.hidden.keys).union(state.applied.keys).union(state.tracker.keys)
        let work = Task.detached(priority: .utility) {
            AlertMatches(jobs: jobs, alerts: alerts, excluding: excluded) { profileMatcher?.match($0).percent }
        }
        alertTask = Task { [weak self] in
            let value = await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
            guard !Task.isCancelled else { return }
            self?.alertMatches = value
        }
    }

    func change(_ edit: (inout AppState) -> Void) {
        guard !dataBusy else { return }
        store.write { _, state, _ in edit(&state) }
        store.persistSoon()
        refresh(reloadResults: false)
    }

    func noteCheck(key: Int, scam: Bool) {
        guard !dataBusy, checkedKeys.insert(key).inserted else { return }
        change { state in
            state.bump(Counter.jobChecks)
            if scam { state.bump(Counter.scamsCaught) }
        }
    }

    func makeBackup() async throws -> Data {
        guard !dataBusy, !scanner.progress.running else { throw CocoaError(.fileWriteUnknown) }
        dataBusy = true
        defer { dataBusy = false }
        let store = self.store
        guard let data = await Task.detached(priority: .utility, operation: { store.backup() }).value else {
            throw CocoaError(.fileWriteUnknown)
        }
        return data
    }

    func restoreBackup(from url: URL) async throws {
        guard !dataBusy, !scanner.progress.running else { throw CocoaError(.fileReadUnknown) }
        dataBusy = true
        defer { dataBusy = false }
        let store = self.store
        try await Task.detached(priority: .utility) {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            try store.restore(Data(contentsOf: url, options: .mappedIfSafe))
        }.value
        comparison = []
        achievementTask?.cancel()
        achievementMessage = nil
        completionMessage = nil
        refresh(announceAchievements: false)
    }

    private func announce(_ summary: SearchSummary) async {
        let settings = store.settings
        guard settings.notify && settings.notifySearchDone else { return }
        if await permission?.value == true {
            do {
                try await UNUserNotificationCenter.current().add(summary.request(sound: settings.notifySound))
                return
            } catch { /* Fall back to the in-app summary below. */ }
        }
        completionMessage = summary.message
        try? await Task.sleep(for: .seconds(5))
        if completionMessage == summary.message { completionMessage = nil }
    }

    func search(_ settings: ScoutCore.Settings) {
        guard !dataBusy, !progress.running, !scanner.progress.running else { return }
        Home.set(settings.homeState)
        store.write { _, state, _ in
            state.settings = settings
        }
        state.settings = store.settings
        store.persistSoon()
        completionMessage = nil
        if settings.notify && settings.notifySearchDone {
            permission = Task {
                let center = UNUserNotificationCenter.current()
                return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            }
        }
        if scanner.start() {
            let next = scanner.progress
            if !next.running { refresh() }
            progress = next
        }
    }

    func setCompanyEnabled(_ id: String, enabled: Bool) {
        guard !dataBusy, !progress.running else { return }
        store.write { companies, _, _ in
            if let index = companies.firstIndex(where: { $0.id == id }) { companies[index].enabled = enabled }
        }
        store.persistSoon()
        companies = store.companies
    }

    func addEmployer(name: String, url: String) -> Bool {
        guard !dataBusy, !progress.running else { return false }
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

private typealias SectionChoice = PerchPage

private struct MobileHome: View {
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.colorScheme) private var scheme
    @Environment(MobileModel.self) private var model
    @AppStorage("JobPerch.rememberSidebarTab") private var rememberTab = true
    @AppStorage("JobPerch.lastSidebarTab") private var lastTab = ""
    @State private var section: SectionChoice? = .today
    @State private var settingsOpen = false
    @State private var column: NavigationSplitViewColumn = .detail
    @State private var started = false

    var body: some View {
        let settings = model.state.settings
        let override = perchAppearanceScheme(settings.appearance)
        let accent = appAccent(settings.accent, scheme: override ?? scheme)
        NavigationSplitView(preferredCompactColumn: $column) {
            List(selection: $section) {
                ForEach(PerchPage.groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.items) { item in
                            NavigationLink(value: item) {
                                Label {
                                    Text(item.navigationTitle).fontWeight(section == item ? .semibold : .regular)
                                } icon: {
                                    Image(systemName: item.icon).foregroundStyle(.white)
                                        .frame(width: 30, height: 30)
                                        .background(item.color.gradient, in: RoundedRectangle(cornerRadius: 8))
                                }
                            }.badge(count(item))
                                .accessibilityAddTraits(section == item ? .isSelected : [])
                        }
                    }
                }
                Section {
                    if let stats = model.stats {
                        Button { section = .today; column = .detail } label: {
                            PerchProgressSummary(today: stats.today, week: stats.week, goal: settings.dailyGoal, streak: stats.streak)
                        }.buttonStyle(.plain)
                    }
                    Button { settingsOpen = true } label: { Label("Settings", systemImage: "gearshape") }
                }
            }.navigationTitle("JobPerch").navigationBarTitleDisplayMode(.inline)
        } detail: {
            NavigationStack {
                VStack(spacing: 0) {
                    if model.progress.running {
                        SearchProgressPanel(progress: model.progress, stop: { model.scanner.stop() })
                            .padding(.horizontal, 12).padding(.vertical, 8)
                    }
                    page(section ?? .today)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .principal) {
                                let item = section ?? .today
                                HStack(spacing: 8) {
                                    Image(systemName: item.icon).foregroundStyle(.white)
                                        .frame(width: 30, height: 30).background(item.color.gradient, in: RoundedRectangle(cornerRadius: 8))
                                    Text(item.navigationTitle).font(.headline)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .accessibilityAddTraits(.isHeader)
                                    if width == .regular {
                                        Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                        }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { settingsOpen = true } label: { Label("Settings", systemImage: "gearshape") }
                    }
                    if width == .compact {
                        ToolbarItemGroup(placement: .bottomBar) {
                            ForEach(PerchPage.quickPages) { item in
                                Button { section = item; column = .detail } label: {
                                    VStack(spacing: 2) {
                                        Image(systemName: item.icon)
                                        Text(item.rawValue).font(section == item ? .caption2.bold() : .caption2)
                                    }.frame(minWidth: 44, minHeight: 44)
                                        .foregroundStyle(section == item ? accent : Color.secondary)
                                        .background(section == item ? accent.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                                }.tint(section == item ? accent : Color.secondary)
                                .accessibilityAddTraits(section == item ? .isSelected : [])
                                Spacer()
                            }
                            Button { column = .sidebar } label: {
                                VStack(spacing: 2) {
                                    Image(systemName: "ellipsis.circle")
                                    Text("More").font(.caption2)
                                }
                                .frame(minWidth: 44, minHeight: 44)
                            }
                            .accessibilityLabel("More pages")
                            .accessibilityHint("Shows the full navigation list")
                        }
                    }
                }
            }.id(section)
        }
        .onAppear {
            guard !started else { return }
            started = true
            let initial = PerchPage.launchPage(last: rememberTab ? lastTab : nil, fallback: settings.startPage)
            section = initial
            lastTab = initial.key
        }
        .onChange(of: section) { _, selected in
            if started, let selected { lastTab = selected.sidebarParent.key }
        }
        .sheet(isPresented: $settingsOpen) {
            NavigationStack {
                ProfilePage().navigationBarTitleDisplayMode(.inline).toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { settingsOpen = false } }
                }
            }
        }
        .accentColor(accent)
        .tint(accent)
        .preferredColorScheme(override)
    }

    private func count(_ item: PerchPage) -> Int {
        switch item {
        case .jobs: return model.progress.running ? 0 : model.newCount
        case .saved: return model.state.savedJobs.count
        case .applied: return model.state.tracker.values.filter { $0.needsFollowUp() }.count
        default: return 0
        }
    }

    @ViewBuilder private func page(_ item: PerchPage) -> some View {
        switch item {
        case .today: MobileTodayPage()
        case .jobs, .saved, .applied: JobsPage(section: item)
        case .sites: MoreJobSites(keywords: model.state.settings.siteKeywords, days: model.state.settings.siteDays)
        case .companies, .add: MobileCompaniesPage()
        case .check: MobileScamPage()
        case .achievements: BadgePage()
        case .history: MobileHistory()
        }
    }
}

private struct MobileInsights: View {
    @Environment(MobileModel.self) private var model
    @State private var report: MarketInsights?
    var body: some View {
        List {
            if model.progress.running { Text("Insights will appear after the search finishes.") }
            else if let report, report.total > 0 {
                Section("\(report.total) jobs") {
                    LabeledContent("Median listed pay", value: hourlyText(report.medianPay))
                    LabeledContent("Health insurance", value: "\(report.healthShare)%")
                    LabeledContent("No degree required", value: "\(report.noDegreeShare)%")
                    LabeledContent("Quick applications", value: "\(report.quickShare)%")
                }
                Section("Job types") {
                    ForEach(report.types) { item in
                        DisclosureGroup("\(item.category) · \(item.jobs)") {
                            LabeledContent("New", value: "\(item.newJobs)")
                            LabeledContent("Median of \(item.withPay) listed rates", value: hourlyText(item.medianPay))
                            LabeledContent("Quick applications", value: "\(item.quickApply)")
                            LabeledContent("Health insurance", value: "\(item.healthInsurance)")
                        }
                    }
                }
                if !report.topPayers.isEmpty {
                    Section("Highest median listed pay") {
                        ForEach(report.topPayers) { item in
                            LabeledContent("\(item.company) · \(item.jobs)", value: hourlyText(item.medianPay))
                        }
                    }
                }
            } else if report == nil { ProgressView() }
            else { Text("Run a search to see job market insights.") }
        }.navigationTitle("Market insights")
        .task(id: model.resultRevision) {
            let jobs = model.results
            report = nil
            let next = await Task.detached { marketInsights(jobs) }.value
            if !Task.isCancelled { report = next }
        }
    }
}

private struct MobileHistory: View {
    @Environment(MobileModel.self) private var model
    @State private var entries: [HistoryEntry] = []
    var body: some View {
        List(entries) { entry in
            NavigationLink { JobsPage(section: .jobs, history: entry) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.started.formatted()).font(.headline)
                    Text("\(entry.found) jobs · \(entry.new) new" + (entry.stopped ? " · Stopped" : ""))
                    Text("\(entry.companies) companies · \(entry.boards) boards").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .overlay { if entries.isEmpty { ContentUnavailableView("No searches yet", systemImage: PerchPage.history.icon) } }
        .task(id: model.resultRevision) {
            let store = model.store
            entries = await Task.detached { store.history() }.value
        }
        .navigationTitle("History")
    }
}

private struct DailyPlan: View {
    @Environment(MobileModel.self) private var model
    let limit: Int
    let quick: Bool
    @State private var picks: [Job] = []
    @State private var loading = true
    var body: some View {
        Section(quick ? "Today’s quick picks" : "Today’s picks") {
            if loading { Text("Choosing jobs…").foregroundStyle(.secondary) }
            else if picks.isEmpty { Text("No eligible picks right now.").foregroundStyle(.secondary) }
            ForEach(picks, id: \.id) { job in
                NavigationLink { JobPage(job: job) } label: {
                    HStack {
                        CompanyBadge(name: job.company, size: 34)
                        VStack(alignment: .leading) {
                            Text(job.title).font(.headline)
                            Text(job.company).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }.task(id: model.revision) {
            let state = model.state, jobs = model.results, matcher = model.matcher
            let now = Date(), count = limit, fast = quick
            let selection = await Task.detached {
                bestJobs(jobs, limit: count, include: { job in
                    state.hidden[job.id] == nil && state.tracker[job.id] == nil && state.applied[job.id] == nil &&
                        dailyPickEligible(job, quickOnly: fast, now: now)
                }, score: { job in
                    dailyPickScore(job, verified: verification(job) != nil, favorite: state.isFavorite(job.company),
                                   match: matcher?.match(job).percent, resumeSkills: state.resumeSkills)
                })
            }.value
            if !Task.isCancelled { picks = selection; loading = false }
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
            if !model.progress.running, let count = model.alertMatches?.newCount, count > 0 {
                NavigationLink { MobileAlerts() } label: {
                    Label("New alert matches · \(count)", systemImage: "bell.badge.fill").foregroundStyle(.teal)
                }
            }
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
            if !model.progress.running && !model.results.isEmpty && (goal == 0 || today < goal) {
                DailyPlan(limit: goal > 0 ? goal - today : 5, quick: model.state.settings.lowEnergy || (model.state.energyLog[key] ?? 0) >= 4)
            }
            Section {
                TodayAchievementCard(badges: model.badges)
                NavigationLink { BadgePage() } label: { Label("All achievements", systemImage: "trophy") }
            }
            Section("Tools") {
                NavigationLink { MobileInsights() } label: { Label("Market insights", systemImage: "chart.line.uptrend.xyaxis") }
                NavigationLink { MobileWeekPage() } label: { Label("Weekly report", systemImage: "chart.bar") }
                NavigationLink { MobileHistory() } label: { Label("History", systemImage: PerchPage.history.icon) }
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
        .navigationTitle("My Companies")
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
                    LabeledContent("Possible scams filtered", value: "\(report.scamsBlocked)")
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
    @Environment(MobileModel.self) private var model
    @State private var pageText = ""
    @State private var reading = false
    @State private var readFailed = false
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
                if !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if reading { ProgressView("Reading page…") }
                    else if !pageText.isEmpty {
                        Label("Including linked page text", systemImage: "doc.text.magnifyingglass")
                        Button("Don't include page") { pageText = ""; result = nil }
                    } else {
                        Button("Read the linked page too") { Task { await readPage() } }
                        if readFailed { Text("Couldn't read a supported public HTTPS page. Paste the posting instead.").font(.caption).foregroundStyle(.secondary) }
                    }
                }
                Button("Check for scam signs") { performCheck() }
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
                    Text("Screening can miss scams. Find the opening on the employer’s official careers site before sharing sensitive information. Never pay to get a job.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }.navigationTitle("Check a Job")
            .onChange(of: link) { _, _ in pageText = ""; readFailed = false; result = nil }
            .onChange(of: text) { _, _ in result = nil }
            .onChange(of: company) { _, _ in result = nil }
    }

    private func performCheck() {
        let assessment = checkJob(text: text + "\n" + pageText, link: link, company: company)
        result = assessment
        guard assessment.verdict != .empty, text.count + link.count >= 20 else { return }
        model.noteCheck(key: (text + "|" + link + "|" + company).hashValue, scam: assessment.verdict == .danger)
    }

    private func readPage() async {
        let address = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reading, !address.isEmpty else { return }
        reading = true; readFailed = false
        let page = await readJobPage(address)
        reading = false
        guard address == link.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        if let page { pageText = page; result = nil } else { readFailed = true }
    }
}

private struct MobileJobCard: View {
    @Environment(MobileModel.self) private var model
    let job: Job
    let percent: Int?
    let showNew: Bool
    var body: some View {
        let settings = model.state.settings
        let saved = model.state.savedJobs[job.id] != nil
        let tint: Color = model.state.tracker[job.id] != nil ? .green : saved ? .teal : showNew && job.isNew ? .accentColor : .secondary
        let compared = model.comparison.contains { $0.id == job.id }
        let favorite = model.state.isFavorite(job.company)
        VStack(alignment: .leading, spacing: settings.compactRows ? 2 : 8) {
            NavigationLink { JobPage(job: job) } label: {
                HStack(alignment: .top, spacing: 10) {
                    if settings.showCompanyBadges { CompanyBadge(name: job.company, size: settings.compactRows ? 30 : 40) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(job.title).font(settings.compactRows ? .headline : .title3.bold()).lineLimit(settings.compactRows ? 2 : 3).accessibilityAddTraits(.isHeader)
                        HStack {
                            Text(job.company).font(.subheadline.bold()).foregroundStyle(.tint)
                            if favorite { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                            if showNew && job.isNew { PerchNewListingBadge() }
                        }
                        Text([job.workMode.rawValue, settings.showLocation ? job.location : "", settings.showPay ? job.pay : ""]
                            .filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
                        HStack {
                            if settings.showStars && job.stars > 0 { Label(job.stars.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill") }
                            if settings.showApplyTime && job.applyMins > 0 { Label("~\(job.applyMins) min", systemImage: "clock") }
                            if let percent { Text("\(percent)% match").bold() }
                        }
                        if let closes = job.closes {
                            Text(closes < Date() ? "Closed" : "Closes " + closes.formatted(date: .abbreviated, time: .omitted))
                        }
                        if let tracked = model.state.tracker[job.id] { Label(tracked.status, systemImage: "checkmark.circle") }
                    }.font(.caption)
                }
            }
            HStack(spacing: 12) {
                if let url = URL(string: job.applyURL), applicationBrowserURLAllowed(url) {
                    MobileApplicationLink("Apply", url: url)
                }
                Spacer()
                Group {
                    Button { model.toggleSave(job) } label: { Label(saved ? "Unsave" : "Save", systemImage: saved ? "bookmark.fill" : "bookmark") }
                    Button {
                        if compared { model.comparison.removeAll { $0.id == job.id } }
                        else if model.comparison.count < 3 { model.comparison.append(job) }
                    } label: { Label(compared ? "Remove from comparison" : "Compare", systemImage: compared ? "checkmark.circle.fill" : "plus.circle") }
                    .disabled(!compared && model.comparison.count >= 3)
                    Button {
                        let name = job.company.trimmingCharacters(in: .whitespaces).lowercased()
                        model.change { state in
                            if favorite { state.favoriteCompanies.removeAll { $0 == name } }
                            else { state.favoriteCompanies.append(name); state.bump(Counter.favorited) }
                        }
                    } label: { Label(favorite ? "Unfavorite company" : "Favorite company", systemImage: favorite ? "heart.fill" : "heart") }
                }.labelStyle(.iconOnly).frame(minWidth: 36, minHeight: 44)
            }.buttonStyle(.borderless)
        }
        .padding(settings.compactRows ? 8 : 12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(compared ? Color.accentColor : tint.opacity(0.32), lineWidth: compared ? 2 : 1))
        .accessibilityAddTraits(compared ? .isSelected : [])
    }
}

private struct MobileComparison: View {
    @Environment(MobileModel.self) private var model
    var body: some View {
        let jobs = model.comparison
        let rows = compareJobs(jobs, matches: jobs.map { model.matcher?.match($0).percent },
                               myWPM: model.state.settings.myWPM, myKPH: model.state.settings.myKPH)
        List {
            ForEach(jobs, id: \.id) { job in
                NavigationLink(job.company + " · " + job.title) { JobPage(job: job) }
                    .swipeActions { Button("Remove", role: .destructive) { model.comparison.removeAll { $0.id == job.id } } }
            }
            ForEach(rows) { row in
                Section(row.label) {
                    ForEach(jobs.indices, id: \.self) { i in
                        LabeledContent(jobs[i].company) {
                            if row.best.contains(i) { Image(systemName: "star.fill").foregroundStyle(.green).accessibilityLabel("Best") }
                            Text(row.values[i])
                        }
                    }
                }
            }
        }.navigationTitle("Compare jobs")
    }
}

private struct JobsPage: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(MobileModel.self) private var model
    let section: SectionChoice
    @State private var query = ""
    @State private var showingHistory = false
    @State private var showingOptions = false
    var history: HistoryEntry? = nil
    @State private var order = ListingOrder.original
    @State private var hiddenOnly = false
    @State private var favoritesOnly = false
    @State private var filters = ResultFilters()
    @State private var newOnly = false
    @State private var hideClosed = false
    private var refined: Bool { hiddenOnly || favoritesOnly || newOnly || hideClosed || minimum > 0 || filters != ResultFilters() || !query.isEmpty }
    private func clear() {
        hiddenOnly = false; favoritesOnly = false
        query = ""; minimum = 0; order = .original; filters = ResultFilters(); newOnly = false; hideClosed = false
    }

    @State private var minimum = 0
    @State private var rows: [JobResultIndex.Row] = []
    @State private var index: JobResultIndex?
    @State private var suggestionIndex: JobSuggestionIndex?
    @State private var published: Request?
    @State private var lastFilteredQuery = ""
    @State private var indexedRevision = -1
    @State private var filtering = true

    private struct Request: Equatable {
        let revision: Int
        let query: String
        let order: ListingOrder
        let filters: ResultFilters
        let newOnly: Bool
        let hideClosed: Bool
        let minimum: Int
        let hiddenIDs: Set<String>
        let hiddenOnly: Bool
        let favorites: Set<String>?
        let savedIDs: Set<String>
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
                default: source = history?.jobs ?? model.results
                }
                let suggestions = await Task.detached(priority: .userInitiated) { JobSuggestionIndex(jobs: source) }.value
                try Task.checkCancellation()
                index = JobResultIndex(source, profile: model.state.resumeProfile)
                suggestionIndex = suggestions
                indexedRevision = request.revision
            }
            guard let index else { return }
            let found = try await index.results(query: request.query, bestFirst: false, minimum: request.minimum,
                                                order: request.order, filters: request.filters,
                                                newOnly: request.newOnly, hideClosed: request.hideClosed,
                                                savedIDs: request.savedIDs, hiddenIDs: request.hiddenIDs,
                                                hiddenOnly: request.hiddenOnly, favorites: request.favorites)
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

    private var filterMenu: some View {
        Menu {
            if model.matcher != nil {
                Picker("Minimum match", selection: $minimum) {
                    Text("Any").tag(0)
                    ForEach([50, 60, 70, 75, 80, 90], id: \.self) { Text("\($0)%").tag($0) }
                }
            }
            Picker("Sort by", selection: $order) {
                ForEach(ListingOrder.allCases.filter { $0 != .match || model.matcher != nil }, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Toggle("Favorite companies only", isOn: $favoritesOnly)
            if section == .jobs && history == nil {
                Toggle("Saved jobs only", isOn: $filters.savedOnly)
                Toggle("Hidden jobs only", isOn: $hiddenOnly)
            }
            PerchResultControls(filters: $filters, newOnly: $newOnly, hideClosed: $hideClosed)
            Button("Clear filters") { clear() }
            if section == .jobs && history == nil {
                Button("Search options") { showingOptions = true }
                if model.state.settings.pullSearchSensitivity != .off { Text("Pull down to repeat the search.") }
            }
        } label: {
            Label(minimum > 0 ? "\(minimum)%+" : "Filters", systemImage: refined || order != .original ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .frame(minHeight: 44)
        }
    }

    var body: some View {
        let waiting = history == nil && section == .jobs && model.progress.running
        let request = Request(revision: section == .jobs ? model.resultRevision : model.revision, query: query,
                              order: order, filters: filters, newOnly: newOnly, hideClosed: hideClosed, minimum: model.matcher == nil ? 0 : minimum,
                              hiddenIDs: section == .jobs && history == nil ? model.hiddenIDs : [], hiddenOnly: hiddenOnly,
                              favorites: favoritesOnly ? Set(model.state.favoriteCompanies) : nil,
                              savedIDs: filters.savedOnly ? Set(model.state.savedJobs.keys) : [], waiting: waiting)
        Group {
        if waiting {
            SearchWaitingView()
        } else {
        List {
            if section == .jobs {
                HStack(spacing: 8) {
                    if history == nil {
                        Button { model.search(model.store.settings) } label: {
                            Text(model.state.settings.searchButtonTitle).font(.subheadline.bold()).lineLimit(2)
                        }.buttonStyle(.borderedProminent)
                            .tint(perchProminentAccent(model.state.settings.accent, scheme: scheme))
                        Button { showingOptions = true } label: { Label("Search options", systemImage: "slider.horizontal.3") }.labelStyle(.iconOnly).buttonStyle(.borderless)
                        Button { showingHistory = true } label: { Label("History", systemImage: PerchPage.history.icon) }.labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                    Spacer(minLength: 0)
                    SearchResultsActions(directory: model.store.dir, all: history?.jobs ?? model.results,
                                         visible: published == request && !filtering ? rows.map(\.job) : nil,
                                         query: query,
                                         onSave: { model.change { $0.bump(Counter.searchSnapshots) } },
                                         onExport: { comparing in model.change { $0.recordSearchExport(comparing: comparing) } },
                                         onReview: { model.change { $0.bump(Counter.quickArchiveReviews) } })
                        .labelStyle(.iconOnly).imageScale(.large)
                }
            }
            if section == .jobs && history == nil && !model.progress.message.isEmpty {
                SearchCompletionDetails(message: model.progress.message)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            }
            if !model.comparison.isEmpty {
                NavigationLink("Compare jobs (\(model.comparison.count)/3)") { MobileComparison() }
            }
            if section == .saved {
                AlertLink()
                NavigationLink { ApplyQueue() } label: { Label("Application queue", systemImage: "list.number") }
            }
            if section == .applied {
                NavigationLink { OfferComparison() } label: { Label("Compare offers", systemImage: "chart.bar") }
            }
            HStack {
                if filtering || published != request {
                    Text("Filtering…").font(.caption)
                } else {
                    Text(rows.count == 1 ? "1 job" : "\(rows.count) jobs")
                        .font(.subheadline.bold()).monospacedDigit()
                }
                Spacer(minLength: 0)
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Label(query, systemImage: "xmark.circle.fill").lineLimit(1).font(.caption)
                    }.accessibilityLabel("Clear \(query)")
                }
                SearchShortcutsMenu(query: $query).labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                SearchQueryGuide(query: $query).labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                filterMenu
            }.buttonStyle(.borderless).listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            if rows.isEmpty && !filtering && published == request {
                if refined {
                    Button("Clear filters") { clear() }
                }
                ContentUnavailableView(!refined ? "No jobs here yet" : "No matching jobs",
                                       systemImage: section.icon,
                                       description: Text(!refined ? "Start a search in Jobs, then open a listing to save or track it." : "Try fewer filters."))
            }
            ForEach(published == request ? rows : []) { row in
                let job = row.job
                MobileJobCard(job: job, percent: row.percent, showNew: section == .jobs)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowSeparator(.hidden).listRowBackground(Color.clear)
                .swipeActions(allowsFullSwipe: false) {
                    if section == .jobs && history == nil {
                        Button(hiddenOnly ? "Restore" : "Hide", systemImage: hiddenOnly ? "eye" : "eye.slash") {
                            model.change { state in
                                if hiddenOnly { state.hidden[job.id] = nil }
                                else { state.hidden[job.id] = Date(); state.bump(Counter.hidden) }
                            }
                        }.tint(.orange)
                    }
                    Button(model.state.savedJobs[job.id] == nil ? "Save" : "Unsave") {
                        model.toggleSave(job)
                    }.tint(.teal)
                }
            }
        }
        .modifier(PullToSearch(enabled: history == nil && section == .jobs && model.state.settings.pullSearchSensitivity != .off))
        .searchable(text: $query, prompt: "Try is:new has:pay -is:expired")
        .searchSuggestions {
            if let suggestionIndex, indexedRevision == request.revision {
                let suggestions = suggestionIndex.matches(query)
                ForEach(suggestions.companies, id: \.self) { company in
                    Label(company, systemImage: "building.2").searchCompletion(company)
                }
                ForEach(suggestions.titles, id: \.self) { title in
                    Label(title, systemImage: "briefcase").searchCompletion(title)
                }
            }
        }
        }
        }
        .task(id: request) { await update(request) }
        .navigationTitle(history?.started.formatted() ?? section.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: model.matcher == nil) { _, absent in
            if absent { minimum = 0; if order == .match { order = .original } }
        }
        .navigationDestination(isPresented: $showingHistory) { MobileHistory() }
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
                        ForEach(JobSearchPreset.groups, id: \.self) { group in
                            Menu(group) {
                                ForEach(JobSearchPreset.allCases.filter { $0.group == group }) { preset in
                                    Button(preset.title) { preset.apply(to: &settings) }
                                }
                            }
                        }
                    }
                    Text("Changes only the indicated options; your other filters stay unchanged.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Preferences") {
                    Toggle("Notify me with total and new jobs", isOn: $settings.notifySearchDone)
                    Toggle("Notification sound", isOn: $settings.notifySound).disabled(!settings.notifySearchDone)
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
                Text("Screening can miss scams. Critical checks still apply to every source.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                if job.isNew && model.results.contains(where: { $0.id == job.id && $0.isNew }) { PerchNewListingBadge() }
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
                NavigationLink("Application checklist") { ApplicationSteps(job: job, store: model.checklist) }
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
    @AppStorage("jobperch.focusBadge") private var focus = ""
    @Environment(MobileModel.self) private var model
    @State private var mode = AchievementListMode.all
    @State private var group = ""
    @State private var query = ""
    var body: some View {
        let scoped = model.badges.filter { group.isEmpty || $0.group == group }
        let earned = scoped.filter { $0.unlocked != nil }
        List {
            if let goal = model.badges.first(where: { $0.id == focus }) {
                Section(goal.unlocked == nil ? "Your goal" : "Goal achieved") {
                    Label(goal.name, systemImage: "flag.fill").foregroundStyle(.teal)
                    Text(goal.desc)
                    if goal.unlocked == nil { ProgressView(value: Double(goal.have), total: Double(goal.goal)) }
                    if let page = goal.goalActionPage {
                        NavigationLink {
                            switch page {
                            case .jobs, .applied: JobsPage(section: page)
                            case .check: MobileScamPage()
                            default: EmptyView()
                            }
                        } label: {
                            Label("Open \(page.rawValue)", systemImage: page.icon)
                        }
                    }
                    if let next = nextAchievementGoal(after: goal, in: model.badges) {
                        Button("Pin next goal: \(next.name)", systemImage: "flag") { focus = next.id }
                    }
                    if achievementGroups.contains(goal.group) {
                        Button("Browse this goal’s category", systemImage: "square.grid.2x2") {
                            group = goal.group; query = ""; mode = .all
                        }
                    }
                    Button("Clear goal") { focus = "" }
                }
            } else if let suggestion = todayAchievement(model.badges, focus: "") {
                Section("Suggested goal") {
                    Button("Set \(suggestion.name) as goal", systemImage: "flag") { focus = suggestion.id }
                    Text(suggestion.progressAccessibilityLabel).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                Picker("Category", selection: $group) {
                    Text("All categories").tag("")
                    ForEach(achievementGroups, id: \.self) { Text($0).tag($0) }
                }
                Picker("Show badges", selection: $mode) {
                    ForEach(AchievementListMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.menu)
                ProgressView("\(earned.count) of \(scoped.count) earned", value: Double(earned.count), total: Double(max(1, scoped.count)))
            }
            let candidates = searchBadges(scoped, query: query)
            let visible = mode.badges(in: candidates)
            if visible.isEmpty {
                Text("No badges match these filters.").foregroundStyle(.secondary)
                Button("Clear achievement filters") { query = ""; group = ""; mode = .all }
            }
            ForEach(visible) { badge in
                VStack(alignment: .leading, spacing: 6) {
                    Label(badge.name, systemImage: badge.unlocked == nil ? badge.icon : "checkmark.seal.fill")
                        .font(.headline)
                    Text(badge.desc).font(.subheadline)
                    if let date = badge.unlocked {
                        Text("Earned \(date.formatted(date: .abbreviated, time: .omitted))").foregroundStyle(.teal)
                    } else {
                        ProgressView(value: Double(max(0, min(badge.have, badge.goal))), total: Double(max(1, badge.goal)))
                            .accessibilityLabel(badge.progressAccessibilityLabel)
                        Button(focus == badge.id ? "Clear goal" : "Set as goal") { focus = focus == badge.id ? "" : badge.id }.buttonStyle(.borderless)
                        if badge.oneAway {
                            Label("One away", systemImage: "flag.checkered").font(.caption.bold()).foregroundStyle(.teal)
                        } else {
                            Text("\(badge.have) of \(badge.goal) · \(badge.remainingSteps) left").font(.caption.monospacedDigit())
                        }
                    }
                }.padding(.vertical, 4)
            }
        }.navigationTitle("Achievements")
            .searchable(text: $query, prompt: "Search badges")
    }

}

private struct ProfilePage: View {
    @AppStorage("JobPerch.rememberSidebarTab") private var rememberTab = true
    @Environment(MobileModel.self) private var model
    @State private var draft = ""
    private func setting<T>(_ path: WritableKeyPath<ScoutCore.Settings, T>) -> Binding<T> {
        Binding(get: { model.state.settings[keyPath: path] }, set: { value in model.change { $0.settings[keyPath: path] = value } })
    }
    var body: some View {
        Form {
            Section("Appearance") {
                Toggle("Reopen the last tab after quitting or updating", isOn: $rememberTab)
                Picker(rememberTab ? "Fallback start page" : "Start page", selection: setting(\.startPage)) {
                    ForEach(PerchPage.groups.flatMap(\.items)) { Text($0.rawValue).tag($0.key) }
                }
                Picker("Appearance", selection: setting(\.appearance)) {
                    ForEach(["system","light","dark"], id: \.self) { Text($0.capitalized).tag($0) }
                }
                Picker("Accent", selection: setting(\.accent)) {
                    ForEach(perchAccentOptions, id: \.self) { Text(perchAccentName($0)).tag($0) }
                }
                DisclosureGroup("Job cards") {
                    Toggle("Compact rows", isOn: setting(\.compactRows))
                    Toggle("Company initials", isOn: setting(\.showCompanyBadges))
                    Toggle("Ratings", isOn: setting(\.showStars))
                    Toggle("Pay", isOn: setting(\.showPay))
                    Toggle("Location", isOn: setting(\.showLocation))
                    Toggle("Application time", isOn: setting(\.showApplyTime))
                }
            }
            NavigationLink("Application browser and history") { MobileBrowserPreferences() }
            NavigationLink("Data backup and restore") { MobileBackupPage() }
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
                        if !s.settings.alerts.contains(where: { $0.minMatch > 0 }) {
                            var alert = JobAlert(name: "Strong matches for me")
                            alert.minMatch = 75
                            s.settings.alerts.append(alert)
                        }
                    }
                    draft = ""
                }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text("Matching runs on this device. Only the extracted profile is saved. Jobs and progress stay on this device.").font(.footnote)
            }
            Section("Updates") {
                LabeledContent("Installed version", value: AppInfo.version)
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                   let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
                   !version.isEmpty, !build.isEmpty {
                    LabeledContent("Mobile build", value: "\(version) (\(build))")
                }
                NavigationLink { ReleaseHistoryView() } label: {
                    Label("What's New · All versions", systemImage: "doc.text")
                }
            }
        }.navigationTitle("Settings")
    }
}

private struct MobileBackupPage: View {
    @Environment(MobileModel.self) private var model
    @State private var document: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var pending: URL?
    @State private var confirming = false
    @State private var message = ""

    private struct BackupDocument: FileDocument {
        static var readableContentTypes: [UTType] { [.json] }
        let data: Data
        init(data: Data) { self.data = data }
        init(configuration: ReadConfiguration) throws {
            guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
            self.data = data
        }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
            FileWrapper(regularFileWithContents: data)
        }
    }

    var body: some View {
        Form {
            Section("JobPerch data") {
                Text("Back up your settings, saved jobs, application tracker, résumé profile, achievements, employer list and search history in a Mac-compatible file. Manually saved search archives and browser data are separate.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Export backup", systemImage: "square.and.arrow.up") {
                    Task {
                        do {
                            document = BackupDocument(data: try await model.makeBackup())
                            exporting = true
                        } catch { message = error.localizedDescription }
                    }
                }
                Button("Restore from backup", systemImage: "square.and.arrow.down") { importing = true }
                if model.dataBusy { ProgressView("Working…") }
                if model.progress.running { Text("Finish or stop the search before managing backups.").font(.footnote) }
                if !message.isEmpty { Text(message).font(.footnote) }
            }.disabled(model.dataBusy || model.progress.running || exporting || confirming)
            Section("Privacy") {
                Text("The JSON file may contain personal details and application notes. It is not encrypted; store it somewhere private. Restore replaces the included data and retains a safety copy on your device.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Backup and restore")
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: SearchResultExport.filename("JobPerch-backup")) { result in
            switch result {
            case .success: message = "Backup exported."
            case .failure(let error): message = error.localizedDescription
            }
            document = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): pending = url; confirming = true
            case .failure(let error): message = error.localizedDescription
            }
        }
        .confirmationDialog("Replace JobPerch data?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Restore backup", role: .destructive) {
                guard let url = pending else { return }
                pending = nil
                Task {
                    do { try await model.restoreBackup(from: url); message = "Backup restored." }
                    catch { message = error.localizedDescription }
                }
            }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: { Text("Your current included data will be backed up first. Only restore a trusted JobPerch file.") }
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
    @AppStorage("jobperch.applicationAutofill") private var browserAutofill = Data()
    let job: Job
    @State private var copied = ""
    @State private var edits: [String: String] = [:]
    @State private var cover = ""
    var body: some View {
        let settings = model.state.settings
        let context = AnswerContext(job: job, profile: model.state.resumeProfile, details: settings.myDetails)
        List {
            Text("Review every draft for accuracy before copying. Edits last until you leave this page. Saved answer templates apply to every job.")
                .font(.footnote).foregroundStyle(.secondary)
            if let url = URL(string: job.applyURL), applicationBrowserURLAllowed(url) {
                MobileApplicationLink("Open application · " + job.company, url: url)
            }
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
                        TextEditor(text: Binding(get: { edits[question.key] ?? answer }, set: { edits[question.key] = $0; copied = "" }))
                            .frame(minHeight: 110).accessibilityLabel(question.question)
                        if edits[question.key] != nil {
                            Button("Reset answer") { edits[question.key] = nil; copied = "" }.buttonStyle(.borderless)
                        }
                        Button(copied == question.key ? "Copied" : "Copy answer") {
                            UIPasteboard.general.string = edits[question.key] ?? answer
                            copied = question.key
                        }
                        .buttonStyle(.borderless)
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
            storeApplicationAutofill()
        }
        .onChange(of: edits) { _, _ in storeApplicationAutofill() }
        .onChange(of: cover) { _, _ in storeApplicationAutofill() }

    }

    private func storeApplicationAutofill() {
        let settings = model.state.settings
        let context = AnswerContext(job: job, profile: model.state.resumeProfile, details: settings.myDetails)
        var values = settings.myDetails.filter { !["pitch", "why"].contains($0.key) && !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if let name = values["name"]?.split(whereSeparator: \.isWhitespace), !name.isEmpty {
            values["first_name"] = String(name.first!)
            if name.count > 1 { values["last_name"] = String(name.dropFirst().joined(separator: " ")) }
        }
        if let profile = model.state.resumeProfile {
            if !profile.skills.isEmpty { values["skills_summary"] = profile.skills.prefix(12).joined(separator: ", ") }
            if !profile.categories.isEmpty { values["experience_summary"] = "Experience in " + profile.categories.prefix(3).joined(separator: ", ") + "." }
            if !profile.education.isEmpty && profile.education != "unknown" { values["education"] = profile.education }
            if profile.years > 0 { values["years_experience"] = String(profile.years) }
            for question in applicationQuestions {
                let saved = settings.answers[question.key]
                if saved?.isEmpty == false || !["customer", "setup", "availability", "salary", "leaving"].contains(question.key) {
                    values[question.key] = edits[question.key] ?? fillAnswer(question, saved: saved, context)
                }
            }
        }
        if !cover.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { values["cover_letter"] = cover }
        browserAutofill = (try? JSONEncoder().encode(values)) ?? Data()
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

private struct AlertLink: View {
    @Environment(MobileModel.self) private var model
    var body: some View {
        NavigationLink { MobileAlerts() } label: {
            Label("Job alerts", systemImage: "bell")
            Spacer()
            if !model.progress.running, let count = model.alertMatches?.newCount, count > 0 {
                Text("\(count) new").font(.caption.bold()).foregroundStyle(.teal)
            }
        }
    }
}

private struct MobileAlerts: View {
    @Environment(MobileModel.self) private var model
    @State private var editing: JobAlert?
    @State private var removing: JobAlert?
    var body: some View {
        List {
            Section {
                Button { editing = JobAlert(name: "", minStars: 4) } label: { Label("New alert", systemImage: "plus.circle") }
            } footer: {
                Text("Check Today or Saved after a search for new matches. Paused alerts remain available to browse. Applied, hidden and expired jobs are excluded.")
            }
            ForEach(model.state.settings.alerts) { alert in
                Section {
                    NavigationLink { AlertListings(id: alert.id) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(alert.name).font(.headline)
                            Text(alert.summary).font(.subheadline).foregroundStyle(.secondary)
                            if let hits = model.alertMatches, !model.progress.running {
                                Text("\(hits.fresh[alert.id] ?? 0) new · \(hits.positions[alert.id]?.count ?? 0) total")
                                    .font(.caption.bold()).foregroundStyle(.teal)
                            }
                        }
                    }.disabled(model.progress.running || model.alertMatches == nil)
                    Toggle("Show new matches", isOn: Binding(get: { alert.enabled }, set: { on in
                        model.change { state in
                            if let i = state.settings.alerts.firstIndex(where: { $0.id == alert.id }) {
                                state.settings.alerts[i].enabled = on
                            }
                        }
                    }))
                    HStack {
                        Button("Edit") { editing = alert }
                        Spacer()
                        Button("Duplicate") {
                            var copy = alert
                            copy.id = UUID().uuidString
                            copy.name += " copy"
                            editing = copy
                        }
                        Spacer()
                        Button("Delete", role: .destructive) { removing = alert }
                    }.buttonStyle(.borderless)
                }
            }
        }
        .navigationTitle("Job alerts")
        .sheet(item: $editing) { alert in MobileAlertEditor(alert: alert, words: alert.words.joined(separator: ", ")) }
        .alert("Delete job alert?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { alert in
            Button("Delete", role: .destructive) {
                model.change { state in
                    state.settings.alerts.removeAll { $0.id == alert.id }
                    if state.settings.activeAlert == alert.id { state.settings.activeAlert = "" }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { alert in Text(alert.name) }
    }
}

private struct MobileAlertEditor: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var alert: JobAlert
    @State var words: String
    var body: some View {
        NavigationStack {
            Form {
                Section("Match any title phrase") {
                    TextField("Alert name", text: $alert.name)
                    TextField("Chat, email, contact center", text: $words, axis: .vertical)
                    Toggle("Show new matches", isOn: $alert.enabled)
                }
                Section("Requirements") {
                    Picker("Minimum stars", selection: $alert.minStars) {
                        ForEach([0.0, 3, 4, 4.5, 5], id: \.self) { n in Text(n == 0 ? "Any" : n.formatted()).tag(n) }
                    }
                    Stepper(alert.minPayHourly == 0 ? "Any pay" : "At least $\(alert.minPayHourly.formatted())/hr", value: $alert.minPayHourly, in: 0...200)
                    Toggle("Verified employers only", isOn: $alert.onlyVerified)
                    Picker("Résumé match", selection: $alert.minMatch) {
                        ForEach([0, 50, 60, 70, 75, 80, 90], id: \.self) { n in Text(n == 0 ? "Any" : "\(n)%+").tag(n) }
                    }
                    if model.matcher == nil { Text("Add a résumé to use the match requirement.").font(.footnote) }
                }
                Section("Job types · none means any") {
                    ForEach(Categories.all, id: \.self) { category in
                        Toggle(category, isOn: Binding(get: { alert.categories.contains(category) }, set: { on in
                            alert.categories.removeAll { $0 == category }
                            if on { alert.categories.append(category) }
                        }))
                    }
                }
            }
            .navigationTitle("Job alert")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        alert.words = JobAlert.titleTerms(words)
                        alert.name = alert.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        model.change { state in
                            if let i = state.settings.alerts.firstIndex(where: { $0.id == alert.id }) { state.settings.alerts[i] = alert }
                            else { state.settings.alerts.append(alert) }
                        }
                        dismiss()
                    }.disabled(alert.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct AlertListings: View {
    @Environment(MobileModel.self) private var model
    let id: String
    @State private var newOnly = false
    var body: some View {
        Group {
            if model.progress.running || model.alertMatches == nil {
                Text("Waiting for results…").foregroundStyle(.secondary)
            } else {
                let positions = model.alertMatches?.positions[id] ?? []
                let jobs = model.results
                let visible = positions.filter { jobs.indices.contains($0) && (!newOnly || jobs[$0].isNew) }
                List {
                    Toggle("New only", isOn: $newOnly)
                    if visible.isEmpty { ContentUnavailableView("No matches", systemImage: "bell.slash") }
                    ForEach(visible, id: \.self) { i in
                        let job = jobs[i]
                        NavigationLink { JobPage(job: job) } label: {
                            VStack(alignment: .leading) {
                                if job.isNew { PerchNewListingBadge() }
                                Text(job.title).font(.headline)
                                Text(job.company).foregroundStyle(.teal)
                                Text([job.location, job.pay].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption)
                            }
                        }
                    }
                }
            }
        }.navigationTitle(model.state.settings.alerts.first { $0.id == id }?.name ?? "Matches")
    }
}

private struct MoreJobSites: View {
    @Environment(MobileModel.self) private var model
    @State var keywords: String
    @State var days: Int
    @State private var filter = ""
    @State private var discovered: [String] = []

    var body: some View {
        let settings = model.state.settings
        let topic = keywords.trimmingCharacters(in: .whitespacesAndNewlines)
        let sites = availableSites(settings.workModes, matching: filter)
        List {
            Section {
                TextField("Job keywords", text: $keywords).textInputAutocapitalization(.never)
                Picker("Posted within", selection: $days) {
                    ForEach([1, 3, 7, 14, 30], id: \.self) { day in Text(day == 1 ? "1 day" : "\(day) days").tag(day) }
                }
                Menu("Search topics") {
                    ForEach(settings.quickTopics, id: \.self) { item in Button(item) { keywords = item } }
                    Divider()
                    Button("Save current keywords") {
                        model.change { $0.settings.quickTopics.append(topic) }
                    }.disabled(topic.isEmpty || settings.quickTopics.contains { $0.caseInsensitiveCompare(topic) == .orderedSame })
                    Menu("Remove topic") {
                        ForEach(settings.quickTopics, id: \.self) { item in
                            Button(item, role: .destructive) { model.change { $0.settings.quickTopics.removeAll { $0 == item } } }
                        }
                    }
                }
            } footer: {
                Text("Uses your selected work arrangements and states. Some sites open through Google or ignore date limits. These links do not add results to your scan.")
            }
            Section("Sites · \(sites.count)") {
                ForEach(sites) { site in
                    let address = site.searchURL(topic, days, settings.workModes, state: settings.searchStateName, states: settings.searchStateNames)
                    if let url = URL(string: address) {
                        MobileApplicationLink(site.name, url: url, onOpen: recordOpen)
                    }
                }
            }
            if !discovered.isEmpty {
                Section("Discovered sites") {
                    ForEach(discovered.filter { filter.isEmpty || $0.localizedCaseInsensitiveContains(filter) }, id: \.self) { host in
                        let address = siteSearchURL(host, topic, days, modes: settings.workModes, state: settings.searchStateName, states: settings.searchStateNames)
                        if let url = URL(string: address) {
                            MobileApplicationLink(host, url: url, onOpen: recordOpen)
                        }
                    }
                }
            }
        }
        .navigationTitle("More Job Sites")
        .searchable(text: $filter, prompt: "Find a site")
        .task {
            let store = model.store
            discovered = await Task.detached(priority: .utility) {
                Discovery.foundSites(store).filter { host in !jobSites.contains { $0.url("x", 7).contains(host) } }
            }.value
        }
        .onDisappear {
            if keywords != model.state.settings.siteKeywords || days != model.state.settings.siteDays {
                model.change { $0.settings.siteKeywords = keywords; $0.settings.siteDays = days }
            }
        }
    }

    private func recordOpen() {
        model.change { $0.bump(Counter.sitesOpened) }
    }
}

private struct ApplicationSteps: View {
    let job: Job
    @ObservedObject var store: ApplicationChecklistStore
    @State private var notes = ""
    @State private var feedback = ""
    @State private var reset = false
    var body: some View {
        let item = store.entry(for: job.id)
        let steps = BrowserApplicationStep.allCases
        List {
            Section(job.company) {
                Text(job.title).font(.headline)
                ProgressView("\(item.completed.count) of \(steps.count) complete", value: Double(item.completed.count), total: Double(steps.count)).tint(.teal)
                ForEach(steps) { step in
                    Toggle(step.title, isOn: Binding(get: { item.completed.contains(step) }, set: { on in
                        feedback = store.setStep(step, checked: on, id: job.id) ? "" : "Could not save progress."
                    }))
                }
                if let url = URL(string: job.applyURL) { MobileApplicationLink("Open application", url: url) }
            }
            Section {
                TextEditor(text: $notes).frame(minHeight: 100).accessibilityLabel("Application notes")
                Button("Save notes · \(notes.count)/2000") {
                    feedback = store.saveNotes(notes, id: job.id) ? "Notes saved." : "Could not save notes."
                }.disabled(notes.count > 2000 || notes == item.notes)
                if !feedback.isEmpty { Text(feedback).font(.caption) }
            } footer: {
                Text("Keep passwords and sensitive details out of notes. This checklist never submits a form or marks a job applied.")
            }
            Button("Reset checklist and notes", role: .destructive) { reset = true }
        }.navigationTitle("Application checklist")
            .task(id: job.id) { notes = store.entry(for: job.id).notes }
            .confirmationDialog("Clear these steps and notes?", isPresented: $reset, titleVisibility: .visible) {
                Button("Clear", role: .destructive) {
                    if store.reset(job.id) { notes = ""; feedback = "" }
                    else { feedback = "Could not reset progress." }
                }
            }
    }
}
