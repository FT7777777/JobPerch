import SwiftUI
import ScoutCore

struct JobsView: View {
    @Environment(AppModel.self) private var model
    @State private var applyQueue: ApplyQueue?
    @FocusState private var listFocused: Bool
    /// What's typed in the search box. It's applied a moment after you stop typing, so typing stays quick.
    @State private var searchText = ""
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        let s = model.settings
        let shown = model.shownJobs
        // Rebuilt only when the jobs, your filters, or what you've applied to, hidden, saved or favorited change.
        let key = [model.state.hidden.count, model.state.tracker.count, model.state.savedJobs.count,
                   model.favoriteSet.count, model.reloads, model.state.applied.count]
        let jobs = model.listCache.get(settings: s, key: key, source: shown) { model.filteredJobs(shown, s) }
        let secs = model.listCache.sections { sections(jobs, s) }
        let grouped = secs.count > 1
        ScrollViewReader { proxy in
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
                if s.showTopPicks && model.viewingHistory == nil && !model.searching {
                    TopPicks(jobs: jobs, startPlan: { applyQueue = ApplyQueue(jobs: $0) })
                }
                FilterBar(query: $searchText, count: jobs.count, companies: model.listCache.companyCount, new: model.listCache.newCount,
                          startApplying: { applyQueue = ApplyQueue(jobs: jobs.filter { !model.isApplied($0) }) })
                if model.results.isEmpty && model.state.lastScan == nil {
                    WelcomeCard()
                } else if jobs.isEmpty {
                    ContentUnavailableView(model.results.isEmpty ? "No jobs yet" : "No jobs match",
                                           systemImage: "magnifyingglass",
                                           description: Text(model.results.isEmpty ? "Click \(model.settings.searchButtonTitle) above to search \(model.companies.filter(\.enabled).count) companies and the job boards." : "No results match. Run a new search after changing work arrangements, or adjust your filters."))
                        .padding(.top, 40)
                } else {
                    if grouped {
                        HStack {
                            Spacer()
                            let allClosed = secs.allSatisfy { model.collapsedSections.contains($0.title) }
                            Button {
                                withAnimation(.snappy) {
                                    if allClosed { model.collapsedSections.subtract(secs.map(\.title)) }
                                    else { model.collapsedSections.formUnion(secs.map(\.title)) }
                                }
                            } label: {
                                Label(allClosed ? "Expand all" : "Collapse all", systemImage: allClosed ? "chevron.down.2" : "chevron.up.2")
                            }
                            .buttonStyle(.borderless).font(.sCallout)
                        }
                    }
                    ForEach(secs, id: \.title) { sec in
                        JobSection(title: sec.title, jobs: sec.jobs, showCategory: s.groupBy != "type", collapsible: grouped)
                    }
                }
            }
            .padding(20)
        }
        .focusable()
        .focusEffectDisabled()
        // Today's plan started from the Today page.
        .onAppear { if let p = model.planRequest { model.planRequest = nil; applyQueue = ApplyQueue(jobs: p) } }
        .onChange(of: model.planRequest?.count ?? 0) { if let p = model.planRequest { model.planRequest = nil; applyQueue = ApplyQueue(jobs: p) } }
        .focused($listFocused)
        .onAppear { listFocused = true }
        .onChange(of: model.selectedJob) { if model.selectedJob != nil { listFocused = true } }
        .onKeyPress(phases: .down) { press in
            // Ignore unrelated shortcuts before flattening potentially thousands of jobs.
            guard press.modifiers.subtracting([.numericPad, .function]).isEmpty,
                  press.key == .downArrow || press.key == .upArrow || press.key == .space ||
                  press.key == .return || ["s", "h", "c"].contains(press.characters.lowercased()) else { return .ignored }
            let ordered = grouped ? secs.filter { !model.collapsedSections.contains($0.title) }.flatMap(\.jobs) : jobs
            return handleKey(press, ordered, proxy)
        }
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: "Search jobs")
        .searchSuggestions { SearchSuggestions(typed: searchText) }
        .onAppear { searchText = model.settings.viewQuery }
        .onChange(of: searchText) { _, t in
            searchTask?.cancel()
            searchTask = Task {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard !Task.isCancelled, t != model.settings.viewQuery else { return }
                var s = model.settings; s.viewQuery = t; model.settings = s
            }
        }
        // Cleared somewhere else (the search tag under the filters): show it here too.
        .onChange(of: model.settings.viewQuery) { _, q in if q != searchText { searchText = q } }
        .sheet(item: $applyQueue) { q in
            ApplyModeView(queue: q.jobs).environment(model).modifier(AppLook(s: model.settings))
        }
    }

    /// Arrow keys move between jobs; Space opens details; Return applies; S saves; H hides; C opens the company.
    private func handleKey(_ press: KeyPress, _ ordered: [Job], _ proxy: ScrollViewProxy) -> KeyPress.Result {
        guard press.modifiers.subtracting([.numericPad, .function]).isEmpty, !ordered.isEmpty else { return .ignored }
        let i = ordered.firstIndex { $0.id == model.selectedJob }
        func select(_ n: Int) {
            let id = ordered[max(0, min(ordered.count - 1, n))].id
            model.selectedJob = id
            withAnimation(.easeInOut(duration: 0.15)) { proxy.scrollTo(id, anchor: .center) }
        }
        switch press.key {
        case .downArrow: select(i.map { $0 + 1 } ?? 0); return .handled
        case .upArrow: select(i.map { $0 - 1 } ?? 0); return .handled
        default: break
        }
        guard let i else { return .ignored }
        let j = ordered[i]
        if press.key == .space { model.toggleExpanded(j.id); return .handled }
        if press.key == .return { model.apply(j); return .handled }
        switch press.characters.lowercased() {
        case "s": model.toggleSaved(j); return .handled
        case "h":
            let next = i + 1 < ordered.count ? ordered[i + 1].id : (i > 0 ? ordered[i - 1].id : nil)
            model.hide(j); model.selectedJob = next
            return .handled
        case "c": model.companySheet = CompanyRef(name: j.company); return .handled
        default: return .ignored
        }
    }

     /// Splits the (already sorted) list into sections by the chosen grouping.
    private func sections(_ jobs: [Job], _ s: ScoutSettings) -> [CachedJobSection] {
        func by(_ key: (Job) -> String, order: [String]) -> [CachedJobSection] {
            var buckets: [String: [Job]] = [:]
            for j in jobs { buckets[key(j), default: []].append(j) }
            let known = Set(order)
            let extra = buckets.keys.filter { !known.contains($0) }.sorted()
            return (order + extra).compactMap { k in buckets[k].map { CachedJobSection(title: k, jobs: $0) } }
        }
        switch s.groupBy {
        case "type": return by({ $0.category }, order: Categories.all + [Cat.extra])
        case "industry": return by({ model.industry(of: $0) }, order: industries)
        case "company": return by({ $0.company }, order: [])
        case "employment": return by({ $0.jobType.isEmpty ? "Not stated" : $0.jobType }, order: ["Full-time", "Part-time", "Contract", "Temporary", "Seasonal", "Internship", "Not stated"])
        default:
            let label = ["stars": "All jobs by stars", "new": "Newest first", "pay": "Highest pay first", "company": "Companies A–Z",
                         "type": "By job type", "industry": "By industry", "quick": "Quickest to apply first", "competition": "Least competition first", "match": "Best match for your resume first", "closing": "Closing soonest first"][s.sortBy] ?? "All jobs"
            return [CachedJobSection(title: label, jobs: jobs)]
        }
    }

}

/// The big search button at the top of Jobs, which becomes a live progress panel while searching.
struct ProgressCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let p = model.progress
        let fraction = min(1.0, max(0.0, Double(p.done) / Double(max(p.total, 1))))
        let pct = Int(fraction * 100)
        VStack(alignment: .leading, spacing: 12) {
            if p.running {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().strokeBorder(Color.accentColor.opacity(0.15), lineWidth: 5)
                        Circle().trim(from: 0, to: fraction)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .padding(2.5)
                        Image(systemName: "magnifyingglass").font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(width: 52, height: 52)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.86), value: fraction)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Finding jobs · \(pct)%").font(.sTitle2.bold())
                        Text(p.current.isEmpty ? p.message : "Checking " + p.current)
                            .foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(p.found)").font(.sLargeTitle.bold().monospacedDigit()).contentTransition(.numericText())
                        Text("jobs found so far").font(.sCaption).foregroundStyle(.secondary)
                    }
                    Button(role: .destructive) { model.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                        .controlSize(.large)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.accentColor.opacity(0.13))
                        Capsule().fill(LinearGradient(colors: [.teal, Color.accentColor], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * CGFloat(fraction))
                    }
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.86), value: fraction)
                }
                .frame(height: 9)
                .accessibilityLabel("Search progress")
                .accessibilityValue("\(pct) percent")
                Text("\(p.done) of \(p.total) companies and job boards checked. New jobs appear below as they're found, and you can keep working.")
                    .font(.sCallout).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 14) {
                    Button { model.search() } label: {
                        Label(model.settings.searchButtonTitle, systemImage: "magnifyingglass")
                            .font(.sTitle3.bold()).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.extraLarge)
                    .help(model.settings.pullSearchSensitivity == .off
                          ? "Search every company and job board for new jobs (⌘R)."
                          : "Search for new jobs (⌘R), or pull down until Release to search appears. Change sensitivity in Searching settings.")
                    VStack(alignment: .leading, spacing: 2) {
                        if let last = model.state.lastScan {
                            HStack(spacing: 8) {
                                Text("Last searched " + last.formatted(.relative(presentation: .named))).font(.sHeadline)
                                Button { model.page = .history } label: { Label("Past searches", systemImage: "clock.arrow.circlepath") }
                                    .buttonStyle(.link).font(.sCallout)
                                    .help("See and reopen your last 30 searches")
                            }
                        } else {
                            Text("You haven't searched yet").font(.sHeadline)
                        }
                        Text(p.message.isEmpty ? "Checks \(model.companies.filter(\.enabled).count) companies and the job boards, usually in 1–2 minutes." : p.message)
                            .font(.sCallout).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                }
            }
            WorkModePicker().disabled(p.running)
            SearchPresetPicker().disabled(p.running)
            JobTypeSearchPicker().disabled(p.running)
            AdvancedSearchParameters().disabled(p.running)
        }
        .padding(18).modernPanel(tint: .blue)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82), value: p.running)
    }
}

/// Apply explicit search settings without starting a network search.
private struct SearchPresetPicker: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Menu {
            ForEach(JobSearchPreset.allCases) { preset in
                Button(preset.title) {
                    var settings = model.settings
                    preset.apply(to: &settings)
                    model.settings = settings
                }
            }
        } label: {
            Label("Search presets", systemImage: "slider.horizontal.3")
        }
        .help("Change indicated search options. Contact center clears industry and job-category result filters; other filters and safety settings remain unchanged.")
    }
}

/// Shared picker for the actual next-search occupation selection.
private struct JobTypeSearchPicker: View {
    @Environment(AppModel.self) private var model
    @State private var expanded = false
    @State private var query = ""
    @State private var selectedOnly = false

    private func apply(_ types: [String], enabled: Bool) {
        var s = model.settings
        s.categories = Categories.updatingSelection(s.categories, categories: types, enabled: enabled)
        model.settings = s
    }

    var body: some View {
        let selected = Set(model.settings.categories)
        let matches = Categories.matchingSearchCategories(query)
        let visible = selectedOnly ? matches.filter { selected.contains($0) } : matches
        let visibleSet = Set(visible)
        let count = Categories.all.filter { selected.contains($0) }.count
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 10) {
                Menu {
                    ForEach(JobTypePreset.allCases) { preset in
                        Button(preset.title) {
                            var settings = model.settings
                            preset.apply(to: &settings)
                            model.settings = settings
                        }
                    }
                } label: { Label("Job type presets", systemImage: "briefcase") }
                .help("Replace selected job types. Contact center covers phone, chat, email and customer service across industries; it clears industry and job-category result filters.")
                TextField("Find job types or keywords (e.g. call center, payroll)", text: $query)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Toggle("Selected only", isOn: $selectedOnly).toggleStyle(.checkbox)
                    Spacer()
                    Button("Select all") { apply(Categories.all, enabled: true) }
                    Button("Clear all") { apply(Categories.all, enabled: false) }
                 }.buttonStyle(.link)
                HStack {
                    Button("Select visible") { apply(visible, enabled: true) }
                    Button("Clear visible") { apply(visible, enabled: false) }
                    Spacer()
                    Text("\(visible.count) matching types").font(.sCaption).foregroundStyle(.secondary)
                }.buttonStyle(.link).disabled(visible.isEmpty)
                if visible.isEmpty {
                    Text("No matching job types. Clear the category search or change Selected only.")
                        .font(.sCaption).foregroundStyle(.secondary)
                }
                ForEach(Categories.searchGroups.map(\.name), id: \.self) { groupName in
                    if let group = Categories.searchGroups.first(where: { $0.name == groupName }) {
                        let types = group.categories.filter { visibleSet.contains($0) }
                        if !types.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(groupName).font(.sHeadline)
                                    Spacer()
                                    Text("\(types.filter { selected.contains($0) }.count)/\(types.count)").font(.sCaption)
                                    Button("All") { apply(types, enabled: true) }
                                    Button("None") { apply(types, enabled: false) }
                                }.buttonStyle(.link)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), alignment: .leading)], alignment: .leading, spacing: 6) {
                                    ForEach(types, id: \.self) { type in
                                        Toggle(isOn: Binding(get: { model.settings.categories.contains(type) }, set: { apply([type], enabled: $0) })) {
                                            Label(type, systemImage: categoryIcon(type))
                                        }.toggleStyle(.checkbox)
                                    }
                                }
                            }
                        }
                    }
                }
                Text(count == 0 ? "No occupational categories selected. Only custom title keywords can match, if configured." : "Selections apply to the next search across your chosen work arrangements and states.")
                    .font(.sCaption).foregroundStyle(.secondary)
            }.padding(.top, 8)
        } label: {
            Label("Job types · \(count) of \(Categories.all.count) selected", systemImage: "briefcase.fill")
                .font(.sHeadline)
        }
    }
}

/// Search-time constraints, not just filters over previously downloaded results.
private struct AdvancedSearchParameters: View {
    @Environment(AppModel.self) private var model
    @State private var expanded = false

    private func binding<T>(_ key: WritableKeyPath<ScoutSettings, T>) -> Binding<T> {
        Binding(get: { model.settings[keyPath: key] }, set: { value in
            var settings = model.settings
            settings[keyPath: key] = value
            model.settings = settings
        })
    }

    private func choices(_ title: String, values: [String], key: WritableKeyPath<ScoutSettings, [String]>, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.sHeadline)
                Spacer()
                Button("Any") { binding(key).wrappedValue = [] }.buttonStyle(.link)
            }
            Text(detail).font(.sCaption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(values, id: \.self) { value in
                    Toggle(value, isOn: Binding(get: { model.settings[keyPath: key].contains(value) }, set: { on in
                        var settings = model.settings
                        var items = settings[keyPath: key]
                        if on && !items.contains(value) { items.append(value) }
                        if !on { items.removeAll { $0 == value } }
                        settings[keyPath: key] = items
                        model.settings = settings
                    })).toggleStyle(.checkbox)
                }
            }
        }
    }

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Posted within")
                    Picker("Posted within", selection: binding(\.days)) {
                        ForEach([1, 3, 7, 14, 30, 90, 365], id: \.self) { days in
                            Text(days == 365 ? "Any time" : "\(days) day\(days == 1 ? "" : "s")").tag(days)
                        }
                        if ![1, 3, 7, 14, 30, 90, 365].contains(model.settings.days) {
                            Text("Current (\(model.settings.days) days)").tag(model.settings.days)
                        }
                    }.labelsHidden().frame(maxWidth: 180)
                    Spacer()
                    Toggle("Known posting date only", isOn: binding(\.requirePostingDate))
                }
                HStack {
                    Toggle("Company career sites", isOn: binding(\.useSaved))
                    Toggle("Job boards", isOn: binding(\.useFeeds))
                    Toggle("Include senior roles", isOn: binding(\.includeSenior))
                }
                HStack {
                    Toggle("Salary listed", isOn: binding(\.requirePay))
                    Toggle("Direct application link", isOn: binding(\.requireDirectLink))
                    Toggle("Recheck all employers", isOn: binding(\.recheckAll))
                }
                Divider()
                Text("Search the full posting").font(.sHeadline)
                TextField("Required phrases, e.g. paid training, benefits", text: binding(\.requiredPostingPhrases))
                    .textFieldStyle(.roundedBorder)
                Picker("Match required phrases", selection: binding(\.matchAllPostingPhrases)) {
                    Text("Match all").tag(true)
                    Text("Match any").tag(false)
                }.pickerStyle(.segmented)
                TextField("Excluded phrases, e.g. commission only", text: binding(\.excludedPostingPhrases))
                    .textFieldStyle(.roundedBorder)
                Text("Separate phrases with commas or semicolons. Filters apply to the next search and check the title and available description. Matching is literal, not a guarantee of eligibility.")
                    .font(.sCaption).foregroundStyle(.secondary)
                Divider()
                choices("Employment type", values: ["Full-time", "Part-time", "Contract", "Temporary", "Seasonal", "Not stated"], key: \.searchEmploymentTypes, detail: "Match any selected type; none selected means any.")
                choices("Required benefits", values: ["Health insurance", "Dental", "Vision", "401(k)", "Paid time off", "Paid training", "Tuition help", "Sign-on bonus", "Bonuses", "Home office stipend", "Paid weekly", "Parental leave", "Employee perks"], key: \.searchRequiredBenefits, detail: "Require all selected benefits to be mentioned.")
                choices("Schedule", values: ["Monday–Friday", "Day shift", "Evening shift", "Night shift", "Overnight shift", "Swing shift", "Flexible schedule", "Weekends", "Rotating shifts", "On call"], key: \.searchSchedules, detail: "Match any selected schedule mentioned in the listing.")
                Toggle("Entry-level or no experience stated", isOn: binding(\.searchEntryLevelOnly))
                Toggle("Employer-provided equipment stated", isOn: binding(\.searchEquipmentProvided))
                Toggle("Hide remote jobs mentioning in-person attendance", isOn: binding(\.searchNoInPerson))
                HStack {
                    Text("Minimum hourly pay")
                    Slider(value: binding(\.minPayHourly), in: 0...100, step: 1)
                    Text(model.settings.minPayHourly == 0 ? "Any" : "$\(Int(model.settings.minPayHourly))/hr").monospacedDigit()
                }
                Text("Strict filters may omit legitimate jobs that don't mention a selected benefit or schedule. Check the original posting.")
                    .font(.sCaption).foregroundStyle(.secondary)
                Button("Clear additional posting filters") {
                    var s = model.settings
                    s.requirePostingDate = false
                    s.requiredPostingPhrases = ""
                    s.excludedPostingPhrases = ""
                    s.matchAllPostingPhrases = true
                    s.searchEmploymentTypes = []
                    s.searchRequiredBenefits = []
                    s.searchSchedules = []
                    s.searchEntryLevelOnly = false
                    s.searchEquipmentProvided = false
                    s.searchNoInPerson = false
                    model.settings = s
                }.buttonStyle(.borderless)
            }.padding(.top, 8)
        } label: {
            Label("Advanced search parameters", systemImage: "slider.horizontal.3").font(.sHeadline)
        }
    }
}

struct JobSection: View {
    @Environment(AppModel.self) private var model
    let title: String
    let jobs: [Job]
    let showCategory: Bool
    /// Groups (by job type, industry…) can be folded away by clicking their heading.
    var collapsible = false
    var body: some View {
        let closed = collapsible && model.collapsedSections.contains(title)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if collapsible {
                    Image(systemName: "chevron.right")
                        .font(.sCallout.bold()).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(closed ? 0 : 90))
                }
                if Categories.all.contains(title) || title == Cat.extra {
                    Image(systemName: categoryIcon(title)).font(.sTitle3).foregroundStyle(categoryColor(title))
                } else if industries.contains(title) {
                    Image(systemName: industryIcon(title)).font(.sTitle3).foregroundStyle(Color.accentColor)
                } else {
                    Circle().fill(categoryColor(title) == .gray ? Color.accentColor : categoryColor(title)).frame(width: 10, height: 10)
                }
                Text(title).font(.sTitle2.bold())
                Text("\(jobs.count)").font(.sCallout.bold().monospacedDigit()).padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.15), in: Capsule())
                if closed {
                    // A peek at what's inside while it's folded.
                    let names = Set(jobs.map(\.company))
                    Text(names.sorted().prefix(3).joined(separator: ", ") + (names.count > 3 ? "…" : ""))
                        .font(.sCallout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
            }
            .padding(.top, 6)
            .contentShape(Rectangle())
            .onTapGesture { if collapsible { withAnimation(.snappy) { model.toggleSection(title) } } }
            .help(collapsible ? (closed ? "Show these jobs" : "Hide these jobs") : "")
            if !closed {
                LazyVStack(spacing: 0) {   // only rows on screen are built, so long lists stay fast
                    ForEach(jobs) { j in
                        JobRow(job: j, showCategory: showCategory).id(j.id)
                        if j.id != jobs.last?.id { Divider() }
                    }
                }
                .glassCard()
            }
        }
    }
}

struct StarsView: View {
    let stars: Double
    var size: CGFloat = 12
    var body: some View {
        // No rating yet (a company JobPerch hasn't scored): show nothing rather than six empty stars and a 0.
        if stars > 0 { rating }
    }
    private var rating: some View {
        HStack(spacing: 1) {
            ForEach(0..<6, id: \.self) { i in
                let v = stars - Double(i)
                Image(systemName: v >= 1 ? "star.fill" : v >= 0.5 ? "star.leadinghalf.filled" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(v >= 0.5 ? (stars >= 4.5 ? Color.yellow : Color.orange) : Color.secondary.opacity(0.5))
            }
            Text(stars.formatted(.number.precision(.fractionLength(0...1)))).font(.sCaption.bold()).foregroundStyle(.secondary).padding(.leading, 4)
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
        .font(.sFootnote)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .foregroundStyle(color == .secondary ? Color.primary.opacity(0.8) : color)
        .background(color.opacity(color == .secondary ? 0.12 : 0.15), in: Capsule())
    }
}

struct JobRow: View {
    @Environment(AppModel.self) private var model
    let job: Job
    let showCategory: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var expanded: Bool { model.expandedJobs.contains(job.id) }

    var body: some View {
        let j = job
        let selected = model.selectedJob == j.id
        let applied = model.isApplied(j)
        let s = model.settings
        let rowTint: Color = applied ? .green : model.isSaved(j) ? .teal : j.isNew ? .accentColor : .clear
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                if s.showCompanyBadges { CompanyBadge(name: j.company, size: 38).padding(.top, 2) }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(j.title).font(.sTitle2.bold()).foregroundStyle(.primary)
                            .lineLimit(s.compactRows ? 2 : 3).fixedSize(horizontal: false, vertical: true)
                            .layoutPriority(1).accessibilityAddTraits(.isHeader)
                        if j.isNew { Text("NEW").font(.sCaption2.bold()).padding(.horizontal, 5).padding(.vertical, 1).background(Color.accentColor, in: Capsule()).foregroundStyle(.white) }
                        if applied { Label("Applied", systemImage: "checkmark.circle.fill").font(.sCaption.bold()).foregroundStyle(.green) }
                        if let more = model.listCache.repeats[j.id], more > 0 {
                            Text("+\(more) similar posting\(more == 1 ? "" : "s")").font(.sCaption.bold())
                                .padding(.horizontal, 6).padding(.vertical, 1).background(Color.secondary.opacity(0.15), in: Capsule())
                        }
                    }
                    HStack(spacing: 6) {
                        Button { model.companySheet = CompanyRef(name: j.company) } label: {
                            Text(j.company).font(.sTitle3.bold()).foregroundStyle(.primary)
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true).underline(false)
                        }
                        .buttonStyle(.plain)
                        if model.isFavorite(j.company) { Image(systemName: "heart.fill").foregroundStyle(.green).font(.sCaption).accessibilityLabel("Favorite company") }
                        if j.saved { Image(systemName: "star.fill").foregroundStyle(.yellow).font(.sCaption).accessibilityLabel("One of your companies") }
                    }
                    HStack(spacing: 6) {
                        if j.source == "Jobs Every Hour", let source = URL(string: "https://jobseveryhour.com/") {
                            Link("Jobs Every Hour", destination: source).font(.sCaption)
                        }
                        Text(j.workMode.rawValue).font(.sCaption.bold()).foregroundStyle(Color.accentColor)
                        if s.showLocation && !j.location.isEmpty { Text(j.location).foregroundStyle(.secondary).lineLimit(1) }
                        if s.showStars { StarsView(stars: j.stars).padding(.leading, 4) }
                    }
                    .font(.sCallout)
                }
                Spacer(minLength: 12)
                HStack(spacing: 8) {
                    Button { model.apply(j) } label: {
                        Label(applied ? "Apply again" : (s.useApplicationBrowser && model.hasDefaultApplicationWindow(j) ? "Resume" : "Apply"), systemImage: "arrow.up.right.square.fill")
                            .font(.sHeadline).frame(minWidth: 96)
                    }
                        .buttonStyle(.borderedProminent).controlSize(.extraLarge)
                    Button { model.applyInExternalBrowser(j) } label: { Image(systemName: "arrow.up.right.square") }
                        .controlSize(.large)
                        .accessibilityLabel("Open in external browser")
                    Button { model.toggleSaved(j) } label: {
                        Image(systemName: model.isSaved(j) ? "bookmark.fill" : "bookmark")
                            .symbolEffect(.bounce, value: !reduceMotion && model.isSaved(j))
                    }
                    .controlSize(.large).accessibilityLabel(model.isSaved(j) ? "Remove saved job" : "Save job")
                    Button { model.toggleCompare(j) } label: {
                        Image(systemName: model.isComparing(j) ? "rectangle.split.3x1.fill" : "rectangle.split.3x1")
                            .symbolEffect(.bounce, value: !reduceMotion && model.isComparing(j))
                    }
                    .controlSize(.large).accessibilityLabel(model.isComparing(j) ? "Remove from comparison" : "Compare job")
                    Menu {
                        Button(applied ? "Mark as not applied" : "Mark as applied") { applied ? model.unmarkApplied(j) : model.markApplied(j) }
                        Button(model.isFavorite(j.company) ? "Unfavorite \(j.company)" : "Favorite \(j.company)") { model.toggleFavorite(j.company) }
                        Button("Hide this job") { model.hide(j) }
                        Button("Check for scams") { model.checkForScams(j) }
                        Button("Report as a scam…", role: .destructive) { model.reportScam(j) }
                        Divider()
                        Menu("Copy my details") {
                            ForEach(myDetailFields.filter { !(model.settings.myDetails[$0.key] ?? "").isEmpty }, id: \.key) { f in
                                Button(f.label) { copyText(model.settings.myDetails[f.key] ?? ""); model.show("\(f.label) copied") }
                            }
                            if myDetailFields.allSatisfy({ (model.settings.myDetails[$0.key] ?? "").isEmpty }) {
                                Text("Add them in Settings › My details")
                            }
                        }
                        AnswersMenu(job: j)
                        Button("Copy a cover note") { copyText(coverNote(j, model)); model.tally(Counter.coverNotes); model.show("Cover note copied. Paste it and make it yours") }
                        Button("Copy link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(j.applyURL, forType: .string); model.show("Link copied") }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("More job actions")
                }
            }
            if s.showSummaries && !j.summary.isEmpty && !s.compactRows {
                Text(j.summary).font(.sCallout).foregroundStyle(.secondary).lineLimit(2)
            }
            FlowChips(job: j, showCategory: showCategory)
            if !j.note.isEmpty { Label(j.note, systemImage: "exclamationmark.triangle").font(.sCaption).foregroundStyle(.red) }
            if expanded { JobDetails(job: j) }   // a click anywhere on the job, details included, closes them
            Button { model.selectedJob = j.id; model.toggleExpanded(j.id) } label: {
                Label(expanded ? "Show less" : "View details", systemImage: expanded ? "chevron.up" : "chevron.down")
                    .font(.sCaption.weight(.semibold))
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.09), in: Capsule())
            }
                .buttonStyle(.plain).foregroundStyle(Color.accentColor)
        }
        .padding(.horizontal, 14).padding(.vertical, s.compactRows ? 8 : 12)
        .opacity(applied ? 0.85 : 1)
        .overlay(alignment: .leading) {
            Capsule().fill(rowTint).frame(width: 3).padding(.vertical, 10).allowsHitTesting(false)
        }
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2).allowsHitTesting(false))
        .contentShape(Rectangle())
        // Click anywhere on a job to open or close its details (buttons inside still do their own thing).
        .onTapGesture { model.selectedJob = j.id; model.toggleExpanded(j.id) }
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.78), value: expanded)
        .contextMenu {
            Button("Apply") { model.apply(j) }
            Button("Open in private application browser") { model.applyPrivately(j) }
            Button("Open in external browser") { model.applyInExternalBrowser(j) }
            Button(model.isSaved(j) ? "Remove from Saved" : "Save to apply later") { model.toggleSaved(j) }
            Button(model.isFavorite(j.company) ? "Unfavorite \(j.company)" : "Favorite \(j.company)") { model.toggleFavorite(j.company) }
            Divider()
            Button(applied ? "Not applied" : "Mark applied") { applied ? model.unmarkApplied(j) : model.markApplied(j) }
            Button(model.isComparing(j) ? "Remove from Compare" : "Add to Compare") { model.toggleCompare(j) }
            Button("Hide") { model.hide(j) }
            Button("Check for scams") { model.checkForScams(j) }
            Button("Copy link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(j.applyURL, forType: .string) }
        }
    }
}

struct JobFact: Identifiable {
    let icon: String, text: String, color: Color
    var id: String { icon + text }
}

/// A job's key facts in plain words.
/// A job's info line. Kept per job until your data or settings change, since rows redraw often.
@MainActor func facts(_ j: Job, _ s: ScoutSettings, _ model: AppModel) -> [JobFact] {
    let key = model.reloads &* 1_000_003 &+ model.settingsRev
    if model.factsCache.key != key { model.factsCache = (key, [:]) }
    if let f = model.factsCache.map[j.id] { return f }
    let f = computeFacts(j, s, model)
    model.factsCache.map[j.id] = f
    return f
}

@MainActor private func computeFacts(_ j: Job, _ s: ScoutSettings, _ model: AppModel) -> [JobFact] {
    var f: [JobFact] = []
    let plain = Color.primary.opacity(0.8)
    if s.showPay && !j.pay.isEmpty { f.append(JobFact(icon: "dollarsign.circle", text: payText(j, s.payDisplay), color: .green)) }
    if !j.jobType.isEmpty { f.append(JobFact(icon: "briefcase", text: j.jobType, color: plain)) }
    if s.showLocation { f.append(JobFact(icon: j.workMode == .remote ? "house" : "building.2", text: j.workMode.rawValue + (j.scope.isEmpty ? "" : " · " + j.scope), color: plain)) }
    if !j.degree.isEmpty { f.append(JobFact(icon: "graduationcap", text: j.degree, color: j.degree == "Degree required" ? .orange : plain)) }
    if s.showApplyTime {
        let e = effortOf(j)
        if j.applyMins > 0 || e.why.count > 1 {
            f.append(JobFact(icon: e.icon, text: "\(e.label) · ~\(e.minutes) min", color: e.level == 1 ? .green : e.level == 3 ? .orange : plain))
        }
    }
    if let p = j.posted { f.append(JobFact(icon: "calendar", text: "Posted " + p.formatted(.relative(presentation: .named)), color: plain)) }
    // Where it came from: the employer's own hiring site, or a job board (and whether it was traced to the employer).
    f.append(JobFact(icon: readers[j.source] != nil ? "building.2" : "globe", text: jobSourceText(j), color: plain))
    // A deadline from the posting: worth acting on when it's close.
    if let d = daysUntilClose(j), d <= 14 {
        f.append(JobFact(icon: "hourglass.bottomhalf.filled",
                         text: d < 0 ? "Applications may have closed" : d == 0 ? "Closes today" : d == 1 ? "Closes tomorrow" : "Closes in \(d) days",
                         color: d < 0 ? .secondary : d <= 3 ? .orange : plain))
    }
    // You've applied at this company before (a different job, or this one): say when.
    if !model.isApplied(j), let prev = lastApplicationAt(company: j.company, in: Array(model.state.tracker.values), excluding: j.id) {
        let same = sameJobApplied(j, in: [prev]) != nil
        f.append(JobFact(icon: same ? "exclamationmark.arrow.triangle.2.circlepath" : "clock.arrow.circlepath",
                         text: same ? "Applied to this job " + prev.applied.formatted(.relative(presentation: .named))
                                    : "Applied here " + prev.applied.formatted(.relative(presentation: .named)) + " (\(prev.job.title))",
                         color: same ? .orange : .secondary))
    }
    // Possible ghost job: up for a long time (reposts included), or a talent pool.
    if j.reqs.other.contains(where: { $0.hasPrefix("Talent pool") }) {
        f.append(JobFact(icon: "questionmark.folder", text: "Talent pool", color: .orange))
    } else if daysListed(j) >= 45 {
        f.append(JobFact(icon: "hourglass", text: "Listed \(daysListed(j)) days", color: .orange))
    }
    // The posting's hours, in your own time zone ("12–8 PM your time" for a 9–5 Pacific job).
    if let y = yourHours(j.reqs.schedule) {
        f.append(JobFact(icon: y.late ? "moon" : y.early ? "sunrise" : "clock", text: y.text, color: y.late || y.early ? .orange : plain))
    }
    // Typing speed against yours, when the posting asks for one and you've set your speed.
    if s.myWPM > 0, let n = typingNeeded(j.reqs) {
        f.append(n > s.myWPM
            ? JobFact(icon: "keyboard", text: "Needs \(n) WPM (you type \(s.myWPM))", color: .orange)
            : JobFact(icon: "keyboard", text: "Your typing speed is enough", color: .green))
    }
    if s.myKPH > 0, let n = tenKeyNeeded(j.reqs) {
        f.append(n > s.myKPH
            ? JobFact(icon: "number.square", text: "Needs \(kphText(n)) KPH 10-key (you: \(kphText(s.myKPH)))", color: .orange)
            : JobFact(icon: "number.square", text: "Your 10-key speed is enough", color: .green))
    }
    // At-a-glance requirements: things that decide whether you can take the job.
    for h in j.reqs.highlights {
        let warn = h.contains("Mac") || h.contains("Windows") || h == "No benefits" || h == "Your own computer"
        let icon = h.contains("Mac") || h.contains("Windows") || h.contains("computer") || h.contains("Equipment") ? "desktopcomputer"
            : h.contains("shift") || h == "Weekends" || h.contains("schedule") ? "clock" : h.contains("experience") || h == "Entry level" ? "person.badge.clock" : "heart.text.square"
        f.append(JobFact(icon: icon, text: h, color: warn ? .orange : plain))
    }
    return f
}

/// A job's details in two calm lines: the key facts in plain words, then a few colored badges that matter.
struct FlowChips: View {
    @Environment(AppModel.self) private var model
    let job: Job
    let showCategory: Bool
    var body: some View {
        let j = job
        let s = model.settings
        VStack(alignment: .leading, spacing: 6) {
            // Plain facts: pay · full/part-time · who can apply · degree · time to apply · posted.
            FlowLayout(spacing: 14) {
                ForEach(facts(j, s, model)) { f in
                    Label(f.text, systemImage: f.icon)
                        .font(.sCallout)
                        .foregroundStyle(f.color)
                }
            }
            FlowLayout(spacing: 6) {
                if s.showSkills, let m = model.match(j) {
                    Chip(text: "\(m.percent)% match", color: m.percent >= 75 ? .green : m.percent >= 50 ? .teal : .orange, icon: "person.text.rectangle")
                }
                if showCategory { Chip(text: j.category, color: categoryColor(j.category), icon: categoryIcon(j.category)) }
                let ind = model.industry(of: j)
                if ind != "Other" && model.settings.groupBy != "industry" { Chip(text: ind, color: .secondary, icon: industryIcon(ind)) }
                if s.showVerified {
                    if model.verified(j) != nil { Chip(text: "Verified employer", color: .green, icon: "checkmark.seal.fill") }
                    else { Chip(text: "Not verified", color: .orange, icon: "questionmark.diamond") }
                }
                if s.showCompetition {
                    let c = competition(j)
                    Chip(text: "\(c.level) competition", color: c.level == "Low" ? .green : c.level == "High" ? .orange : .secondary, icon: "person.3")
                }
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
            if !j.snippet.isEmpty { Text(j.snippet).font(.sCallout).textSelection(.enabled) }
            if model.settings.showSkills, let m = model.match(j) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Resume match: \(m.percent)%").font(.sCaption.bold())
                    ForEach(m.good, id: \.self) { Label($0, systemImage: "checkmark.circle.fill").font(.sCaption).foregroundStyle(.green) }
                    ForEach(m.gaps, id: \.self) { Label($0, systemImage: "exclamationmark.circle").font(.sCaption).foregroundStyle(.orange) }
                }
            } else if model.settings.showSkills && !model.state.resumeName.isEmpty {
                Button { model.pickingResume = true } label: { Label("Add your resume again to see your match %", systemImage: "doc.badge.plus") }
                    .buttonStyle(.link).font(.sCaption)
            }
            if model.settings.showSkills && !j.skills.isEmpty {
                let mine = Set(model.state.resumeSkills)
                let have = j.skills.filter { mine.contains($0) }, missing = j.skills.filter { !mine.contains($0) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(mine.isEmpty ? "Skills this job asks for" : "Resume fit: \(have.count) of \(j.skills.count) skills").font(.sCaption.bold())
                    FlowLayout(spacing: 6) {
                        ForEach(have.prefix(12), id: \.self) { Chip(text: "✓ " + $0, color: .green) }
                        ForEach(missing.prefix(12), id: \.self) { Chip(text: $0, color: mine.isEmpty ? .secondary : .orange) }
                    }
                    if !mine.isEmpty && !missing.isEmpty {
                        Text("Orange skills aren't on your resume. If you have them, mention them in your application.").font(.sCaption2).foregroundStyle(.secondary)
                    } else if mine.isEmpty {
                        Button { model.pickingResume = true } label: { Label("Add your resume to see which of these you already have", systemImage: "doc.badge.plus") }
                            .buttonStyle(.link).font(.sCaption)
                    }
                }
            }
            if j.applyMins > 0 || effortOf(j).why.count > 1 {
                let e = effortOf(j)
                VStack(alignment: .leading, spacing: 2) {
                    Label("Effort: \(e.label), about \(e.minutes) minutes", systemImage: e.icon).font(.sCaption.bold())
                    Text(e.why.joined(separator: " · ")).font(.sCaption).foregroundStyle(.secondary)
                }
            }
            if !j.asks.isEmpty { AsksSection(asks: j.asks, skills: model.state.resumeSkills) }
            if !j.reqs.isEmpty { RequirementsSection(reqs: j.reqs) }
            if j.payHourly > 0, let typical = model.typicalPay[j.category], typical > 0 {
                let diff = (j.payHourly - typical) / typical * 100
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pay compared with similar jobs").font(.sCaption.bold())
                    Text(abs(diff) < 3 ? "About typical for \(j.category) jobs ($\(typical.formatted(.number.precision(.fractionLength(2))))/hr)."
                         : "\(Int(abs(diff).rounded()))% \(diff > 0 ? "above" : "below") the typical $\(typical.formatted(.number.precision(.fractionLength(2))))/hr for \(j.category) jobs.")
                        .font(.sCaption).foregroundStyle(diff >= 3 ? Color.green : diff <= -3 ? Color.orange : Color.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Is it real?").font(.sCaption.bold())
                Text("• " + (model.verified(j) ?? "Employer not verified: be careful before sharing personal details")).font(.sCaption).foregroundStyle(.secondary)
                if let g = ghostHint(j) { Text("• " + g).font(.sCaption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
                else if daysListed(j) >= 7 { Text("• Listed for \(daysListed(j)) days").font(.sCaption).foregroundStyle(.secondary) }
                Text("• Passed JobPerch's scam checks (messaging-app interviews, checks or equipment purchases, fees, form or chat links, look-alike brands, unrealistic pay)").font(.sCaption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                let c = competition(j)
                Text("Competition: \(c.level) (estimate)").font(.sCaption.bold())
                ForEach(c.why, id: \.self) { Text("• " + $0).font(.sCaption).foregroundStyle(.secondary) }
                Text("Hiring sites don't share how many people applied, so this is an estimate.").font(.sCaption2).foregroundStyle(.tertiary)
            }
            StarBreakdown(job: j)
            HStack {
                if !j.followUrl.isEmpty && j.followUrl != j.url { Button("Open the original listing") { model.open(j.url) }.buttonStyle(.link) }
                Button("Copy link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(j.applyURL, forType: .string); model.show("Link copied") }.buttonStyle(.link)
                Button("Copy a cover note") { copyText(coverNote(j, model)); model.tally(Counter.coverNotes); model.show("Cover note copied. Paste it and make it yours") }.buttonStyle(.link)
                    .help("A short, ready-to-edit note for this job, using your details and matching skills")
            }.font(.sCaption)
        }
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct WorkModePicker: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let modes = model.settings.workModes
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
            ForEach(WorkMode.allCases, id: \.self) { mode in
                Toggle(mode.rawValue, isOn: Binding(get: { modes.contains(mode) }, set: { on in
                    var next = model.settings
                    if on {
                        next.workModes.insert(mode)
                        if mode != .remote { next.onlyUSWide = false }
                    } else if next.workModes.count > 1 {
                        next.workModes.remove(mode)
                    }
                    model.settings = next
                }))
                .toggleStyle(.checkbox)
                .disabled(modes == [mode])
                .help(modes == [mode] ? "Select another arrangement before clearing this one." : "Run a new search to include newly selected arrangements.")
            }
            }
            HStack(spacing: 8) {
                Menu {
                    Button("Select all states") {
                        var next = model.settings
                        next.setSearchStates(Set(usStates.map(\.code)))
                        model.settings = next
                    }
                    Button("Keep only \(model.settings.searchStateName)") {
                        var next = model.settings
                        next.setSearchStates([next.homeState])
                        model.settings = next
                    }
                    Divider()
                    ForEach(usStates, id: \.code) { state in
                        Toggle("\(state.name) (\(state.code))", isOn: Binding(
                            get: { model.settings.searchStates.contains(state.code) },
                            set: { on in
                                var next = model.settings
                                var selected = next.searchStates
                                if on { selected.insert(state.code) }
                                else if selected.count > 1 { selected.remove(state.code) }
                                next.setSearchStates(selected)
                                model.settings = next
                            }
                        ))
                    }
                } label: {
                    Label(model.settings.searchStates.count == 1 ? model.settings.searchStateNames.joined() : "\(model.settings.searchStates.count) states selected", systemImage: "map")
                }
                .fixedSize()
                .help("Select multiple states for hybrid, on-site and remote eligibility. Keep at least one state selected.")
                Text(model.settings.searchStates.count <= 3 ? model.settings.searchStateNames.joined(separator: ", ") : "Shared search states")
                    .font(.sCaption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Everything that decides which jobs a search finds and shows.
struct FiltersPanel: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let s = model.settings
        Form {
            LabeledContent("Work arrangement") { WorkModePicker().disabled(model.searching) }
            Text("The same selected states apply to hybrid and in-office jobs, and remote eligibility. Check the city before applying.")
                .font(.sCaption).foregroundStyle(.secondary)
            Picker("Posted within", selection: model.binding(\.days)) {
                Text("1 day").tag(1); Text("3 days").tag(3); Text("1 week").tag(7); Text("2 weeks").tag(14); Text("30 days").tag(30); Text("Any time").tag(365)
            }
            SearchPresetPicker().disabled(model.searching)
            JobTypeSearchPicker().disabled(model.searching)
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
                Text("Job types, state and dates apply to the next search.").font(.sCaption).foregroundStyle(.secondary)
                Spacer()
                Button(model.settings.searchButtonTitle) { model.search() }.disabled(model.searching)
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

/// One bar above the job list: sort, grouping, a single Filters button, and chips for every active filter.
struct FilterBar: View {
    @Binding var query: String
    @Environment(AppModel.self) private var model
    let count: Int, companies: Int, new: Int
    var startApplying: () -> Void = {}
    @State private var showFilters = false

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 10) {
            // Top row: what you're looking at, and the main actions.
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(count)").font(.system(size: 27 * TextScale.factor, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(count == 1 ? "job" : "jobs").font(.sTitle3.weight(.medium)).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
                        Text("\(companies) companies").font(.sCallout).foregroundStyle(.secondary)
                        if new > 0 {
                            Text("\(new) new").font(.sCaption.bold()).foregroundStyle(.green)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Color.green.opacity(0.12), in: Capsule())
                        }
                        Button { model.showInsights = true } label: { Label("Insights", systemImage: "chart.bar.xaxis") }
                            .buttonStyle(.link).font(.sCallout)
                            .help("Typical pay, benefits and more for each job type in your search")
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                Toggle(isOn: model.binding(\.lowEnergy)) { Label("Low energy", systemImage: "bolt.fill") }
                    .toggleStyle(.button).controlSize(.large)
                    .help("Low-energy mode: show only quick applications, without long forms, tests, cover letters or video interviews")
                Button { showFilters.toggle() } label: {
                    Label(activeCount == 0 ? "Filter results" : "Filter results (\(activeCount))", systemImage: activeCount == 0 ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .buttonStyle(.bordered).controlSize(.large)
                .popover(isPresented: $showFilters, arrowEdge: .bottom) { FiltersPopover().environment(model) }
                Button(action: startApplying) { Label("Apply mode", systemImage: "play.rectangle.fill").font(.sHeadline) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .help("Go through these jobs one at a time: Apply, Skip, Save or Hide")
                    .disabled(count == 0)
            }
            // Fast, independent filters; the full filter popover remains available.
            FlowLayout(spacing: 8) {
                SearchShortcutsMenu(query: $query)
                    .fixedSize()
                    .help("Pin search text or choose a filter for the current list")
                BrowseFilterChip(title: "New", icon: "sparkles", tint: .blue,
                                 isOn: s.viewOnlyNew) { update { $0.viewOnlyNew.toggle() } }
                BrowseFilterChip(title: "Verified", icon: "checkmark.shield.fill", tint: .teal,
                                 isOn: s.onlyVerified) { update { $0.onlyVerified.toggle() } }
                BrowseFilterChip(title: "Favorites", icon: "heart.fill", tint: .pink,
                                 isOn: s.onlyFavorites) { update { $0.onlyFavorites.toggle() } }
                BrowseFilterChip(title: "Health insurance", icon: "cross.case.fill", tint: .green,
                                 isOn: s.onlyHealthInsurance) { update { $0.onlyHealthInsurance.toggle() } }
                BrowseFilterChip(title: "No likely ghosts", icon: "clock.badge.checkmark", tint: .indigo,
                                 isOn: s.hideGhost) { update { $0.hideGhost.toggle() } }
            }
            // How the list is arranged, and your resume.
            HStack(spacing: 10) {
                Picker(selection: model.binding(\.sortBy)) {
                    Text("Most stars").tag("stars"); Text("Best match").tag("match"); Text("Newest first").tag("new"); Text("Highest pay").tag("pay")
                    Text("Least competition").tag("competition"); Text("Quickest to apply").tag("quick"); Text("Closing soon").tag("closing")
                    Text("Company A–Z").tag("company"); Text("Job type").tag("type"); Text("Industry").tag("industry")
                } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
                .fixedSize()
                Picker(selection: model.binding(\.groupBy)) {
                    Text("No groups").tag("none"); Text("By job type").tag("type"); Text("By industry").tag("industry")
                    Text("By company").tag("company"); Text("By full/part-time").tag("employment")
                } label: { Label("Group", systemImage: "square.grid.2x2") }
                .fixedSize()
                ResumeButton()
                Spacer(minLength: 8)
                if count > 0 { ShortcutsButton() }
            }
            if activeCount > 0 {
                FlowLayout(spacing: 6) {
                    ForEach(chips, id: \.label) { chip in
                        Button { update(chip.clear) } label: {
                            HStack(spacing: 4) { Text(chip.label); Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                .font(.sCallout).padding(.horizontal, 10).padding(.vertical, 4)
                                .background(Color.accentColor.opacity(0.15), in: Capsule())
                        }
                        .buttonStyle(.plain).help("Remove this filter")
                    }
                    Button("Reset view") { model.resetView() }.buttonStyle(.link).padding(.leading, 4)
                }
            }
        }
        .padding(16).modernPanel(tint: .teal)
    }

    private struct FilterChip { let label: String; let clear: (inout ScoutSettings) -> Void }
    private var chips: [FilterChip] {
        let s = model.settings
        var c: [FilterChip] = []
        if let a = s.alerts.first(where: { $0.id == s.activeAlert }) { c.append(FilterChip(label: "🔔 " + a.name) { $0.activeAlert = "" }) }
        if s.viewOnlyNew { c.append(FilterChip(label: "Only new") { $0.viewOnlyNew = false }) }
        if s.viewOnlyMine { c.append(FilterChip(label: "Only my companies") { $0.viewOnlyMine = false }) }
        if s.onlyFavorites { c.append(FilterChip(label: "Favorites") { $0.onlyFavorites = false }) }
        if s.onlyVerified { c.append(FilterChip(label: "Verified employers") { $0.onlyVerified = false }) }
        if s.onlyHealthInsurance { c.append(FilterChip(label: "With health insurance") { $0.onlyHealthInsurance = false }) }
        if s.hideNights { c.append(FilterChip(label: "No night shifts") { $0.hideNights = false }) }
        if s.hideOddHours { c.append(FilterChip(label: "Hours 7 AM–7 PM") { $0.hideOddHours = false }) }
        if s.hideFasterTyping && (s.myWPM > 0 || s.myKPH > 0) { c.append(FilterChip(label: "Fits my typing speed") { $0.hideFasterTyping = false }) }
        if s.hideWeekends { c.append(FilterChip(label: "No weekends") { $0.hideWeekends = false }) }
        if s.hide1099 { c.append(FilterChip(label: "No 1099 contractor jobs") { $0.hide1099 = false }) }
        if s.hideGhost { c.append(FilterChip(label: "No likely ghost jobs") { $0.hideGhost = false }) }
        if s.lowEnergy { c.append(FilterChip(label: "⚡ Low-energy mode: quick applications only") { $0.lowEnergy = false }) }
        if s.minMatch > 0 && model.state.resumeProfile != nil { c.append(FilterChip(label: "\(s.minMatch)%+ match") { $0.minMatch = 0 }) }
        if !s.viewShowApplied { c.append(FilterChip(label: "Hiding applied") { $0.viewShowApplied = true }) }
        for i in s.filterIndustries { c.append(FilterChip(label: i) { $0.filterIndustries.removeAll { $0 == i } }) }
        for t in s.filterCategories { c.append(FilterChip(label: t) { $0.filterCategories.removeAll { $0 == t } }) }
        let r = s.resultFilters
        if !r.employmentTypes.isEmpty { c.append(FilterChip(label: "Employment: " + r.employmentTypes.joined(separator: ", ")) { $0.resultFilters.employmentTypes = [] }) }
        if !r.benefits.isEmpty { c.append(FilterChip(label: "Benefits: " + r.benefits.joined(separator: ", ")) { $0.resultFilters.benefits = [] }) }
        if !r.schedules.isEmpty { c.append(FilterChip(label: "Schedule: " + r.schedules.joined(separator: ", ")) { $0.resultFilters.schedules = [] }) }
        if !r.sources.isEmpty { c.append(FilterChip(label: "Sources: \(r.sources.count)") { $0.resultFilters.sources = [] }) }
        if r.postedWithinDays > 0 { c.append(FilterChip(label: "Posted within \(r.postedWithinDays)d") { $0.resultFilters.postedWithinDays = 0 }) }
        if r.closingWithinDays > 0 { c.append(FilterChip(label: "Closing within \(r.closingWithinDays)d") { $0.resultFilters.closingWithinDays = 0 }) }
        if r.minHourlyPay > 0 { c.append(FilterChip(label: "$\(Int(r.minHourlyPay))+ /hr") { $0.resultFilters.minHourlyPay = 0 }) }
        if r.maxHourlyPay > 0 { c.append(FilterChip(label: "Up to $\(Int(r.maxHourlyPay))/hr") { $0.resultFilters.maxHourlyPay = 0 }) }
        if r.knownPayOnly { c.append(FilterChip(label: "Known pay") { $0.resultFilters.knownPayOnly = false }) }
        if r.savedOnly { c.append(FilterChip(label: "Saved jobs") { $0.resultFilters.savedOnly = false }) }
        if r.directLinkOnly { c.append(FilterChip(label: "Direct application") { $0.resultFilters.directLinkOnly = false }) }
        if r.entryLevelOnly { c.append(FilterChip(label: "Entry-level") { $0.resultFilters.entryLevelOnly = false }) }
        if r.equipmentProvidedOnly { c.append(FilterChip(label: "Equipment provided") { $0.resultFilters.equipmentProvidedOnly = false }) }
        let d = r.detail
        if !d.company.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { c.append(FilterChip(label: "Company: " + d.company) { $0.resultFilters.detail.company = "" }) }
        if !d.skill.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { c.append(FilterChip(label: "Skill: " + d.skill) { $0.resultFilters.detail.skill = "" }) }
        if !d.workModes.isEmpty { c.append(FilterChip(label: d.workModes.joined(separator: ", ")) { $0.resultFilters.detail.workModes = [] }) }
        if !d.degrees.isEmpty { c.append(FilterChip(label: "Education: \(d.degrees.count)") { $0.resultFilters.detail.degrees = [] }) }
        if !d.experience.isEmpty { c.append(FilterChip(label: "Experience: \(d.experience.count)") { $0.resultFilters.detail.experience = [] }) }
        if !d.setup.isEmpty { c.append(FilterChip(label: "Setup: \(d.setup.count)") { $0.resultFilters.detail.setup = [] }) }
        if d.minRating > 0 { c.append(FilterChip(label: "\(Int(d.minRating))+ stars") { $0.resultFilters.detail.minRating = 0 }) }
        if d.maxApplyMinutes > 0 { c.append(FilterChip(label: "Apply in ≤\(d.maxApplyMinutes)m") { $0.resultFilters.detail.maxApplyMinutes = 0 }) }
        if d.retrievedWithinDays > 0 { c.append(FilterChip(label: "Retrieved within \(d.retrievedWithinDays)d") { $0.resultFilters.detail.retrievedWithinDays = 0 }) }
        if d.knownPostedOnly { c.append(FilterChip(label: "Known posting date") { $0.resultFilters.detail.knownPostedOnly = false }) }
        let q = s.viewQuery.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty { c.append(FilterChip(label: "“\(q)”") { $0.viewQuery = "" }) }
        return c
    }
    private var activeCount: Int { chips.count }
    private func update(_ f: (inout ScoutSettings) -> Void) { var x = model.settings; f(&x); model.settings = x }
}

/// Everything that narrows the list, in one place; plus what the next search looks for.
struct FiltersPopover: View {
    @Environment(AppModel.self) private var model
    @State private var tab = "list"
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $tab) {
                Text("Narrow this list").tag("list"); Text("What searches look for").tag("search")
            }.pickerStyle(.segmented).labelsHidden()
            if tab == "list" {
                Form {
                    Section("Show") {
                        Toggle("Only new jobs", isOn: model.binding(\.viewOnlyNew))
                        Toggle("Only verified employers", isOn: model.binding(\.onlyVerified))
                        Toggle("Only favorite companies", isOn: model.binding(\.onlyFavorites))
                        Toggle("Only companies I added", isOn: model.binding(\.viewOnlyMine))
                        Toggle("Include jobs I applied to", isOn: model.binding(\.viewShowApplied))
                    }
                    Section("Requirements (read from each posting)") {
                        Toggle("Hide jobs that won't work on a Mac", isOn: model.binding(\.hideNoMac))
                        Toggle("Only jobs with health insurance", isOn: model.binding(\.onlyHealthInsurance))
                        Toggle("Hide night and overnight shifts", isOn: model.binding(\.hideNights))
                        Toggle("Hide jobs that start before 7 AM or end after 7 PM my time", isOn: model.binding(\.hideOddHours))
                        if model.settings.myWPM > 0 || model.settings.myKPH > 0 {
                            HStack {
                                Toggle("Hide jobs that need faster typing or 10-key than mine (\(model.mySpeedsText))", isOn: model.binding(\.hideFasterTyping))
                                Button("Retest") { model.showTypingTest = true }.controlSize(.small)
                            }
                        } else {
                            Button { model.showTypingTest = true } label: { Label("Take a 1-minute typing or 10-key test to match speed requirements", systemImage: "keyboard") }
                        }
                        Toggle("Hide jobs that need weekends", isOn: model.binding(\.hideWeekends))
                        Toggle("Hide independent contractor (1099) jobs", isOn: model.binding(\.hide1099))
                        Toggle("Hide likely ghost jobs (listed 45+ days, or talent pools)", isOn: model.binding(\.hideGhost))
                    }
                    if model.state.resumeProfile != nil {
                        Section("Resume match") {
                            Picker("Show jobs that match", selection: model.binding(\.minMatch)) {
                                Text("Any match").tag(0); Text("50% or better").tag(50); Text("60% or better").tag(60)
                                Text("70% or better").tag(70); Text("80% or better").tag(80)
                            }
                        }
                    }
                    Section("Industry") { checkboxes(industries, \.filterIndustries) }
                    Section("Job type") {
                        checkboxes(Categories.all.filter { type in model.shownJobs.contains { $0.category == type } || model.settings.filterCategories.contains(type) } + (model.shownJobs.contains { $0.category == Cat.extra } || model.settings.filterCategories.contains(Cat.extra) ? [Cat.extra] : []), \.filterCategories)
                        Button("Any job type") { var s = model.settings; s.filterCategories = []; model.settings = s }
                    }
                    Section("Company, skills and work arrangement") {
                        TextField("Company contains", text: resultBinding(\.detail.company))
                        TextField("Detected skill contains", text: resultBinding(\.detail.skill))
                        resultChoices(WorkMode.allCases.map(\.rawValue), \.detail.workModes)
                        Text("Only filters jobs in the current search; it cannot restore jobs excluded by search settings.")
                            .font(.sCaption).foregroundStyle(.secondary)
                    }
                    Section("Qualifications and equipment") {
                        Text("Education — match any selected").font(.sCaption)
                        resultChoices(Array(Set(model.shownJobs.map { $0.degree.isEmpty ? "Not stated" : $0.degree }).union(model.settings.resultFilters.detail.degrees)).sorted(), \.detail.degrees)
                        Text("Experience — match any selected").font(.sCaption)
                        resultChoices(Array(Set(model.shownJobs.flatMap { $0.reqs.experience }).union(model.settings.resultFilters.detail.experience)).sorted(), \.detail.experience)
                        Text("Equipment and setup — require all selected").font(.sCaption)
                        resultChoices(Array(Set(model.shownJobs.flatMap { $0.reqs.setup }).union(model.settings.resultFilters.detail.setup)).sorted(), \.detail.setup)
                    }
                    Section("Rating and application effort") {
                        Picker("Minimum job rating", selection: resultBinding(\.detail.minRating)) {
                            Text("Any").tag(0.0)
                            ForEach(1...6, id: \.self) { Text("\($0)+ stars").tag(Double($0)) }
                        }
                        Picker("Estimated application time", selection: resultBinding(\.detail.maxApplyMinutes)) {
                            Text("Any").tag(0)
                            ForEach([5, 10, 15, 20, 30], id: \.self) { Text("Up to \($0) min").tag($0) }
                        }
                    }
                    Section("Employment type") {
                        resultChoices(["Full-time", "Part-time", "Contract", "Temporary", "Seasonal", "Internship", "Not stated"], \.employmentTypes)
                    }
                    Section("Posting dates") {
                        Toggle("Known posting date only", isOn: resultBinding(\.detail.knownPostedOnly))
                        Picker("Last retrieved within", selection: resultBinding(\.detail.retrievedWithinDays)) {
                            Text("Any time").tag(0)
                            ForEach([1, 3, 7, 14, 30], id: \.self) { Text("\($0) days").tag($0) }
                        }
                        Text("Retrieval date is not proof that applications are still open.").font(.sCaption).foregroundStyle(.secondary)
                        Picker("Posted within", selection: resultBinding(\.postedWithinDays)) {
                            Text("Any time").tag(0)
                            ForEach([1, 3, 7, 14, 30], id: \.self) { Text("\($0) days").tag($0) }
                        }
                        Picker("Application closes within", selection: resultBinding(\.closingWithinDays)) {
                            Text("Any time").tag(0)
                            ForEach([1, 3, 7, 14, 30], id: \.self) { Text("\($0) days").tag($0) }
                        }
                    }
                    Section("Hourly equivalent pay") {
                        Toggle("Known hourly equivalent only", isOn: resultBinding(\.knownPayOnly))
                        HStack {
                            Text("Minimum")
                            Slider(value: resultBinding(\.minHourlyPay), in: 0...100, step: 1)
                            Text(model.settings.resultFilters.minHourlyPay == 0 ? "Any" : "$\(Int(model.settings.resultFilters.minHourlyPay))").monospacedDigit()
                        }
                        HStack {
                            Text("Maximum")
                            Slider(value: resultBinding(\.maxHourlyPay), in: 0...100, step: 1)
                            Text(model.settings.resultFilters.maxHourlyPay == 0 ? "Any" : "$\(Int(model.settings.resultFilters.maxHourlyPay))").monospacedDigit()
                        }
                        if model.settings.resultFilters.maxHourlyPay > 0 && model.settings.resultFilters.minHourlyPay > model.settings.resultFilters.maxHourlyPay {
                            Text("Minimum exceeds maximum. Adjust your pay range.").foregroundStyle(.orange)
                        }
                    }
                    Section("Benefits — require all selected") {
                        resultChoices(["Health insurance", "Dental", "Vision", "401(k)", "Paid time off", "Paid training", "Tuition help", "Sign-on bonus", "Bonuses", "Home office stipend", "Paid weekly", "Parental leave", "Employee perks"], \.benefits)
                    }
                    Section("Schedule — match any selected") {
                        resultChoices(["Monday–Friday", "Day shift", "Evening shift", "Night shift", "Overnight shift", "Flexible schedule", "Weekends", "Rotating shifts", "Swing shift", "On call"], \.schedules)
                    }
                    Section("Listing and application") {
                        Toggle("Saved jobs only", isOn: resultBinding(\.savedOnly))
                        Toggle("Direct employer application", isOn: resultBinding(\.directLinkOnly))
                        Toggle("Entry-level or no experience stated", isOn: resultBinding(\.entryLevelOnly))
                        Toggle("Equipment provided stated", isOn: resultBinding(\.equipmentProvidedOnly))
                    }
                    Section("Listing source") {
                        resultChoices(Array(Set(model.shownJobs.map { $0.source.isEmpty ? "Not stated" : $0.source }).union(model.settings.resultFilters.sources)).sorted(), \.sources)
                    }
                }
                .formStyle(.grouped)
                HStack {
                    Text("Changes show instantly. No new search needed.").font(.sCaption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset view") { model.resetView() }
                }
            } else {
                FiltersPanel()
            }
        }
        .padding(14)
        .frame(width: 460, height: 560)
    }
    private func resultBinding<T>(_ key: WritableKeyPath<ResultFilters, T>) -> Binding<T> {
        Binding(get: { model.settings.resultFilters[keyPath: key] }, set: { value in
            var s = model.settings
            s.resultFilters[keyPath: key] = value
            model.settings = s
        })
    }

    private func resultChoices(_ items: [String], _ key: WritableKeyPath<ResultFilters, [String]>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button("Any / clear selection") { resultBinding(key).wrappedValue = [] }.buttonStyle(.link)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(items, id: \.self) { item in
                    Toggle(item, isOn: Binding(get: { model.settings.resultFilters[keyPath: key].contains(item) }, set: { on in
                        var s = model.settings
                        if on && !s.resultFilters[keyPath: key].contains(item) { s.resultFilters[keyPath: key].append(item) }
                        if !on { s.resultFilters[keyPath: key].removeAll { $0 == item } }
                        model.settings = s
                    })).toggleStyle(.checkbox)
                }
            }
        }
    }

    private func checkboxes(_ items: [String], _ key: WritableKeyPath<ScoutSettings, [String]>) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { item in
                Toggle(isOn: Binding(get: { model.settings[keyPath: key].contains(item) }, set: { on in
                    var x = model.settings
                    if on { if !x[keyPath: key].contains(item) { x[keyPath: key].append(item) } } else { x[keyPath: key].removeAll { $0 == item } }
                    model.settings = x
                })) {
                    Label(item, systemImage: industries.contains(item) ? industryIcon(item) : categoryIcon(item))
                }
                .toggleStyle(.checkbox)
            }
        }
    }
}

/// Jobs saved to apply to later, and favorite companies.
struct SavedView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let saved = model.state.savedJobs.values.sorted { $0.saved > $1.saved }
        let favs = model.state.favoriteCompanies.sorted()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    CollectionMetric(title: "Shortlisted", count: saved.count, icon: "bookmark.fill", tint: .teal)
                    CollectionMetric(title: "Favorite companies", count: favs.count, icon: "heart.fill", tint: .pink)
                    CollectionMetric(title: "Applied from Saved", count: saved.filter { model.isApplied($0.job) }.count,
                                     icon: "checkmark.circle.fill", tint: .green)
                }
                AlertsSection()
                Text("Saved to apply later").font(.sTitle2.bold()).padding(.top, 8)
                if saved.isEmpty {
                    HStack(spacing: 14) {
                        Image(systemName: "bookmark.circle").font(.system(size: 36)).foregroundStyle(.teal)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Your shortlist starts here").font(.sTitle3.bold())
                            Text("Bookmark jobs you like. They'll stay here between searches.").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Explore jobs") { model.page = .jobs }.buttonStyle(.borderedProminent)
                    }
                    .padding(18).modernPanel(tint: .teal)
                } else {
                    VStack(spacing: 0) {
                        ForEach(saved) { sj in
                            JobRow(job: sj.job, showCategory: true)
                            let stillOpen = model.results.contains { $0.id == sj.id }
                            HStack(spacing: 8) {
                                Text("Saved " + sj.saved.formatted(.relative(presentation: .named))).font(.sCaption2).foregroundStyle(.secondary)
                                if model.state.lastScan != nil {
                                    if stillOpen { Label("Still open", systemImage: "checkmark.circle").font(.sCaption2).foregroundStyle(.green) }
                                    else { Label("May have closed (not in your latest search)", systemImage: "exclamationmark.triangle").font(.sCaption2).foregroundStyle(.orange) }
                                }
                                if model.isApplied(sj.job) { Label("Applied", systemImage: "checkmark.seal.fill").font(.sCaption2).foregroundStyle(.green) }
                            }
                            .padding(.horizontal, 14).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading)
                            if sj.id != saved.last?.id { Divider() }
                        }
                    }.glassCard()
                }
                Text("Favorite companies").font(.sTitle2.bold()).padding(.top, 8)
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
                                Text(name).font(.sHeadline)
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

/// Shown before the first search: what JobPerch does, in three steps.
struct WelcomeCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Welcome to JobPerch").font(.sLargeTitle.bold())
            Text("Jobs open to applicants in \(Home.name), straight from employers' own career sites.")
                .font(.sTitle3).foregroundStyle(.secondary)
            step(1, "magnifyingglass", "Click " + model.settings.searchButtonTitle, "It checks \(model.companies.filter(\.enabled).count) companies and the job boards, usually in 1–2 minutes.")
            step(2, "star", "Pick the best ones", "Jobs are rated up to 6 stars. Use Filters to narrow the list, and the bookmark to save jobs for later.")
            step(3, "checkmark.circle", "Apply and keep track", "Apply opens the employer's own page. Mark jobs as applied to track them and earn achievements.")
            HStack(spacing: 12) {
                ResumeButton().controlSize(.large)
                Text(model.state.resumeName.isEmpty ? "Optional: add your resume (or drag it onto this window) to see how well every job matches you."
                                                    : "Your resume is in: every job shows its match %.")
                    .font(.sCallout).foregroundStyle(.secondary)
            }
            Text("Tip: in Settings (⌘,) choose your state, job types and how strict the scam filter is.").font(.sCallout).foregroundStyle(.secondary)
        }
        .padding(24).frame(maxWidth: .infinity, alignment: .leading).glassCard()
    }
    private func step(_ n: Int, _ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(n)").font(.sTitle2.bold()).foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(LinearGradient(colors: [.teal, .blue], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Label(title, systemImage: icon).font(.sTitle3.bold())
                Text(text).foregroundStyle(.secondary)
            }
        }
    }
}

/// Fields you can save once and copy into application forms.
struct DetailField { let key: String, label: String, prompt: String }
let myDetailFields: [DetailField] = [
    DetailField(key: "name", label: "Full name", prompt: "Jane Smith"), DetailField(key: "email", label: "Email", prompt: "jane@example.com"),
    DetailField(key: "phone", label: "Phone", prompt: "(555) 123-4567"), DetailField(key: "city", label: "City and state", prompt: "Atlanta, GA"),
    DetailField(key: "linkedin", label: "LinkedIn", prompt: "https://www.linkedin.com/in/…"),
    DetailField(key: "portfolio", label: "Website or portfolio", prompt: "https://…"),
    DetailField(key: "pitch", label: "Short pitch", prompt: "2–3 sentences about you"),
    DetailField(key: "why", label: "Why remote work", prompt: "Why you're a good fit for remote work"),
]

func copyText(_ text: String) {
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
}

struct ApplyQueue: Identifiable { let jobs: [Job]; let id = UUID() }

/// One job at a time, big and clear, with quick actions and keyboard shortcuts.
struct ApplyModeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let queue: [Job]
    @State private var index = 0
    @State private var opened = false
    @State private var applied = 0
    @State private var saved = 0
    @State private var skipped = 0
    @State private var hidden = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Label("Apply session", systemImage: "rectangle.stack.fill").font(.sTitle2.bold())
                    Text("One opportunity at a time. Your pace, your call.").font(.sCallout).foregroundStyle(.secondary)
                }
                Spacer()
                Text(index < queue.count ? "\(index + 1) of \(queue.count)" : "Done").font(.sHeadline.monospacedDigit()).foregroundStyle(.secondary)
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(18)
            VStack(spacing: 10) {
                ProgressView(value: Double(min(index, queue.count)), total: Double(max(queue.count, 1)))
                    .tint(.teal)
                HStack(spacing: 8) {
                    SessionMetric(title: "Applied", value: applied, icon: "checkmark.circle.fill", tint: .green)
                    SessionMetric(title: "Saved", value: saved, icon: "bookmark.fill", tint: .teal)
                    SessionMetric(title: "Skipped", value: skipped, icon: "forward.fill", tint: .blue)
                    SessionMetric(title: "Hidden", value: hidden, icon: "eye.slash", tint: .secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 8)
            if index < queue.count {
                let j = queue[index]
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top, spacing: 14) {
                            CompanyBadge(name: j.company, size: 48)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(j.title).font(.sLargeTitle.bold()).fixedSize(horizontal: false, vertical: true)
                                Text(j.company).font(.sTitle2.bold()).foregroundStyle(.primary)
                            }
                            Spacer()
                            StarsView(stars: j.stars)
                        }
                        FlowChips(job: j, showCategory: true)
                        if !j.summary.isEmpty { Text(j.summary).font(.sTitle3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                        if !j.snippet.isEmpty { Text(j.snippet).foregroundStyle(.secondary).lineLimit(8) }
                        if opened {
                            Label("Applied on their site? Click Mark applied & next, or Skip if you didn't.", systemImage: "info.circle")
                                .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modernPanel(tint: .blue)
                    .padding(16)
                }
                .id(j.id)
                .transition(reduceMotion ? .identity : .opacity)
                Divider()
                HStack(spacing: 10) {
                    Button { model.hide(j); hidden += 1; next() } label: { Label("Hide", systemImage: "eye.slash") }.keyboardShortcut("h", modifiers: [])
                    Button { if !model.isSaved(j) { model.toggleSaved(j) }; saved += 1; next() } label: { Label("Save for later", systemImage: "bookmark") }.keyboardShortcut("s", modifiers: [])
                    Spacer()
                    Button { skipped += 1; next() } label: { Label("Skip", systemImage: "forward") }.keyboardShortcut(.rightArrow, modifiers: [])
                    Button { if !model.isApplied(j) { model.markApplied(j); applied += 1 } else { skipped += 1 }; next() } label: { Label("Mark applied & next", systemImage: "checkmark.circle") }
                        .keyboardShortcut("a", modifiers: [])
                    AnswersMenu(job: j).fixedSize()
                    Button { model.applyInExternalBrowser(j); opened = true } label: { Image(systemName: "arrow.up.right.square") }
                        .help("Open in external browser").accessibilityLabel("Open in external browser")
                    Button { model.apply(j); opened = true } label: { Label("Apply", systemImage: "arrow.up.right.square.fill").font(.sTitle3.bold()).frame(minWidth: 120) }
                        .buttonStyle(.borderedProminent).controlSize(.extraLarge).keyboardShortcut(.defaultAction)
                }
                .controlSize(.large)
                .padding(18)
                Text("Keys: Return = Apply · A = Mark applied & next · → = Skip · S = Save · H = Hide · Esc = Close")
                    .font(.sCaption).foregroundStyle(.secondary).padding(.bottom, 12)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 60)).foregroundStyle(.green)
                    Text("Session complete!").font(.sLargeTitle.bold())
                    Text("You reviewed \(min(index, queue.count)) opportunities and applied to \(applied).")
                        .font(.sTitle3).foregroundStyle(.secondary)
                    Text("Saved or skipped a job? That's a useful decision, too.")
                        .font(.sCallout).foregroundStyle(.secondary)
                    EnergyCheckIn().fixedSize().padding(.vertical, 6)
                    Button("Close") { dismiss() }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 780, height: 640)
        .background { AppBackdrop() }
        .onAppear { model.applyModeOpen = true }
        .onDisappear { model.applyModeOpen = false; if applied > 0 { model.tally(Counter.applyModeRuns) } }
    }

    private func next() {
        opened = false
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) { index += 1 }
    }
}

/// A short, editable cover note for a job, built from the job, your matching skills and your saved details.
@MainActor func coverNote(_ j: Job, _ model: AppModel) -> String {
    let d = model.settings.myDetails
    let mine = Set(model.state.resumeSkills)
    let skills = j.skills.filter { mine.contains($0) }.prefix(3)
    let name = (d["name"] ?? "").trimmingCharacters(in: .whitespaces)
    var lines: [String] = ["Dear \(j.company) Hiring Team,", ""]
    lines.append("I'm excited to apply for the \(j.title) position. I take pride in clear, friendly communication and reliable follow-through.")
    if !skills.isEmpty {
        lines.append("My experience with \(skills.joined(separator: ", ")) lines up well with what you're looking for.")
    }
    if let pitch = d["pitch"], !pitch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { lines.append(pitch) }
    if let why = d["why"], !why.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { lines.append(why) }
    lines.append("")
    lines.append("Thank you for your time. I'd welcome the chance to talk about how I can help your team.")
    lines.append("")
    lines.append("Sincerely,")
    lines.append(name.isEmpty ? "[Your name]" : name)
    for k in ["email", "phone"] { if let v = d[k], !v.isEmpty { lines.append(v) } }
    return lines.joined(separator: "\n")
}

/// Your name and contact lines for the bottom of an email.
@MainActor private func signature(_ model: AppModel) -> [String] {
    let d = model.settings.myDetails
    let name = (d["name"] ?? "").trimmingCharacters(in: .whitespaces)
    var lines = [name.isEmpty ? "[Your name]" : name]
    for k in ["email", "phone"] { if let v = d[k], !v.isEmpty { lines.append(v) } }
    return lines
}

/// A short, polite follow-up for an application with no reply yet.
@MainActor func followUpNote(_ t: Tracked, _ model: AppModel) -> String {
    let when = t.applied.formatted(.dateTime.month(.wide).day())
    var lines = ["Subject: Following up on my application for \(t.job.title)", "",
                 "Hello \(t.job.company) Hiring Team,", "",
                 "I applied for the \(t.job.title) position on \(when) and wanted to follow up. I'm still very interested in the role and would be glad to share anything else that would help.", "",
                 "Thank you for your time, and I look forward to hearing from you.", "",
                 "Best regards,"]
    lines += signature(model)
    return lines.joined(separator: "\n")
}

/// A thank-you note to send the same day as an interview.
@MainActor func thankYouNote(_ t: Tracked, _ model: AppModel) -> String {
    var lines = ["Subject: Thank you, \(t.job.title) interview", "",
                 "Hello,", "",
                 "Thank you for taking the time to talk with me about the \(t.job.title) position at \(t.job.company). I enjoyed learning more about the team, and our conversation made me even more excited about the role.", "",
                 "Please let me know if there's anything else I can provide. I look forward to the next steps.", "",
                 "Best regards,"]
    lines += signature(model)
    return lines.joined(separator: "\n")
}

/// The best few jobs right now, picked from the current list.
struct TopPicks: View {
    @Environment(AppModel.self) private var model
    let jobs: [Job]
    var startPlan: ([Job]) -> Void = { _ in }

    private var plan: (jobs: [Job], tired: Bool) { model.todaysPlan(jobs) }
    var body: some View {
        let picks = bestJobs(jobs, limit: 3, include: { !model.isApplied($0) && !model.isSaved($0) }, score: { model.pickScore($0) })
        if !picks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Top picks for you", systemImage: "sparkles").font(.sTitle3.bold()).foregroundStyle(.orange)
                    Spacer()
                    let p = plan
                    if !p.jobs.isEmpty {
                        Button { startPlan(p.jobs) } label: {
                            Label("Start today's \(p.jobs.count)" + (p.tired ? " (quick ones)" : ""), systemImage: p.tired ? "bolt.fill" : "play.fill")
                                .font(.sHeadline)
                        }
                        .buttonStyle(.borderedProminent).tint(.yellow).foregroundStyle(.black).controlSize(.large)
                        .help(p.tired ? "The best quick applications for a low-energy day, one at a time in Apply mode"
                                      : "Your best \(p.jobs.count) jobs for today, one at a time in Apply mode (matching your resume, well rated, not ghost jobs)")
                    } else if model.settings.dailyGoal > 0 && model.stats.today >= model.settings.dailyGoal {
                        Label("Today's goal done 🎉", systemImage: "checkmark.seal.fill").font(.sCallout.bold()).foregroundStyle(.green)
                    }
                    Button { var x = model.settings; x.showTopPicks = false; model.settings = x } label: { Image(systemName: "xmark") }
                        .buttonStyle(.borderless).help("Hide Top picks (turn back on in Settings › Appearance)")
                }
                HStack(alignment: .top, spacing: 12) {
                    ForEach(picks) { j in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                CompanyBadge(name: j.company, size: 26)
                                Text(j.company).font(.sHeadline.bold()).foregroundStyle(.primary).lineLimit(2)
                            }
                            Text(j.title).font(.sTitle3.bold()).foregroundStyle(.primary).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 6) {
                                StarsView(stars: j.stars)
                                if !j.pay.isEmpty { Text(payText(j, model.settings.payDisplay)).font(.sCaption.bold()).foregroundStyle(.green).lineLimit(1) }
                            }
                            Spacer(minLength: 0)
                            HStack {
                                Button { model.apply(j) } label: { Label("Apply", systemImage: "arrow.up.right.square.fill").font(.sHeadline) }
                                    .buttonStyle(.borderedProminent).controlSize(.large)
                                Button { model.applyInExternalBrowser(j) } label: { Image(systemName: "arrow.up.right.square") }
                                    .help("Open in external browser").accessibilityLabel("Open in external browser")
                                Button { model.toggleSaved(j) } label: {
                                    Image(systemName: model.isSaved(j) ? "bookmark.fill" : "bookmark")
                                }.help(model.isSaved(j) ? "Remove from Saved" : "Save for later")
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
                        .modernPanel(tint: .blue)
                    }
                }
            }
            .padding(14).glassCard()
        }
    }
}

/// Add, replace or remove your resume, from wherever it's shown.
struct ResumeButton: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.state.resumeName.isEmpty {
            Button { model.pickingResume = true } label: { Label("Add your resume", systemImage: "doc.badge.plus") }
                .buttonStyle(.borderedProminent).tint(.teal)
                .help("See how well every job matches you. You can also drag your resume file onto this window. It stays on your Mac.")
        } else {
            Menu {
                Text("\(model.state.resumeSkills.count) skills found")
                if model.state.resumeProfile != nil {
                    Button("Jobs that fit my resume…") { model.resumeFit = ResumeFitRef() }
                } else {
                    Button("Add it again to see match %…") { model.pickingResume = true }
                }
                Button("Replace resume…") { model.pickingResume = true }
                Button("Remove resume", role: .destructive) { model.removeResume() }
            } label: { Label("Resume", systemImage: "doc.text.fill") }
                .fixedSize()
                .help("Your resume: \(model.state.resumeName)")
        }
    }
}

/// After adding a resume: what JobPerch learned, and the job types to search.
struct ResumeFitSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []

    var body: some View {
        let p = model.state.resumeProfile ?? ResumeProfile()
        let types = Array(p.categories.prefix(6))
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "person.text.rectangle.fill").font(.system(size: 36)).foregroundStyle(.teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your resume is in").font(.sTitle2.bold())
                    Text(summary(p)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if types.isEmpty {
                Text("JobPerch couldn't spot job titles it knows in your resume, so it will match jobs on your skills. Every job now shows a match %.")
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Jobs like the ones you've had").font(.sHeadline)
                ForEach(types, id: \.self) { t in
                    Toggle(isOn: Binding(get: { picked.contains(t) }, set: { if $0 { picked.insert(t) } else { picked.remove(t) } })) {
                        HStack {
                            Label(t, systemImage: categoryIcon(t))
                            if model.settings.categories.contains(t) { Text("already searched").font(.sCaption).foregroundStyle(.secondary) }
                        }
                    }
                    .toggleStyle(.checkbox)
                }
            }
            Text("Every job now shows how well it matches your resume, and you can sort by Best match.").font(.sCallout).foregroundStyle(.secondary)
            HStack {
                Button("Not now") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button { model.searchResumeTypes(Array(picked)); dismiss() } label: {
                    Label(types.isEmpty ? "Sort by best match" : "Find jobs that fit me", systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28).frame(width: 480)
        .onAppear { picked = Set(types.prefix(3)) }
    }

    private func summary(_ p: ResumeProfile) -> String {
        var parts: [String] = []
        if p.years > 0 { parts.append("about \(p.years) year\(p.years == 1 ? "" : "s") of work") }
        if !p.skills.isEmpty { parts.append("\(p.skills.count) skill\(p.skills.count == 1 ? "" : "s")") }
        switch p.education {
        case "bachelor": parts.append("a degree")
        case "associate": parts.append("an associate degree")
        case "high school": parts.append("a high school diploma")
        default: break
        }
        return parts.isEmpty ? "It stays on your Mac." : "Found " + parts.joined(separator: ", ") + ". It stays on your Mac."
    }
}

/// Experience, schedule, setup, other requirements and benefits, as short labels.
struct RequirementsSection: View {
    let reqs: JobReqs
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Requirements & schedule").font(.sCaption.bold())
            row("Experience", "person.badge.clock", reqs.experience, .teal)
            row("Schedule", "clock", reqs.schedule + (yourHours(reqs.schedule).map { [$0.text] } ?? []), .blue)
            row("Your setup", "desktopcomputer", reqs.setup, .indigo)
            row("Also needed", "checklist", reqs.other, .purple)
            row("Benefits", "heart.text.square", reqs.benefits, .green)
            Text("Read from the posting. Always confirm details on the employer's page.").font(.sCaption2).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func row(_ title: String, _ icon: String, _ items: [String], _ color: Color) -> some View {
        if !items.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label(title, systemImage: icon).font(.sCaption).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                FlowLayout(spacing: 6) {
                    ForEach(items, id: \.self) { t in
                        let warn = t.contains("Mac") || t.contains("Windows") || t == "No benefits" || t.contains("1099") || t.hasPrefix("Talent pool")
                        Chip(text: t, color: warn ? .orange : color)
                    }
                }
            }
        }
    }
}

/// Copies an answer to a common application question, filled in for this job.
struct AnswersMenu: View {
    @Environment(AppModel.self) private var model
    let job: Job
    var body: some View {
        Menu {
            ForEach(applicationQuestions) { q in
                Button(q.question) {
                    copyText(model.answer(q, for: job))
                    model.show(q.draft.contains("___") && (model.settings.answers[q.key] ?? "").isEmpty
                               ? "Answer copied. Fill in the blanks (___) with your own story"
                               : "Answer copied. Paste it into the application")
                }
            }
            Divider()
            SettingsLink { Text("Edit my answers… (Settings › Answers)") }
        } label: { Label("Copy an answer", systemImage: "text.bubble") }
        .help("Answers to the questions applications ask, filled in for \(job.company)")
    }
}

/// The job list's keyboard shortcuts, in a popover rather than a line that gets cut off in narrow windows.
struct ShortcutsButton: View {
    @State private var open = false
    private let keys: [(String, String)] = [
        ("↑ ↓", "Move between jobs"), ("Space", "Show or hide details"), ("Return", "Apply"),
        ("S", "Save for later"), ("H", "Hide the job"), ("C", "About the company"),
    ]
    var body: some View {
        Button { open.toggle() } label: { Label("Shortcuts", systemImage: "keyboard") }
            .buttonStyle(.borderless).foregroundStyle(.secondary).font(.sCaption)
            .help("Keyboard shortcuts for the job list")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                    ForEach(keys, id: \.0) { k in
                        GridRow {
                            Text(k.0).font(.sCallout.monospaced().bold())
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                            Text(k.1).font(.sCallout)
                        }
                    }
                }
                .padding(16)
            }
    }
}

/// Why a job has its stars: each part as a small bar, with what helped (✓) and what didn't (✗).
struct StarBreakdown: View {
    let job: Job
    var body: some View {
        let parts = starParts(job, direct: readers[job.source] != nil)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("Why \(job.stars.formatted()) stars").font(.sCaption.bold())
                StarsView(stars: job.stars, size: 10)
            }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                ForEach(parts) { p in
                    GridRow(alignment: .top) {
                        Text(p.name).font(.sCaption.weight(.semibold)).frame(width: 110, alignment: .leading)
                        ProgressView(value: p.points, total: p.max)
                            .tint(p.points >= p.max * 0.75 ? .green : p.points >= p.max * 0.4 ? .orange : .red)
                            .frame(width: 70)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(p.good, id: \.self) { Label($0, systemImage: "checkmark").foregroundStyle(.green) }
                            ForEach(p.bad, id: \.self) { Label($0, systemImage: "xmark").foregroundStyle(.orange) }
                        }
                        .font(.sCaption)
                        .labelStyle(TightLabel())
                    }
                }
            }
            Text("Change how much each part counts in Settings › Stars.").font(.sCaption2).foregroundStyle(.tertiary)
        }
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) { configuration.icon.font(.sCaption2.bold()); configuration.title }
    }
}

/// Suggestions under the search box: matching companies and job titles from your list, then handy searches
/// (the box also finds skills, benefits and requirements).
struct SearchSuggestions: View {
    @Environment(AppModel.self) private var model
    let typed: String
    private static let handy: [(String, String)] = [
        ("title:\"customer service\"|\"member support\"", "headphones"), ("experience:\"entry level\"", "briefcase"),
        ("is:new has:pay -is:expired", "sparkles"), ("maxexp:1y maxapply:10", "clock"), ("posted:24h mode:remote", "clock"), ("closing:7d", "calendar"),
        ("mode:remote minpay:20", "house"), ("mode:hybrid|office minpay:18", "building.2"),
        ("title:claims|billing", "briefcase"), ("benefit:401k -schedule:weekends", "calendar"),
        ("title:\"customer service\" -sales", "briefcase"), ("skill:Excel", "checklist"), ("company:Amazon", "building.2"),
        ("health insurance", "cross.case"), ("no degree", "graduationcap"), ("part-time", "clock"), ("full-time", "briefcase"),
        ("chat", "bubble.left.and.bubble.right"), ("data entry", "keyboard"), ("medical billing", "stethoscope"),
        ("bilingual", "globe"), ("equipment provided", "desktopcomputer"), ("entry level", "figure.walk"),
    ]
    var body: some View {
        let t = typed.trimmingCharacters(in: .whitespaces).lowercased()
        let suggestions = model.jobSuggestions(t)
        let companies = suggestions.companies
        let titles = suggestions.titles
        let handy = Self.handy.filter { t.isEmpty || ($0.0.hasPrefix(t) && $0.0 != t) }.prefix(t.isEmpty ? 6 : 3)
        ForEach(companies, id: \.self) { c in Label(c, systemImage: "building.2").searchCompletion(c) }
        ForEach(titles, id: \.self) { c in Label(c, systemImage: "briefcase").searchCompletion(c) }
        ForEach(Array(handy), id: \.0) { h in Label(h.0, systemImage: h.1).searchCompletion(h.0) }
    }
}

/// The posting's own list of requirements, with a check on items that mention a skill from your resume.
struct AsksSection: View {
    let asks: [String]
    let skills: [String]
    var body: some View {
        let mine = asksOnResume(asks, skills: skills)
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("What they ask for").font(.sCaption.bold())
                if !mine.isEmpty {
                    Text("\(mine.count) on your resume").font(.sCaption2.bold()).foregroundStyle(.green)
                        .padding(.horizontal, 6).padding(.vertical, 1).background(.green.opacity(0.12), in: Capsule())
                }
            }
            ForEach(asks, id: \.self) { a in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: mine.contains(a) ? "checkmark.circle.fill" : "circle")
                        .font(.sCaption2).foregroundStyle(mine.contains(a) ? Color.green : Color.secondary)
                    Text(a).font(.sCaption).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }
            Text("From the posting's own requirements. A green check means it mentions a skill on your resume.")
                .font(.sCaption2).foregroundStyle(.tertiary)
        }
    }
}
