import SwiftUI
import ScoutCore
import PDFKit
import UniformTypeIdentifiers

struct SettingsView: View {
    /// Shown inside the main window (sidebar) instead of its own window.
    var embedded = false
    @AppStorage("jobperch.lastSettingsCategory") private var lastCategory = SettingsCategory.jobs.rawValue
    @State private var selected: SettingsCategory = .jobs
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        let matches = SettingsCategory.matching(query)
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Settings").font(.sTitle2.bold())
                    .padding(.horizontal, 4)
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find a setting", text: $query)
                        .textFieldStyle(.plain)
                        .focused($searchFocused)
                        .accessibilityLabel("Find a setting")
                        .onSubmit {
                            if let first = matches.first {
                                selected = first
                                lastCategory = first.rawValue
                                searchFocused = false
                            }
                        }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .accessibilityLabel("Clear settings search")
                    }
                }
                .padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(matches) { category in
                            Button {
                                selected = category
                                lastCategory = category.rawValue
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: category.icon).frame(width: 19)
                                    Text(category.title).lineLimit(2)
                                    Spacer(minLength: 0)
                                    if selected == category { Image(systemName: "chevron.right").font(.sCaption) }
                                }
                                .padding(.horizontal, 9).padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .background(selected == category ? Color.accentColor.opacity(0.18) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected == category ? .isSelected : [])
                            .help(category.subtitle)
                        }
                    }
                }
                Text("JobPerch \(AppInfo.version)").font(.sCaption).foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(12)
            .frame(width: 210)
            Divider()
            if matches.isEmpty {
                ContentUnavailableView {
                    Label("No matching settings", systemImage: "magnifyingglass")
                } description: {
                    Text("Try a term such as browser, pay, backup or notifications.")
                } actions: {
                    Button("Clear search") { query = "" }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(selected.title, systemImage: selected.icon).font(.sTitle2.bold())
                        Text(selected.subtitle).font(.sCallout).foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                    pane(selected).id(selected)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: embedded ? nil : 900, height: embedded ? nil : 650)
        .onAppear { selected = SettingsCategory(rawValue: lastCategory) ?? .jobs }
        .onChange(of: query) { _, value in
            let categories = SettingsCategory.matching(value)
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                selected = SettingsCategory(rawValue: lastCategory) ?? .jobs
            } else if !categories.contains(selected), let first = categories.first { selected = first }
        }
    }

    @ViewBuilder private func pane(_ category: SettingsCategory) -> some View {
        switch category {
        case .jobs: GeneralSettings()
        case .searching: SearchSettings()
        case .updates: UpdatesSettings()
        case .sources: SourcesSettings()
        case .safety: SafetySettings()
        case .stars: StarSettings()
        case .appearance: AppearanceSettings()
        case .browser: BehaviorSettings()
        case .resume: ResumeSettings()
        case .details: MyDetailsSettings()
        case .answers: AnswersSettings()
        case .comfort: ComfortSettings()
        }
    }
}

/// Comma-separated words as an array.
func wordsBinding(_ b: Binding<[String]>) -> Binding<String> {
    Binding(get: { b.wrappedValue.joined(separator: ", ") },
            set: { b.wrappedValue = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } })
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            FiltersPanel().frame(maxWidth: .infinity)
            Section("Your own words") {
                TextField("Extra job titles to include (comma-separated)", text: wordsBinding(model.binding(\.extraKeywords)))
                TextField("Words to never show in a title", text: wordsBinding(model.binding(\.excludeWords)))
                TextField("Only show titles with one of these words (optional)", text: wordsBinding(model.binding(\.mustIncludeWords)))
                TextField("Never show these companies", text: wordsBinding(model.binding(\.blockedCompanies)))
            }
            Section("Job list view") {
                Toggle("Remember sorting, grouping and filters when JobPerch reopens", isOn: model.binding(\.rememberView))
                Button("Reset sorting, grouping and filters now") { model.resetView() }.disabled(!model.settings.viewIsCustom)
            }
            Section("Narrow the list (instant, no new search)") {
                LabeledContent("Employment types to show") {
                    VStack(alignment: .leading, spacing: 8) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), alignment: .leading)], alignment: .leading, spacing: 8) {
                            ForEach(ScoutSettings.listEmploymentTypes, id: \.self) { type in
                                Toggle(type, isOn: Binding(get: {
                                    model.settings.jobTypesShown.isEmpty || model.settings.jobTypesShown.contains(type)
                                }, set: { enabled in
                                    var next = model.settings
                                    next.setListEmploymentType(type, enabled: enabled)
                                    model.settings = next
                                }))
                                .toggleStyle(.checkbox)
                                .disabled(model.settings.jobTypesShown == [type])
                            }
                        }
                        Button("Show all employment types") {
                            var next = model.settings; next.jobTypesShown = []; model.settings = next
                        }.disabled(model.settings.jobTypesShown.isEmpty)
                    }
                }
                Toggle("Hide jobs that don't say full-time, part-time…", isOn: model.binding(\.hideUnknownType))
                LabeledContent("Work arrangement") { WorkModePicker().disabled(model.searching) }
                Toggle("Only jobs open to the whole US", isOn: model.binding(\.onlyUSWide)).disabled(model.settings.workModes != [.remote])
                Picker("Hide jobs that take longer to apply than", selection: model.binding(\.maxApplyMinutes)) {
                    Text("Any length").tag(0); Text("10 minutes").tag(10); Text("15 minutes").tag(15); Text("20 minutes").tag(20); Text("30 minutes").tag(30)
                }
                Picker("Hide jobs I applied to", selection: model.binding(\.autoHideAppliedDays)) {
                    Text("Never").tag(0); Text("After 1 day").tag(1); Text("After 3 days").tag(3); Text("After a week").tag(7); Text("After 2 weeks").tag(14)
                }
                Toggle("Call & contact center jobs first when stars are tied", isOn: model.binding(\.callCenterFirst))
            }
        }.formStyle(.grouped)
    }
}

struct SearchSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section("Automatic searches") {
                Picker("While JobPerch is open", selection: model.binding(\.openSearchHours)) {
                    ForEach(SearchSchedule.intervalOptions(including: model.settings.openSearchHours), id: \.self) { hours in
                        Text(hours == 0 ? "Off" : hours == 1 ? "Every hour" : hours == 24 ? "Once a day" : hours == 168 ? "Once a week" : "Every \(hours) hours").tag(hours)
                    }
                }
                Picker("Daily search, even when closed", selection: model.binding(\.dailySearchTime)) {
                    Text("Off").tag("off")
                    ForEach(SearchSchedule.timeOptions(including: model.settings.dailySearchTime), id: \.self) { Text($0).tag($0) }
                }
                Text("Daily searches use your Mac's local time and require the Mac to be available. Automatic searches respect Low Power Mode when enabled below.").font(.sCaption).foregroundStyle(.secondary)
                LabeledContent("Last search", value: model.state.lastScan?.formatted(date: .abbreviated, time: .shortened) ?? "Not yet")
            }
            Section("New job notifications") {
                Toggle("Enable job notifications", isOn: model.binding(\.notify))
                Stepper("Feature a listing after this many new matches: \(model.settings.notifyMinNew)", value: model.binding(\.notifyMinNew), in: 1...50)
                    .disabled(!model.settings.notify)
                Picker("Minimum rating", selection: model.binding(\.notifyMinStars)) {
                    ForEach(Array(Set([0.0, 2, 3, 3.5, 4, 4.5, 5, 5.5, 6, model.settings.notifyMinStars])).sorted(), id: \.self) { rating in
                        Text(rating == 0 ? "Any stars" : "\(rating.formatted()) stars").tag(rating)
                    }
                }.disabled(!model.settings.notify)
                Toggle("Play a notification sound", isOn: model.binding(\.notifySound)).disabled(!model.settings.notify)
                Toggle("Show total and new job counts after every search", isOn: model.binding(\.notifySearchDone)).disabled(!model.settings.notify)
                Text("Minimums control the featured listing. Search totals always include every result.").font(.sCaption).foregroundStyle(.secondary)
            }
            Section("Search gestures") {
                Picker("Pull to search", selection: model.binding(\.pullSearchSensitivity)) {
                    ForEach(PullSearchSensitivity.allCases) { option in Text(option.title).tag(option) }
                }
                Text(model.settings.pullSearchSensitivity.description)
                    .font(.sCaption).foregroundStyle(.secondary)
                Text("Pull from the top of Jobs until Release to search appears. The search button and ⌘R work at every sensitivity.").font(.sCaption).foregroundStyle(.secondary)
            }
            Section("Performance presets") {
                ForEach(SearchPerformancePreset.allCases) { preset in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(preset.title).font(.sBody.bold())
                            Text(preset.description).font(.sCaption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Apply") {
                            var next = model.settings
                            preset.apply(to: &next)
                            model.settings = next
                        }.disabled(model.searching)
                        .accessibilityLabel("Apply \(preset.title) performance preset")
                    }
                }
                Text("Presets do not change search filters, sources, safety checks or your automatic search schedule.").font(.sCaption).foregroundStyle(.secondary)
            }
            Section("Search speed") {
                Picker("Checks at once", selection: model.binding(\.searchSpeed)) {
                    Text("Gentle (16) — slower Wi-Fi").tag("gentle"); Text("Normal (40)").tag("normal"); Text("Fast (64)").tag("fast")
                }.pickerStyle(.radioGroup)
                Toggle("Re-check every company on every search", isOn: model.binding(\.recheckAll))
                Toggle("Keep my Mac awake during a search", isOn: model.binding(\.keepAwake))
                Toggle("Skip automatic searches in Low Power Mode", isOn: model.binding(\.skipAutoOnLowPower))
                Button("Reset performance settings") {
                    var next = model.settings; next.resetSearchPerformance(); model.settings = next
                }.disabled(model.searching)
                Text("Gentle uses fewer simultaneous connections; Normal balances speed and network load; Fast checks more sources at once. With re-check off, recent no-match results can be reused for up to one hour on keyword-based sites and six hours on other sites. Changing search criteria invalidates that cache.")
                    .font(.sCaption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.formStyle(.grouped)
    }
}

struct UpdatesSettings: View {
    @Environment(AppModel.self) private var model
    @State private var showingHistory = false

    var body: some View {
        Form {
            Section("Updates") {
                Toggle("Install updates automatically when JobPerch opens", isOn: model.binding(\.autoUpdate))
                LabeledContent("Version", value: AppInfo.version)
                Button(model.installing ? "Installing update…" : (model.checkingUpdates ? "Checking for updates…" : "Check for updates now")) {
                    Task { await model.checkForUpdatesManually() }
                }.disabled(model.updateBusy)
                if model.updateBusy { ProgressView().controlSize(.small) }
                if model.update.available && !model.updateBusy {
                    Text("Version \(model.update.latest) is available. Finish searches and close application windows before installing.")
                        .font(.sCaption).foregroundStyle(.secondary)
                }
            }
            Section("What's New") {
                Button { showingHistory = true } label: {
                    Label("View all release notes", systemImage: "doc.text")
                }
                Text("Read or search the full history through your installed version. Available offline.")
                    .font(.sCaption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showingHistory) {
            NavigationStack {
                ReleaseHistoryView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingHistory = false } } }
            }
            .frame(minWidth: 620, idealWidth: 720, minHeight: 460, idealHeight: 620)
        }
    }
}

struct SourcesSettings: View {
    @Environment(AppModel.self) private var model
    @State private var boardQuery = ""
    @State private var boardStatus = "all"
    @State private var discovering = false
    @State private var refreshingCatalog = false
    @State private var confirmDisable = false
    var body: some View {
        let s = model.settings
        let boards = Catalog.activeSources(model.store)
        let disabled = Set(s.disabledBoards)
        let enabledCount = boards.filter { !disabled.contains($0.name) }.count
        let readyCount = boards.filter { !disabled.contains($0.name) && $0.credentialsConfigured(s) && $0.supports(s.workModes) }.count
        let term = boardQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = boards.filter { board in
            (term.isEmpty || board.name.localizedCaseInsensitiveContains(term))
                && (boardStatus == "all"
                    || (boardStatus == "enabled" && !disabled.contains(board.name))
                    || (boardStatus == "disabled" && disabled.contains(board.name))
                    || (boardStatus == "keys" && !board.credentialsConfigured(s))
                    || (boardStatus == "ready" && !disabled.contains(board.name) && board.credentialsConfigured(s) && board.supports(s.workModes)))
        }
        Form {
            Section("Finding new companies and job boards") {
                Toggle("Look for new companies and job boards on this Mac after searches", isOn: model.binding(\.discoverOnDevice))
                Text("Works without GitHub: JobPerch checks employers it sees on job boards and looks for job feeds on job sites, then adds the ones that pass its checks. Runs at most once a day.")
                    .font(.sCaption).foregroundStyle(.secondary)
                Button(discovering ? "Looking…" : "Look now") {
                    discovering = true
                    Task {
                        defer { discovering = false }
                        let r = await Discovery.run(model.store, force: true)
                        model.reload()
                        model.show("Found \(r.companies.count) companies and \(r.boards.count) job boards")
                    }
                }.disabled(discovering || refreshingCatalog || model.searching)
            }
            Section("Adding companies automatically") {
                Toggle("Use the shared company list (updates every day)", isOn: model.binding(\.useCatalog))
                LabeledContent("Minimum reputation for shared-list companies") {
                    HStack { Slider(value: Binding(get: { Double(s.minReputation) }, set: { var x = model.settings; x.minReputation = Int($0); model.settings = x }), in: 0...100, step: 5); Text("\(s.minReputation)").frame(width: 34) }
                }
                Toggle("Add employers I find on job boards to my companies", isOn: model.binding(\.autoAddCompanies))
                Stepper("…once they have at least \(s.autoAddMinJobs) matching listing\(s.autoAddMinJobs == 1 ? "" : "s")", value: model.binding(\.autoAddMinJobs), in: 1...10)
                Button(refreshingCatalog ? "Updating shared list…" : "Update shared list now") {
                    refreshingCatalog = true
                    Task {
                        defer { refreshingCatalog = false }
                        let n = await Catalog.refresh(model.store, force: true)
                        model.reload()
                        model.show(n.isEmpty ? "Shared list is up to date" : "Added \(n.count) companies")
                    }
                }.disabled(discovering || refreshingCatalog || model.searching)
            }
            Section("Job boards") {
                LabeledContent("Enabled job boards", value: "\(enabledCount) of \(boards.count)")
                LabeledContent("Configured for current work modes", value: "\(readyCount)")
                Text("Configured means enabled, compatible with your selected work arrangements and required API fields are filled. It does not guarantee a working connection.").font(.sCaption).foregroundStyle(.secondary)
                TextField("Find a job board", text: $boardQuery)
                Picker("Show boards", selection: $boardStatus) {
                    Text("All").tag("all")
                    Text("Enabled").tag("enabled")
                    Text("Disabled").tag("disabled")
                    Text("Needs keys").tag("keys")
                    Text("Configured").tag("ready")
                }
                HStack {
                    Button("Enable shown") { setBoards(visible.map(\.name), enabled: true) }
                        .disabled(visible.isEmpty || model.searching)
                    Button("Disable shown…") { confirmDisable = true }
                        .disabled(visible.isEmpty || model.searching)
                }
                .confirmationDialog("Disable the \(visible.count) displayed job boards?", isPresented: $confirmDisable) {
                    Button("Disable shown boards", role: .destructive) { setBoards(visible.map(\.name), enabled: false) }
                } message: { Text("Other boards and saved employers are unchanged.") }
                if visible.isEmpty {
                    Text("No matching job boards").foregroundStyle(.secondary)
                }
                ForEach(visible, id: \.name) { src in
                    Toggle(isOn: Binding(get: { !model.settings.disabledBoards.contains(src.name) }, set: { on in
                        var x = model.settings
                        if on { x.disabledBoards.removeAll { $0 == src.name } } else { x.disabledBoards.append(src.name) }
                        model.settings = x
                    })) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(src.name)
                            if !src.credentialsConfigured(s) {
                                Text("API credentials needed").font(.sCaption).foregroundStyle(.secondary)
                            } else if !src.supports(s.workModes) {
                                Text("Not used for current work arrangements").font(.sCaption).foregroundStyle(.secondary)
                            } else if !disabled.contains(src.name) {
                                Text("Configured").font(.sCaption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            Section("Free keys for more job boards") {
                TextField("USAJOBS email", text: model.binding(\.usajobsEmail))
                SecureField("USAJOBS key (developer.usajobs.gov)", text: model.binding(\.usajobsKey))
                TextField("Adzuna app ID", text: model.binding(\.adzunaId))
                SecureField("Adzuna app key (developer.adzuna.com)", text: model.binding(\.adzunaKey))
                SecureField("Jooble key (jooble.org/api/about)", text: model.binding(\.joobleKey))
            }
        }.formStyle(.grouped)
    }

    private func setBoards(_ names: [String], enabled: Bool) {
        var next = model.settings
        var disabled = Set(next.disabledBoards)
        if enabled { disabled.subtract(names) } else { disabled.formUnion(names) }
        next.disabledBoards = disabled.sorted()
        model.settings = next
    }
}

struct SafetySettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section("Employer source checks") {
                Toggle("Only show jobs from verified employers", isOn: model.binding(\.onlyVerified))
                Text("The badge indicates a matching employer source, not that the job is legitimate. Job-board listings that use a big brand's name (Amazon, Walmart, CVS…) without going to that brand's own site are always left out.")
                    .font(.sCaption).foregroundStyle(.secondary)
            }
            Section("Scam filter") {
                Picker("How strict", selection: model.binding(\.scamLevel)) {
                    Text("Relaxed — fewer detections").tag("relaxed")
                    Text("Normal").tag("normal")
                    Text("Strict — more detections").tag("strict")
                }.pickerStyle(.radioGroup)
                Text("Screening can reduce exposure to suspicious listings, but it won’t catch every scam. Critical checks apply to every source, including requests for money, private login codes or remote control of your device.")
                    .font(.sCaption).foregroundStyle(.secondary)
                Toggle("Job-board listings must lead to the company's own application page", isOn: model.binding(\.requireDirectLink))
            }
            Section("Companies you marked as reviewed") {
                if model.settings.trustCompanies.isEmpty { Text("None").foregroundStyle(.secondary) }
                ForEach(model.settings.trustCompanies, id: \.self) { c in
                    HStack {
                        Text(c); Spacer()
                        Button("Remove") { var x = model.settings; x.trustCompanies.removeAll { $0 == c }; model.settings = x }
                    }
                }
            }
        }.formStyle(.grouped)
    }
}

struct StarSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section("How stars work") {
                Text("Every job gets up to 6 stars from five parts: pay & benefits (up to 2), and employer, listing signals, requirements and fits your life (up to 1 each). Pay that isn't listed counts as average, since most postings leave it out. Open a job's details to see what helped and what didn't.")
                    .font(.sCallout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Section("How much each part counts") {
                weight("Pay & benefits (pay, health insurance, other benefits)", \.weightPay)
                weight("Employer (your companies, the employer's own site)", \.weightCompany)
                weight("Listing signals (scam and stale-posting checks)", \.weightReal)
                weight("Requirements (degree, experience, works on a Mac)", \.weightDegree)
                weight("Fits your life (your state, daytime hours, employee not 1099)", \.weightFit)
                Button("Reset to normal") {
                    var x = model.settings
                    x.weightCompany = 1; x.weightPay = 1; x.weightDegree = 1; x.weightReal = 1; x.weightFit = 1
                    model.settings = x
                }
            }
            Text("Changing these re-rates your current results right away.").font(.sCaption).foregroundStyle(.secondary)
        }.formStyle(.grouped)
    }
    private func weight(_ label: String, _ kp: WritableKeyPath<ScoutSettings, Double>) -> some View {
        LabeledContent(label) {
            HStack {
                Slider(value: model.binding(kp), in: 0...3, step: 0.25)
                Text(model.settings[keyPath: kp] == 0 ? "off" : "×" + model.settings[keyPath: kp].formatted()).frame(width: 44)
            }
        }
    }
}

struct AppearanceSettings: View {
    @AppStorage(AppModel.rememberTabKey) private var rememberTab = true
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Form {
            Picker("Accent color", selection: model.binding(\.accent)) {
                ForEach(perchAccentOptions, id: \.self) { c in
                    Label { Text(perchAccentName(c)) } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(appAccent(c, scheme: scheme))
                    }.tag(c)
                }
            }
            Picker("Appearance", selection: model.binding(\.appearance)) {
                Text("Match my Mac").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark")
            }.pickerStyle(.segmented)
            Picker("Text size", selection: model.binding(\.textSize)) {
                Text("Small").tag("small"); Text("Normal").tag("normal"); Text("Large").tag("large"); Text("Extra large").tag("xlarge")
            }.pickerStyle(.segmented)
            Text("Changes the size of all text in JobPerch.").font(.sCaption).foregroundStyle(.secondary)
            Picker("Background", selection: model.binding(\.backdrop)) {
                Text("Midnight black (always dark)").tag("midnight"); Text("Deep ocean (dark)").tag("deep"); Text("Soft tint (lighter)").tag("soft")
            }.pickerStyle(.segmented)
            Toggle("Solid cards instead of glass", isOn: model.binding(\.reduceGlass))
            Toggle("Hide the page header while scrolling down", isOn: model.binding(\.autoHidePageHeader))
            Text("Turn off to keep page titles and navigation context visible while scrolling.").font(.sCaption).foregroundStyle(.secondary)
            Toggle("Reopen the last tab after quitting or updating", isOn: $rememberTab)
            Picker(rememberTab ? "Fallback start page" : "Open the app to", selection: model.binding(\.startPage)) {
                Text("Today").tag("today"); Text("Jobs").tag("jobs"); Text("Applied").tag("applied"); Text("My Companies").tag("companies"); Text("Achievements").tag("achievements"); Text("History").tag("history")
            }
            Section("Job card presets") {
                ForEach(JobCardPreset.allCases) { preset in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(preset.title).font(.sBody.bold())
                            Text(preset.description).font(.sCaption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Apply") {
                            var next = model.settings; preset.apply(to: &next); model.settings = next
                        }.accessibilityLabel("Apply \(preset.title) job card preset")
                    }
                }
                Text("Changes job-card presentation only. Your search criteria and theme are unchanged.").font(.sCaption).foregroundStyle(.secondary)
            }
            Section("On each job") {
                Toggle("Company initials badge", isOn: model.binding(\.showCompanyBadges))
                Toggle("Star rating", isOn: model.binding(\.showStars))
                Toggle("Pay", isOn: model.binding(\.showPay))
                Picker("Show pay", selection: model.binding(\.payDisplay)) {
                    Text("As listed").tag("listed"); Text("Per hour").tag("hourly"); Text("Per year").tag("yearly")
                }.disabled(!model.settings.showPay)
                Toggle("Location and who can apply", isOn: model.binding(\.showLocation))
                Toggle("Effort and time to apply", isOn: model.binding(\.showApplyTime))
                Toggle("Estimated competition", isOn: model.binding(\.showCompetition))
                Toggle("Verified employer tag", isOn: model.binding(\.showVerified))
                Toggle("Matching resume skills", isOn: model.binding(\.showSkills))
                Toggle("One-line description", isOn: model.binding(\.showSummaries))
                Toggle("Compact rows", isOn: model.binding(\.compactRows))
            }
            Toggle("Top picks above the job list", isOn: model.binding(\.showTopPicks))
            Toggle("Show repeat postings (same job, same company) as one row", isOn: model.binding(\.collapseRepeats))
            Toggle("Celebrate new achievements", isOn: model.binding(\.showCelebrations))
            Picker("Sort jobs by", selection: model.binding(\.sortBy)) {
                Text("Most stars (all types together)").tag("stars"); Text("Best match for my resume").tag("match"); Text("Keyword relevance").tag("relevance"); Text("Newest first").tag("new"); Text("Recently retrieved").tag("retrieved"); Text("Highest pay").tag("pay"); Text("Closing soonest").tag("closing"); Text("Company A–Z").tag("company")
                Text("Job type").tag("type"); Text("Industry").tag("industry"); Text("Least competition").tag("competition"); Text("Quickest to apply").tag("quick")
            }
        }.formStyle(.grouped)
    }
}

struct BehaviorSettings: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false
    @State private var confirmClearBrowser = false
    @State private var confirmClearHistory = false
    @State private var confirmResetBrowser = false
    @State private var confirmClearBookmarks = false
    @State private var showWebsiteData = false
    var body: some View {
        Form {
            Section("Applying") {
                Toggle("Use the in-app application browser", isOn: model.binding(\.useApplicationBrowser))
                    .help("On by default. Turn off to use your selected external browser for Apply links.")
                Text("Apply opens inside JobPerch by default. Open in External Browser always uses the browser selected below, including its extensions and existing sign-ins.")
                    .font(.sCaption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Picker("External browser", selection: model.binding(\.openLinksWith)) {
                    Text("My default browser").tag("default"); Text("Safari").tag("safari"); Text("Google Chrome").tag("chrome")
                    Text("Firefox").tag("firefox"); Text("Microsoft Edge").tag("edge"); Text("Brave").tag("brave"); Text("Arc").tag("arc")
                }
                .help("Used by Open in External Browser and by Apply when the in-app browser is disabled. If the chosen browser is unavailable, macOS uses your system default.")
                Toggle("Mark a job as applied when I click Apply", isOn: model.binding(\.markAppliedOnApply))
            }
            Section("Application browser privacy") {
                Toggle("Remember website logins and sessions", isOn: model.binding(\.rememberBrowserSessions))
                Toggle("Remember browsing history", isOn: model.binding(\.rememberBrowserHistory))
                Toggle("Block common advertising and analytics requests", isOn: model.binding(\.browserBlockTrackers))
                Text("Optional lightweight protection for new application windows. It is not a full ad blocker and does not import Safari extensions. If a career site fails, disable protection in its browser tools and reload.")
                    .font(.sCaption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Toggle("Show job details when opening the application browser", isOn: model.binding(\.browserShowJobDetails))
                Toggle("Confirm before reloading an application page", isOn: model.binding(\.browserConfirmReload))
                Toggle("Confirm before closing an unfinished application", isOn: model.binding(\.browserConfirmClose))
                Text("Active downloads and sign-in windows always prompt before closing. Keep open returns to your jobs without discarding the live page.")
                    .font(.sCaption).foregroundStyle(.secondary)
                Text("Changes to session storage take effect in new application windows. Private sessions do not record history. Right-click a job to open it privately without changing your default. Websites decide when their login sessions expire; JobPerch does not save passwords.")
                    .font(.sCaption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Clear browser bookmarks…", role: .destructive) { confirmClearBookmarks = true }
                Button("Clear browsing history…", role: .destructive) { confirmClearHistory = true }
                    .disabled(model.clearingBrowserData)
                Button("Manage website data…") { showWebsiteData = true }
                    .disabled(model.clearingBrowserData)
                Button("Clear website data and history…", role: .destructive) { confirmClearBrowser = true }
                    .disabled(model.clearingBrowserData)
                if model.clearingBrowserData { ProgressView().controlSize(.small) }
            }
            Section("Reset preferences") {
                Button("Reset browser preferences…") { confirmResetBrowser = true }
                Text("Restores browser controls without deleting website data, bookmarks or history.").font(.sCaption).foregroundStyle(.secondary)
                Button("Reset all settings…", role: .destructive) { confirmReset = true }.disabled(model.searching)
                Text("Keeps your selected states, API keys, trusted companies, personal details, answers, alerts, quick topics and typing speeds. Saved jobs, resume and applications are not deleted. Other preferences return to defaults.").font(.sCaption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showWebsiteData) {
            BrowserWebsiteDataView().environment(model)
        }
        .confirmationDialog("Remove all browser bookmarks?", isPresented: $confirmClearBookmarks) {
            Button("Remove bookmarks", role: .destructive) { model.clearApplicationBrowserBookmarks() }
        } message: {
            Text("Removes browser bookmarks only, not saved jobs or application records.")
        }
        .confirmationDialog("Clear application browser data?", isPresented: $confirmClearBrowser) {
            Button("Clear and sign out of websites", role: .destructive) { model.clearApplicationBrowserData() }
        } message: {
            Text("Closes embedded application windows and clears their cookies, website storage and browsing history. Browser bookmarks, external browsers and job records are not affected.")
        }
        .confirmationDialog("Clear browsing history?", isPresented: $confirmClearHistory) {
            Button("Clear history", role: .destructive) { model.clearApplicationBrowserHistory() }
        } message: {
            Text("Removes JobPerch's embedded browsing history, not website logins, bookmarks or application records.")
        }
        .confirmationDialog("Reset browser preferences?", isPresented: $confirmResetBrowser) {
            Button("Reset browser preferences") {
                var next = model.settings
                next.resetBrowserPreferences()
                model.settings = next
                model.show("Browser preferences reset")
            }
        } message: { Text("Only browser and Apply preferences are changed.") }
        .confirmationDialog("Reset all settings to how they started?", isPresented: $confirmReset) {
            Button("Reset settings", role: .destructive) {
                guard !model.searching else { return }
                model.settings = model.settings.resetPreservingPersonalData()
                model.show("Settings reset; personal data kept")
            }
        } message: {
            Text("Your personal details, answers, alerts, API keys, trusted companies and selected states will be kept. Other preferences will return to defaults.")
        }
    }
}

/// Quality-of-life options and your data.
struct ComfortSettings: View {
    @Environment(AppModel.self) private var model
    @State private var exporting = false
    @State private var importing = false
    @State private var backupDoc: BackupDoc?
    @State private var pendingRestore: Data?
    @State private var confirmNotificationReset = false
    var body: some View {
        Form {
            Section("While searching") {
                Toggle("Keep my Mac awake during a search", isOn: model.binding(\.keepAwake))
                Toggle("Skip automatic searches in Low Power Mode", isOn: model.binding(\.skipAutoOnLowPower))
                Toggle("Play a sound when a search finishes", isOn: model.binding(\.searchDoneSound))
                Toggle("Show the number of new jobs on the Dock icon", isOn: model.binding(\.dockBadge))
            }
            Section("Favorites and saved jobs") {
                Toggle("Jobs at favorite companies go first", isOn: model.binding(\.favoritesFirst))
                LabeledContent("Saved jobs", value: "\(model.state.savedJobs.count)")
                LabeledContent("Favorite companies", value: "\(model.state.favoriteCompanies.count)")
            }
            Section("Achievements") {
                ResetAchievementsButton()
            }
            Section("Sounds") {
                SoundPicker(title: "When a search finishes", key: \.searchSound)
                SoundPicker(title: "When you earn an achievement", key: \.unlockSound)
                LabeledContent("Volume") { Slider(value: model.binding(\.soundVolume), in: 0...1) }
            }
            Section("More notifications") {
                Toggle("Notify me when I earn an achievement", isOn: model.binding(\.notifyAchievements))
                Toggle("Show total and new job counts after every search", isOn: model.binding(\.notifySearchDone))
                Button("Reset notification and sound preferences…") { confirmNotificationReset = true }
            }
            Section("Daily goal") {
                Stepper(model.settings.dailyGoal == 0 ? "No daily goal" : "Apply to \(model.settings.dailyGoal) job\(model.settings.dailyGoal == 1 ? "" : "s") a day", value: model.binding(\.dailyGoal), in: 0...30)
                Toggle("Remind me if I haven't reached it", isOn: model.binding(\.goalReminder)).disabled(model.settings.dailyGoal == 0)
                Picker("Remind me at", selection: model.binding(\.goalReminderHour)) {
                    ForEach(0..<24) { h in Text(String(format: "%02d:00", h)).tag(h) }
                }.disabled(!model.settings.notify || model.settings.dailyGoal == 0 || !model.settings.goalReminder)
                Toggle("Your week: a summary every Sunday evening", isOn: model.binding(\.weeklyReport))
            }
            Section("Hidden jobs") {
                LabeledContent("Jobs you've hidden", value: "\(model.state.hidden.count)")
                Button("Show all hidden jobs again") { model.unhideAll() }.disabled(model.state.hidden.isEmpty)
            }
            Section("Your data") {
                LabeledContent("Companies", value: "\(model.companies.count)")
                LabeledContent("Applications", value: "\(model.state.tracker.count)")
                Button("Back up my data…") {
                    if let d = model.store.backup() { backupDoc = BackupDoc(data: d); exporting = true }
                }
                .help("Saves your companies, applications, saved jobs, alerts, settings and history in one file")
                Text("Backups contain personal application data and API keys. Keep exported files private.").font(.sCaption).foregroundStyle(.secondary)
                Button("Restore from a backup…") { importing = true }.disabled(model.searching)
                Button("Open automatic backups") {
                    let f = model.store.dir.appendingPathComponent("Backups", isDirectory: true)
                    try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(f)
                }
                .help("A full backup is saved automatically before every update (the last 5 are kept)")
                Button("Open the data folder in Finder") { NSWorkspace.shared.open(model.store.dir) }
                Button("Clear saved web pages (cache)") { model.clearCache() }
                Button("Open the log") { NSWorkspace.shared.open(model.store.dir.appendingPathComponent("log.txt")) }
            }
            Section("Keyboard shortcuts") {
                LabeledContent("Find jobs", value: "⌘R")
                LabeledContent("Stop a search", value: "⌘.")
                LabeledContent("Go to Jobs, Saved, More Job Sites, Companies, Add, Applied, Achievements, History", value: "⌘1 – ⌘8")
                LabeledContent("Settings window", value: "⌘,")
            }
        }.formStyle(.grouped)
        .fileExporter(isPresented: $exporting, document: backupDoc, contentType: .json,
                      defaultFilename: "JobPerch backup \(Date().formatted(.iso8601.year().month().day()))") { r in
            if case .success = r { model.show("Backup saved") }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in
            if case .success(let url) = r {
                let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
                pendingRestore = try? Data(contentsOf: url)
                if pendingRestore == nil { model.show("Couldn't read that file") }
            }
        }
        .confirmationDialog("Reset notification and sound preferences?", isPresented: $confirmNotificationReset) {
            Button("Reset preferences") {
                var next = model.settings
                next.resetNotificationPreferences()
                model.settings = next
                model.show("Notification preferences reset")
            }
        } message: { Text("Your daily goal, search schedule and personal data will not change.") }
        .confirmationDialog("Replace your data with this backup?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } })) {
            Button("Restore", role: .destructive) {
                guard !model.searching, let d = pendingRestore else { pendingRestore = nil; return }
                do { try model.store.restore(d); model.reload(); model.show("Backup restored") }
                catch { model.show("Could not read this JobPerch or WFHbook backup") }
                pendingRestore = nil
            }
        } message: {
            Text("Your current data is saved first as “before-restore-backup.json” in the data folder, just in case.")
        }
    }
}

struct BackupDoc: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct ResumeSettings: View {
    @Environment(AppModel.self) private var model
    @State private var importing = false
    var body: some View {
        Form {
            Section("Resume match") {
                Text("Add your resume and each job shows a match % and which of its skills you have. It stays on your Mac. You can also drag your resume file onto the JobPerch window, or use the Add your resume button on the Jobs page.").foregroundStyle(.secondary)
                if !model.state.resumeName.isEmpty {
                    LabeledContent("Resume", value: model.state.resumeName)
                    Text(model.state.resumeSkills.joined(separator: ", ")).font(.sCaption)
                }
                HStack {
                    Button(model.state.resumeName.isEmpty ? "Choose resume…" : "Replace resume…") { importing = true }
                    if !model.state.resumeName.isEmpty { Button("Remove resume", role: .destructive) { model.removeResume() } }
                }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importing, allowedContentTypes: AppModel.resumeTypes) { r in
            if let u = try? r.get() { model.importResume(u) }
        }
    }
}

/// Plain text from a resume: PDF, Word (.docx), RTF, HTML or text.
func resumeText(_ u: URL) -> String {
    if u.pathExtension.lowercased() == "pdf" { return PDFDocument(url: u)?.string ?? "" }
    if let a = try? NSAttributedString(url: u, options: [:], documentAttributes: nil) { return a.string }
    return (try? String(contentsOf: u, encoding: .utf8)) ?? ""
}

struct ResetAchievementsButton: View {
    @Environment(AppModel.self) private var model
    @State private var confirm = false
    var body: some View {
        Button("Reset achievements…", role: .destructive) { confirm = true }
            .confirmationDialog("Start your achievements over?", isPresented: $confirm) {
                Button("Reset achievements", role: .destructive) { model.resetAchievements() }
            } message: {
                Text("Earned badges and progress are cleared, and only new searches and applications count. Your applications themselves are kept.")
            }
    }
}

/// Picks one of the Mac's built-in sounds, with a preview.
struct SoundPicker: View {
    @Environment(AppModel.self) private var model
    let title: String
    let key: WritableKeyPath<ScoutSettings, String>
    static let sounds = ["off", "Glass", "Hero", "Purr", "Ping", "Pop", "Tink", "Funk", "Blow", "Bottle", "Frog", "Morse", "Submarine", "Sosumi", "Basso"]
    var body: some View {
        HStack {
            Picker(title, selection: model.binding(key)) {
                ForEach(Self.sounds, id: \.self) { Text($0 == "off" ? "No sound" : $0).tag($0) }
            }
            Button { model.play(model.settings[keyPath: key]) } label: { Image(systemName: "play.circle") }
                .buttonStyle(.borderless).help("Play").disabled(model.settings[keyPath: key] == "off")
        }
    }
}

/// Your details, saved once and copied into application forms from each job's … menu.
struct MyDetailsSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section {
                Text("Save these once, then copy them into application forms from any job's … menu › Copy my details. They stay on this Mac and are never sent anywhere.")
                    .font(.sCallout).foregroundStyle(.secondary)
            }
            Section {
                ForEach(myDetailFields, id: \.key) { f in
                    if f.key == "pitch" || f.key == "why" {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(f.label)
                            TextEditor(text: binding(f.key)).font(.sBody).frame(minHeight: 60)
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.3)))
                        }
                    } else {
                        HStack {
                            TextField(f.label, text: binding(f.key), prompt: Text(f.prompt))
                            Button { copyText(model.settings.myDetails[f.key] ?? ""); model.show("\(f.label) copied") } label: { Image(systemName: "doc.on.doc") }
                                .buttonStyle(.borderless).help("Copy").disabled((model.settings.myDetails[f.key] ?? "").isEmpty)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
    private func binding(_ key: String) -> Binding<String> {
        Binding(get: { model.settings.myDetails[key] ?? "" }, set: { v in var x = model.settings; x.myDetails[key] = v; model.settings = x })
    }
}

/// Your answers to the questions applications ask. Empty answers use JobPerch's draft.
struct AnswersSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section {
                Text("Write each answer once and copy it into any application from the job's … menu › Copy an answer. Leave one empty to use JobPerch's draft. These are filled in for each job: {company}, {title}, {name}, {years} of experience, {experience}, {skills} and {schedule}; the salary answer works out {ask} from the job's posted pay. Your answers stay on this Mac.")
                    .font(.sCallout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(applicationQuestions) { q in
                Section(q.question) {
                    let mine = model.settings.answers[q.key] ?? ""
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: binding(q.key)).font(.sBody).frame(minHeight: 80)
                        if mine.isEmpty {
                            Text(q.draft).font(.sBody).foregroundStyle(.tertiary).padding(.horizontal, 5).padding(.vertical, 1).allowsHitTesting(false)
                        }
                    }
                    HStack {
                        if mine.isEmpty {
                            Button("Start from the draft") { set(q.key, q.draft) }
                            Text(q.draft.contains("___") ? "Fill in the blanks (___) with a real moment of yours." : "Using JobPerch's draft.").font(.sCaption).foregroundStyle(.secondary)
                        } else {
                            Button("Go back to the draft") { set(q.key, "") }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
    private func binding(_ key: String) -> Binding<String> {
        Binding(get: { model.settings.answers[key] ?? "" }, set: { set(key, $0) })
    }
    private func set(_ key: String, _ v: String) { var x = model.settings; x.answers[key] = v; model.settings = x }
}
