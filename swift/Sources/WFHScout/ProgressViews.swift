import SwiftUI
import Charts
import ScoutCore
import UniformTypeIdentifiers

struct AppliedView: View {
    @Environment(AppModel.self) private var model
    @State private var exporting = false
    @State private var exportKind = ExportKind.applications
    @State private var prep: PrepRef?
    @State private var showWorking = false
    enum ExportKind { case applications, workSearch }
    @State private var statusFilter = "All"

    var body: some View {
        let all = model.state.tracker.values.sorted { $0.applied > $1.applied }
        let rows = statusFilter == "All" ? all : statusFilter == "Follow up" ? all.filter { $0.needsFollowUp() } : all.filter { $0.status == statusFilter }
        let count = { (st: String) in all.filter { $0.status == st }.count }
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                StatTile(value: model.stats.today, label: "today", color: .blue)
                StatTile(value: model.stats.week, label: "this week", color: .teal)
                StatTile(value: model.stats.total, label: "applied", color: .green)
                StatTile(value: model.stats.interviews, label: "interviews", color: .indigo)
                StatTile(value: model.stats.streak, label: "day streak", color: .orange)
            }
            .padding(.horizontal, 16).padding(.top, 16)
            // Actions on their own row, so nothing gets squeezed.
            HStack(spacing: 10) {
                Spacer()
                if !model.offers.isEmpty {
                    Button { model.showOffers = true } label: { Label(model.offers.count == 1 ? "Your offer" : "Compare offers (\(model.offers.count))", systemImage: "gift") }
                        .buttonStyle(.bordered).controlSize(.large).tint(.green)
                }
                Button { showWorking = true } label: { Label("What's working", systemImage: "chart.bar.doc.horizontal") }
                    .controlSize(.large)
                    .help("Which kinds of jobs, places to apply and habits are getting you interviews")
                Button { model.showWeek = true } label: { Label("Your week", systemImage: "calendar.badge.checkmark") }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .help("Your last 7 days: applications, interviews, new jobs and possible scams filtered")
                Menu {
                    Button("Applications spreadsheet") { exportKind = .applications; exporting = true }
                    Button("Work-search log (for unemployment)") { exportKind = .workSearch; exporting = true }
                } label: { Label("Export", systemImage: "tablecells") }
                .fixedSize()
                .disabled(rows.isEmpty)
                .help("Save your applications as a spreadsheet, or as a dated work-search log with employer, position, method, website and result, which most state unemployment offices ask for")
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
            if let next = model.upcomingInterviews.first, let at = next.interviewAt {
                HStack(spacing: 10) {
                    Image(systemName: "person.wave.2.fill").font(.sTitle3).foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Next interview: \(next.job.company)").font(.sHeadline)
                        Text(at.formatted(.dateTime.weekday(.wide).month().day().hour().minute()) + " · " + at.formatted(.relative(presentation: .named)))
                            .font(.sCallout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !next.interviewLink.isEmpty, URL(string: next.interviewLink)?.scheme?.hasPrefix("http") == true {
                        Button { model.open(next.interviewLink) } label: { Label("Join link", systemImage: "video") }
                    }
                    Button { prep = PrepRef(id: next.job.id); model.tally(Counter.prepOpened) } label: { Label("Prepare", systemImage: "list.bullet.clipboard") }
                        .buttonStyle(.borderedProminent)
                }
                .padding(12).glassCard().padding(.horizontal, 16).padding(.bottom, 8)
            }
            if !all.isEmpty {
                ActivityChart(tracked: all, goal: model.settings.dailyGoal)
                    .padding(.horizontal, 16).padding(.bottom, 10)
                // Pipeline: where your applications stand, and quick filters.
                HStack(spacing: 8) {
                    ForEach([StatusPill(name: "All", count: all.count, color: .accentColor, icon: "tray.full"),
                             StatusPill(name: "Applied", count: count("Applied"), color: .blue, icon: "paperplane"),
                             StatusPill(name: "Interview", count: count("Interview"), color: .indigo, icon: "person.wave.2"),
                             StatusPill(name: "Offer", count: count("Offer"), color: .green, icon: "gift"),
                             StatusPill(name: "Rejected", count: count("Rejected"), color: .gray, icon: "xmark.circle"),
                             StatusPill(name: "No response", count: count("No response"), color: .secondary, icon: "moon.zzz"),
                             StatusPill(name: "Follow up", count: model.followUps.count, color: .orange, icon: "bell")]) { item in
                        Button { statusFilter = item.name } label: {
                            HStack(spacing: 6) {
                                Image(systemName: item.icon)
                                Text(item.name)
                                Text("\(item.count)").bold().monospacedDigit()
                            }
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(statusFilter == item.name ? item.color.opacity(0.3) : item.color.opacity(0.1), in: Capsule())
                            .overlay(Capsule().strokeBorder(statusFilter == item.name ? item.color : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16).padding(.bottom, 10)
                // A month of silence: offer to mark those applications "No response", to keep the list tidy.
                let silent = silentApplications(all)
                if !silent.isEmpty && statusFilter == "All" {
                    HStack(spacing: 10) {
                        Image(systemName: "moon.zzz.fill").foregroundStyle(.secondary)
                        Text("\(silent.count) application\(silent.count == 1 ? " has" : "s have") had no reply in 30 days or more.").font(.sCallout)
                        Spacer()
                        Button("Mark as No response") {
                            for t in silent { model.updateTracked(t.job.id, status: "No response") }
                            model.show("Marked \(silent.count) as No response. It happens to everyone; on to the next")
                        }
                    }
                    .padding(10).background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 16).padding(.bottom, 8)
                }
                if !model.followUps.isEmpty && statusFilter != "Follow up" {
                    HStack(spacing: 10) {
                        Image(systemName: "bell.badge.fill").foregroundStyle(.orange)
                        Text("\(model.followUps.count) application\(model.followUps.count == 1 ? " has" : "s have") had no reply for a week or more. A short, polite follow-up email can help.")
                        Spacer()
                        Button("Show them") { statusFilter = "Follow up" }
                    }
                    .padding(12).glassCard().padding(.horizontal, 16).padding(.bottom, 10)
                }
            }
            if rows.isEmpty {
                ContentUnavailableView(all.isEmpty ? "No applications yet" : "None here", systemImage: "checkmark.seal",
                                       description: Text(all.isEmpty ? "Click Mark applied on a job and it shows up here, even after it drops out of search results." : "No applications with this status."))
            } else {
                Table(rows) {
                    TableColumn("Job") { t in
                        VStack(alignment: .leading) {
                            Button(t.job.title) { model.open(t.job.applyURL) }.buttonStyle(.link)
                            Text(t.job.company).font(.sCaption).foregroundStyle(.secondary)
                        }
                    }.width(min: 170, ideal: 220)
                    TableColumn("Pay") { t in Text(t.job.pay).foregroundStyle(.green).lineLimit(2) }.width(min: 70, ideal: 100)
                    TableColumn("Time") { t in
                        Menu(t.minutes.map { durationText($0) } ?? "—") {
                            ForEach([5, 10, 15, 20, 30, 45, 60, 90], id: \.self) { m in Button(durationText(m)) { model.setMinutes(t.job.id, m) } }
                            Divider()
                            Button("Not timed") { model.setMinutes(t.job.id, nil) }
                        }
                        .menuStyle(.borderlessButton).fixedSize()
                        .help("How long this application took. Timed automatically from Apply to Mark applied; click to correct it.")
                    }.width(70)
                    TableColumn("Applied") { t in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.applied.formatted(date: .abbreviated, time: .omitted))
                            if t.needsFollowUp() {
                                Menu {
                                    Button("Copy a follow-up email") { copyText(followUpNote(t, model)); model.show("Follow-up email copied. Paste it into your email") }
                                    Divider()
                                    Button("I followed up") { model.markFollowedUp(t.job.id) }
                                    Button("Remind me in 3 days") { model.snoozeFollowUp(t.job.id, days: 3) }
                                    Button("Remind me in a week") { model.snoozeFollowUp(t.job.id, days: 7) }
                                } label: { Label("Follow up", systemImage: "bell.fill").font(.sCaption.bold()).foregroundStyle(.orange) }
                                .menuStyle(.borderlessButton).fixedSize()
                            } else if t.followedUp {
                                Label("Followed up", systemImage: "checkmark").font(.sCaption).foregroundStyle(.secondary)
                            }
                        }
                    }.width(min: 100, ideal: 115)
                    TableColumn("Status") { t in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Picker("", selection: Binding(get: { t.status }, set: { model.updateTracked(t.job.id, status: $0) })) {
                                    ForEach(["Applied", "Interview", "Offer", "Rejected", "No response", "Withdrew"], id: \.self) { Text($0).tag($0) }
                                }.labelsHidden()
                                if t.status == "Interview" || t.status == "Offer" {
                                    Menu {
                                        if t.status == "Interview" {
                                            Button { prep = PrepRef(id: t.job.id); model.tally(Counter.prepOpened) } label: { Label("Prepare for the interview…", systemImage: "list.bullet.clipboard") }
                                            Button { model.interviewSheet = InterviewRef(id: t.job.id) } label: {
                                                Label(t.interviewAt == nil ? "Set interview time…" : "Change interview time…", systemImage: "calendar")
                                            }
                                            if t.interviewAt != nil {
                                                Button { model.addInterviewToCalendar(t.job.id) } label: { Label("Add to Calendar", systemImage: "calendar.badge.plus") }
                                            }
                                            Button { copyText(thankYouNote(t, model)); model.tally(Counter.thankYous); model.show("Thank-you note copied. Send it the same day as your interview") } label: {
                                                Label("Copy a thank-you note", systemImage: "envelope")
                                            }
                                        } else {
                                            Button { model.offerSheet = OfferRef(id: t.job.id) } label: { Label("Offer details…", systemImage: "gift") }
                                            Button { model.showOffers = true } label: { Label("Compare offers", systemImage: "rectangle.split.3x1") }
                                        }
                                    } label: { Image(systemName: "ellipsis.circle") }
                                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                                    .help(t.status == "Interview" ? "Prepare, interview time, Calendar and thank-you note" : "Offer details and comparing offers")
                                }
                            }
                            // The one date that matters for this stage.
                            if t.status == "Interview", let at = t.interviewAt {
                                Text("📅 " + at.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                                    .font(.sCaption).foregroundStyle(.indigo)
                            } else if t.status == "Interview" {
                                Button("Set interview time") { model.interviewSheet = InterviewRef(id: t.job.id) }.buttonStyle(.link).font(.sCaption)
                            } else if t.status == "Offer", let d = t.offerDeadline {
                                Text("Answer by " + d.formatted(.dateTime.month(.abbreviated).day())).font(.sCaption).foregroundStyle(.orange)
                            }
                        }
                    }.width(min: 160, ideal: 180)
                    TableColumn("Notes") { t in
                        TextField("Notes", text: Binding(get: { t.notes }, set: { model.updateTracked(t.job.id, notes: $0) }))
                    }.width(min: 90, ideal: 160)
                    TableColumn("") { t in
                        Button(role: .destructive) { model.unmarkApplied(t.job) } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
                    }.width(30)
                }
            }
        }
        .sheet(item: $prep) { p in InterviewPrepView(id: p.id) }
        .sheet(isPresented: $showWorking) { WhatsWorkingView().environment(model).modifier(AppLook(s: model.settings)) }
        .fileExporter(isPresented: $exporting, document: CSVDoc(text: exportKind == .workSearch ? workSearchCSV(rows) : csv(rows)), contentType: .commaSeparatedText,
                      defaultFilename: exportKind == .workSearch ? "Work search log" : "JobPerch applications") { r in
            if case .success = r { model.store.write { _, s, _ in s.bump(Counter.exports) }; model.store.persistSoon() }
        }
    }

    /// Oldest first, one row per contact, with the week it counts toward.
    private func workSearchCSV(_ rows: [Tracked]) -> String {
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var cal = Calendar(identifier: .gregorian); cal.firstWeekday = 1
        var out = "Week of,Date,Employer,Position,Method,Website,Result\n"
        for t in rows.sorted(by: { $0.applied < $1.applied }) {
            let week = cal.dateInterval(of: .weekOfYear, for: t.applied)?.start ?? t.applied
            let result: String
            switch t.status {
            case "Interview": result = "Interview"
            case "Offer": result = "Offer received"
            case "Rejected": result = "Not hired"
            case "Withdrew": result = "Withdrew"
            default: result = t.followedUp ? "Applied, followed up, awaiting reply" : "Applied, awaiting reply"
            }
            out += [week.formatted(date: .numeric, time: .omitted), t.applied.formatted(date: .numeric, time: .omitted),
                    t.job.company, t.job.title, "Online application", t.job.applyURL, result].map(q).joined(separator: ",") + "\n"
        }
        return out
    }

    private func csv(_ rows: [Tracked]) -> String {
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var out = "Job,Company,Pay,Applied,Status,Notes,Link\n"
        for t in rows {
            out += [t.job.title, t.job.company, t.job.pay, t.applied.formatted(date: .numeric, time: .omitted), t.status, t.notes, t.job.applyURL].map(q).joined(separator: ",") + "\n"
        }
        return out
    }
}

struct CSVDoc: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws { text = "" }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: Data(text.utf8)) }
}

struct StatTile: View {
    let value: Int
    let label: String
    var color: Color = .accentColor
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)").font(.system(size: 22 * TextScale.factor, weight: .regular, design: .rounded).bold()).foregroundStyle(color).contentTransition(.numericText())
            Text(label).font(.sCaption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        .glassCard(cornerRadius: 12)
    }
}

struct AchievementsView: View {
    @AppStorage("jobperch.focusBadge") private var focus = ""
    @Environment(AppModel.self) private var model
    @State private var show = AchievementListMode.all
    @State private var badgeQuery = ""
    @State private var group = "All"

    private var groups: [String] { achievementGroups.filter { group == "All" || $0 == group } }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                AchievementsHeader()
                if let badge = model.achievements.first(where: { $0.id == focus }) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(badge.unlocked == nil ? "Your goal" : "Goal achieved", systemImage: "flag.fill").foregroundStyle(.teal)
                        BadgeView(a: badge)
                        if let page = badge.goalActionPage {
                            Button("Open \(page.rawValue)", systemImage: page.icon) {
                                model.page = page
                            }.buttonStyle(.borderless)
                        }
                        if let next = nextAchievementGoal(after: badge, in: model.achievements) {
                            Button("Pin next goal: \(next.name)", systemImage: "flag") {
                                focus = next.id
                            }.buttonStyle(.borderless)
                        }
                        if achievementGroups.contains(badge.group) {
                            Button("Browse this goal’s category", systemImage: "square.grid.2x2") {
                                group = badge.group; badgeQuery = ""; show = .all
                            }.buttonStyle(.borderless)
                        }
                    }
                } else if let suggestion = todayAchievement(model.achievements, focus: "") {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Suggested goal", systemImage: "flag").foregroundStyle(.teal)
                        Button("Set \(suggestion.name) as goal") { focus = suggestion.id }
                            .buttonStyle(.borderless)
                        Text(suggestion.progressAccessibilityLabel).font(.sCaption).foregroundStyle(.secondary)
                    }
                }
                let matches = searchBadges(model.achievements, query: badgeQuery)
                let scoped = group == "All" ? matches : matches.filter { $0.group == group }
                let visible = show.badges(in: scoped)
                let nextUp = show == .all ? nextMilestones(visible) : []
                if !nextUp.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Next milestones", systemImage: "flag.checkered").font(.sTitle3.bold())
                        Text("Small wins count. Pick a badge to work toward at your own pace.")
                            .font(.sCallout).foregroundStyle(.secondary)
                    }
                    BadgeGrid(list: nextUp)
                }
                HStack {
                    Picker("Show badges", selection: $show) {
                        ForEach(AchievementListMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu).frame(width: 220)
                    Picker("Group", selection: $group) {
                        Text("All groups").tag("All")
                        ForEach(achievementGroups, id: \.self) { g in Text(g).tag(g) }
                    }
                    .frame(width: 220)
                    Spacer()
                }
                TextField("Search badges", text: $badgeQuery).textFieldStyle(.roundedBorder)
                if visible.isEmpty {
                    Text("No badges match these filters.").foregroundStyle(.secondary)
                    Button("Clear achievement filters") { badgeQuery = ""; group = "All"; show = .all }
                } else if show == .next || show == .quickWins || show == .starter || show == .started || show == .earned || show == .recent {
                    BadgeGrid(list: visible)
                } else {
                    let grouped = Dictionary(grouping: model.achievements, by: \.group)
                    let filtered = Dictionary(grouping: visible, by: \.group)
                    ForEach(groups, id: \.self) { g in
                        AchievementGroupSection(group: g, inGroup: grouped[g] ?? [], picked: filtered[g] ?? [])
                    }
                }
            }
            .padding(20)
        }
    }
}

struct AchievementsHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let all = model.achievements.count
        let got = model.achievements.filter { $0.unlocked != nil }.count
        let pct = Int((Double(got) / Double(max(all, 1)) * 100).rounded())
        let st = model.stats
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("Your trophy room", systemImage: "trophy.fill").font(.sTitle2.bold()).foregroundStyle(.primary)
                Spacer()
                Text("\(pct)% complete").font(.sTitle3.monospacedDigit()).foregroundStyle(.secondary)
                ResetAchievementsButton().buttonStyle(.borderless).padding(.leading, 8)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(got)").font(.system(size: 34 * TextScale.factor, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.72), value: got)
                Text("of \(all) badges unlocked").font(.sHeadline).foregroundStyle(.secondary)
            }
            ProgressView(value: Double(got), total: Double(max(all, 1))).tint(.orange)
            Text("\(st.total) applications · best day \(st.bestDay) · longest streak \(st.longestStreak) days · \(st.searches) searches")
                .font(.sCallout).foregroundStyle(.secondary)
        }
        .padding(20)
        .modernPanel(tint: .orange)
    }
}

struct AchievementGroupSection: View {
    let group: String
    let inGroup: [Achievement]
    let picked: [Achievement]
    private var list: [Achievement] {
        return picked.sorted { a, b in
            let x = (a.unlocked == nil ? 1 : 0, a.tier, a.goal), y = (b.unlocked == nil ? 1 : 0, b.tier, b.goal)
            return x < y
        }
    }

    var body: some View {
        let items = list
        if !items.isEmpty {
            let done = inGroup.filter { $0.unlocked != nil }.count
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(group).font(.sTitle3.bold())
                    Text("\(done) / \(inGroup.count)").foregroundStyle(.secondary)
                    if group != completionGroup && done == inGroup.count {
                        Label("Complete", systemImage: "checkmark.seal.fill").font(.sCallout.bold()).foregroundStyle(.purple)
                    }
                    if group == completionGroup {
                        Text("Earn any 3 badges in a category for its milestone. Reach every category milestone for Hall of Fame. Existing awards stay earned.")
                            .font(.sCallout).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 6)
                BadgeGrid(list: items)
            }
        }
    }
}

struct BadgeGrid: View {
    let list: [Achievement]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14)], spacing: 14) {
            ForEach(list) { a in BadgeView(a: a) }
        }
    }
}

/// Bronze → silver → gold → emerald → diamond colors by tier; completion badges are royal purple, Hall of Fame is rainbow gold.
func tierColors(_ tier: Int) -> [Color] {
    switch tier {
    case ...2: return [Color(red: 0.85, green: 0.55, blue: 0.3), Color(red: 0.65, green: 0.38, blue: 0.2)]
    case 3...4: return [Color(white: 0.82), Color(white: 0.55)]
    case 5...6: return [.yellow, .orange]
    case 7...9: return [.mint, .green, .teal]
    case 11...: return [.yellow, .orange, .pink, .purple]   // Hall of Fame
    case 10: return [Color(red: 0.6, green: 0.4, blue: 1.0), Color(red: 0.35, green: 0.15, blue: 0.7)]   // category complete
    default: return [.cyan, .blue, .indigo]
    }
}

struct BadgeView: View {
    @AppStorage("jobperch.focusBadge") private var focus = ""
    let a: Achievement
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let on = a.unlocked != nil
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                ZStack {
                    Circle().fill(on ? AnyShapeStyle(LinearGradient(colors: tierColors(a.tier), startPoint: .topLeading, endPoint: .bottomTrailing))
                                     : AnyShapeStyle(.quaternary))
                        .frame(width: 44, height: 44)
                    Image(systemName: a.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                }
                Spacer()
                if !on || focus == a.id {
                    Button { focus = focus == a.id ? "" : a.id } label: {
                        Image(systemName: focus == a.id ? "flag.fill" : "flag")
                    }.buttonStyle(.borderless).help(focus == a.id ? "Clear goal" : "Set as my badge goal")
                }
                if a.tier > 1 { Text(tierName(a.tier)).font(.sCaption2.bold()).foregroundStyle(.secondary) }
            }
            Text(a.name).font(.sHeadline).lineLimit(2)
            Text(a.desc).font(.sCaption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let d = a.unlocked {
                Text("Unlocked " + d.formatted(date: .abbreviated, time: .omitted)).font(.sCaption2).foregroundStyle(Color.accentColor)
            } else {
                ProgressView(value: Double(max(0, min(a.have, a.goal))), total: Double(max(a.goal, 1)))
                    .accessibilityLabel(a.progressAccessibilityLabel)
                HStack {
                    Text("\(a.have) / \(a.goal)").font(.sCaption2.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer(minLength: 2)
                    if a.oneAway {
                        Label("One away", systemImage: "flag.checkered").font(.sCaption2.bold()).foregroundStyle(.teal)
                    } else {
                        Text("\(a.remainingSteps) left").font(.sCaption2.bold()).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading)
        .padding(14)
        .glassCard()
        .opacity(on ? 1 : 0.75)
        .help(a.desc)
    }

    private func tierName(_ t: Int) -> String {
        switch t {
        case ...2: return "BRONZE"
        case 3...4: return "SILVER"
        case 5...6: return "GOLD"
        case 7...9: return "EMERALD"
        case 11...: return "HALL OF FAME"
        case 10: return "COMPLETE"
        default: return "DIAMOND"
        }
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    let openJobs: () -> Void
    @State private var expanded: String?
    @State private var confirmClear = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button { model.page = .jobs } label: { Label("Back to Jobs", systemImage: "chevron.left") }
                    .buttonStyle(.link)
                HStack {
                    Text("Your last 30 searches").font(.sTitle2.bold())
                    Spacer()
                    Button("Clear history", role: .destructive) { confirmClear = true }.disabled(model.history.isEmpty)
                }
                if model.history.isEmpty { ContentUnavailableView("No searches yet", systemImage: "clock") }
                ForEach(model.history) { h in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(h.started.formatted(date: .abbreviated, time: .shortened)).bold()
                                Text("\(Int(h.finished.timeIntervalSince(h.started)) / 60) min \(Int(h.finished.timeIntervalSince(h.started)) % 60) sec\(h.stopped ? " · stopped early" : "")")
                                    .font(.sCaption).foregroundStyle(.secondary)
                            }.frame(width: 180, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(h.found) jobs").bold(); Text("\(h.new) new").font(.sCaption).foregroundStyle(.secondary)
                            }.frame(width: 90, alignment: .leading)
                            Text("\(h.companies) companies, \(h.boards) job boards\n\(h.types) job types, last \(h.days >= 365 ? "any time" : "\(h.days) days")")
                                .font(.sCaption).foregroundStyle(.secondary).frame(width: 190, alignment: .leading)
                            Text(h.filtered.sorted { $0.value > $1.value }.map { "\($0.value) \($0.key)" }.joined(separator: ", "))
                                .font(.sCaption).foregroundStyle(.secondary)
                            Spacer()
                            Button("View") { model.viewingHistory = h; openJobs() }
                            if !h.leftOut.isEmpty {
                                Button(expanded == h.id ? "Close" : "Check left out") { expanded = expanded == h.id ? nil : h.id }
                            }
                        }
                        if expanded == h.id {
                            Text("These listings were filtered for possible scam signs or for being closed. If you independently check a company, you can mark it as reviewed. Critical scam checks still apply.")
                                .font(.sCaption).foregroundStyle(.secondary)
                            ForEach(h.leftOut, id: \.self) { x in
                                HStack {
                                    LeftOutText(x: x)
                                    Spacer()
                                    if !x.url.isEmpty { Button("Open") { model.open(x.url) } }
                                    if x.reason.hasPrefix("possible scam") && !x.company.isEmpty {
                                        Button(model.settings.trustCompanies.contains(x.company) ? "Reviewed ✓" : "Mark company reviewed") { model.trust(x.company) }
                                            .disabled(model.settings.trustCompanies.contains(x.company))
                                    }
                                }
                                Divider()
                            }
                        }
                    }
                    .padding(14).glassCard()
                }
            }
            .padding(20)
        }
        .confirmationDialog("Delete your search history?", isPresented: $confirmClear) {
            Button("Delete", role: .destructive) { model.store.clearHistory(); model.reload() }
        }
    }
}

struct LeftOutText: View {
    let x: LeftOut
    var body: some View {
        let company = x.company.isEmpty ? "unknown company" : x.company
        VStack(alignment: .leading) {
            HStack(spacing: 4) {
                Text(x.title).bold()
                Text("· \(company) · \(x.source)").foregroundStyle(.secondary)
            }
            Text(x.reason).font(.sCaption).foregroundStyle(.secondary)
        }
    }
}

/// Applications per day over the last two weeks; green bars meet your daily goal.
struct ActivityChart: View {
    let tracked: [Tracked]
    let goal: Int
    /// Folding the chart leaves more room for the list of applications.
    @AppStorage("activityChartShown") private var shown = true
    private struct Day: Identifiable { let date: Date; let count: Int; var id: Date { date } }
    private var days: [Day] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var counts: [Date: Int] = [:]
        for t in tracked { counts[cal.startOfDay(for: t.applied), default: 0] += 1 }
        return (0..<14).reversed().compactMap { back in
            cal.date(byAdding: .day, value: -back, to: today).map { Day(date: $0, count: counts[$0] ?? 0) }
        }
    }
    var body: some View {
        let d = days
        let total = d.reduce(0) { $0 + $1.count }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { withAnimation(.snappy) { shown.toggle() } } label: {
                    Image(systemName: "chevron.right").rotationEffect(.degrees(shown ? 90 : 0)).font(.sCaption.bold())
                }
                .buttonStyle(.borderless).help(shown ? "Hide the chart" : "Show the chart")
                Text("Last two weeks").font(.sHeadline)
                Text("\(total) application\(total == 1 ? "" : "s") · \(d.filter { goal > 0 && $0.count >= goal }.count) goal day\(d.filter { goal > 0 && $0.count >= goal }.count == 1 ? "" : "s")")
                    .foregroundStyle(.secondary)
                Spacer()
            }
            // The build check runs on a Mac with no graphics card, where Swift Charts can't draw.
            if !shown {
                EmptyView()
            } else if UITest.on {
                Text("(chart)").frame(height: 120)
            } else {
                chart(d)
            }
        }
        .padding(14).glassCard()
    }

    private func chart(_ d: [Day]) -> some View {
            Chart {
                ForEach(d) { day in
                    BarMark(x: .value("Day", day.date, unit: .day), y: .value("Applications", day.count))
                        .foregroundStyle(goal > 0 && day.count >= goal ? Color.green.gradient : Color.teal.gradient)
                        .cornerRadius(4)
                }
                if goal > 0 {
                    RuleMark(y: .value("Goal", goal))
                        .foregroundStyle(.orange.opacity(0.8))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .annotation(position: .top, alignment: .leading) { Text("Goal \(goal)").font(.sCaption2).foregroundStyle(.orange) }
                }
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day, count: 2)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated).day()) } }
            .frame(height: 120)
    }
}

struct StatusPill: Identifiable {
    let name: String, count: Int, color: Color, icon: String
    var id: String { name }
}


struct PrepRef: Identifiable { let id: String }

/// Everything for getting ready for one interview: practice questions, a checklist and your notes.
struct InterviewPrepView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var done: Set<Int> = []
    @State private var practiced: Set<Int> = []

    var body: some View {
        if let t = model.state.tracker[id] {
            let questions = InterviewPrep.questions(category: t.job.category)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Get ready for your interview").font(.sTitle2.bold())
                        Text("\(t.job.title) at \(t.job.company)").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                }
                .padding(20)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 10) {
                            Button { model.open(t.job.applyURL) } label: { Label("Reread the job listing", systemImage: "doc.text") }
                            Button { dismiss(); let name = t.job.company; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.companySheet = CompanyRef(name: name) } } label: { Label("About \(t.job.company)", systemImage: "building.2") }
                            Button { copyText(thankYouNote(t, model)); model.tally(Counter.thankYous); model.show("Thank-you note copied") } label: { Label("Copy thank-you note", systemImage: "envelope") }
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Practice out loud").font(.sHeadline)
                            Text("Answer each one in about a minute: what happened, what you did, and how it turned out. Tick the ones you've practiced.")
                                .font(.sCallout).foregroundStyle(.secondary)
                            ForEach(Array(questions.enumerated()), id: \.offset) { i, q in
                                Toggle(isOn: Binding(get: { practiced.contains(i) }, set: { if $0 { practiced.insert(i) } else { practiced.remove(i) } })) {
                                    Text(q).strikethrough(practiced.contains(i), color: .secondary)
                                }
                                .toggleStyle(.checkbox)
                            }
                            Text("\(practiced.count) of \(questions.count) practiced").font(.sCaption).foregroundStyle(.secondary)
                        }
                        .padding(14).glassCard()
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Before the interview").font(.sHeadline)
                            ForEach(Array(InterviewPrep.checklist.enumerated()), id: \.offset) { i, item in
                                Toggle(item, isOn: Binding(get: { done.contains(i) }, set: { if $0 { done.insert(i) } else { done.remove(i) } }))
                                    .toggleStyle(.checkbox)
                            }
                        }
                        .padding(14).glassCard()
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Your notes").font(.sHeadline)
                            Text("Interview time, who you're meeting, answers you want to remember. Saved with this application.")
                                .font(.sCallout).foregroundStyle(.secondary)
                            TextEditor(text: Binding(get: { model.state.tracker[id]?.notes ?? "" }, set: { model.updateTracked(id, notes: $0) }))
                                .font(.sBody).frame(minHeight: 110)
                                .scrollContentBackground(.hidden)
                                .padding(6).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .padding(14).glassCard()
                    }
                    .padding(20)
                }
            }
            .frame(width: 640, height: 680)
        } else {
            VStack {
                ContentUnavailableView("This application was removed", systemImage: "tray")
                Button("Close") { dismiss() }.keyboardShortcut(.defaultAction).padding(.bottom, 16)
            }
            .frame(width: 400, height: 260)
        }
    }
}

/// Your last 7 days at a glance, compared with the 7 before.
struct WeekReportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let w = model.week
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your week").font(.sLargeTitle.bold())
                        Text(w.start.formatted(.dateTime.month().day()) + " – " + w.end.formatted(.dateTime.month().day()))
                            .font(.sCallout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                }
                Text(cheer(w)).font(.sTitle3).fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 12) {
                    StatTile(value: w.applied, label: "applied", color: .green)
                    StatTile(value: w.interviews + w.offers, label: "interviews & offers", color: .indigo)
                    StatTile(value: w.newJobs, label: "new jobs found", color: .blue)
                    StatTile(value: w.scamsBlocked, label: "possible scams filtered", color: .red)
                }

                VStack(alignment: .leading, spacing: 8) {
                    line("arrow.up.right", trend(w.applied, w.appliedBefore, "applications"))
                    if model.settings.dailyGoal > 0 {
                        line("target", "You met your daily goal of \(model.settings.dailyGoal) on \(w.goalDays) of 7 days.")
                    }
                    if let b = w.bestDay, b.count > 1 { line("calendar", "Your best day was \(b.name), with \(b.count) applications.") }
                    if w.companies > 0 { line("building.2", "You applied at \(w.companies) different compan\(w.companies == 1 ? "y" : "ies").") }
                    if !w.topTypes.isEmpty {
                        line("tag", "Most applied: " + w.topTypes.map { "\($0.name.lowercased()) (\($0.count))" }.joined(separator: ", ") + ".")
                    }
                    if w.searches > 0 { line("magnifyingglass", "\(w.searches) search\(w.searches == 1 ? "" : "es") found \(w.newJobs) new jobs.") }
                    if w.minutesSpent > 0 {
                        line("timer", "You spent about \(durationText(w.minutesSpent)) applying" + (w.averageMinutes.map { ", about \(durationText($0)) each" } ?? "")
                             + (w.timedApps < w.applied ? " (\(w.timedApps) of \(w.applied) applications timed)." : "."))
                    }
                    if w.rejections > 0 { line("arrow.uturn.up", "\(w.rejections) rejection\(w.rejections == 1 ? "" : "s"). Every no gets you closer to a yes.") }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()

                if !w.energy.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Your energy", systemImage: "heart.circle").font(.sHeadline)
                        HStack(spacing: 14) {
                            ForEach(Array(w.energy.enumerated()), id: \.offset) { _, e in
                                VStack(spacing: 2) {
                                    Text(energyLevels[max(0, min(4, e.level - 1))].emoji).font(.system(size: 24 * TextScale.factor))
                                    Text(e.day).font(.sCaption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        Text(energyNote(w)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                }
                if w.followUpsWaiting > 0 {
                    HStack {
                        Label("\(w.followUpsWaiting) application\(w.followUpsWaiting == 1 ? " is" : "s are") waiting for a follow-up", systemImage: "arrow.turn.up.right")
                            .font(.sHeadline)
                        Spacer()
                        Button("Show them") { model.page = .applied; dismiss() }
                    }
                    .padding(14).glassCard()
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("Staying safe", systemImage: "shield.lefthalf.filled").font(.sHeadline)
                    Text(w.scamsBlocked == 0 ? "No likely scams turned up in your searches this week."
                         : "JobPerch kept \(w.scamsBlocked) likely scam\(w.scamsBlocked == 1 ? "" : "s") out of your list" + (w.scamsBlockedBefore > 0 ? " (\(w.scamsBlockedBefore) the week before)." : "."))
                        .fixedSize(horizontal: false, vertical: true)
                    if !w.impersonated.isEmpty {
                        Text("Scammers pretended to be: " + w.impersonated.map { "\($0.name) (\($0.count))" }.joined(separator: ", ")
                             + ". If one of them contacts you, look the job up on their real website first.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Button { model.page = .check; dismiss() } label: { Label("Check a job someone sent you", systemImage: "checkmark.shield") }
                        .buttonStyle(.link)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()

                HStack {
                    Button { copy(w) } label: { Label("Copy summary", systemImage: "doc.on.doc") }
                    Spacer()
                    Text("A summary also arrives Sunday evenings (turn it off in Settings, under Daily goal).").font(.sCaption).foregroundStyle(.secondary)
                }
            }
            .padding(24)
        }
        .frame(width: 640, height: 640)
        .background { AppBackdrop() }
    }

    private func energyNote(_ w: WeekReport) -> String {
        if w.drainedDays >= 3 {
            return "You felt tired or drained on \(w.drainedDays) days. Job hunting is draining work: shorter sessions, Low-energy mode and real breaks all count as progress."
        }
        if let a = w.averageEnergy, a <= 2.2 { return "Mostly fresh this week. A good time to tackle the longer applications." }
        return "Check in on Applied each day to see how your energy changes with your job search."
    }

    private func line(_ icon: String, _ text: String) -> some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: icon).foregroundStyle(.teal) }
    }

    private func trend(_ now: Int, _ before: Int, _ what: String) -> String {
        if before == 0 { return now == 0 ? "No \(what) yet. One good application today is a great start." : "\(now) \(what), up from none the week before." }
        if now == before { return "\(now) \(what), the same as the week before." }
        let pct = Int((Double(abs(now - before)) / Double(before) * 100).rounded())
        return "\(now) \(what), \(now > before ? "up" : "down") \(pct)% from \(before) the week before."
    }

    private func cheer(_ w: WeekReport) -> String {
        if w.offers > 0 { return "An offer this week. That's what it's all for. 🎉" }
        if w.interviews > 0 { return "You landed \(w.interviews) interview\(w.interviews == 1 ? "" : "s"). Your applications are working." }
        if w.applied >= 25 { return "A huge week: \(w.applied) applications. Remember to rest too." }
        if w.applied > w.appliedBefore && w.applied > 0 { return "You picked up the pace this week. Keep it going." }
        if w.applied > 0 { return "Steady progress: \(w.applied) application\(w.applied == 1 ? "" : "s") sent." }
        return "A quiet week. A fresh search might turn up something good."
    }

    private func copy(_ w: WeekReport) {
        var lines = ["My week (\(w.start.formatted(.dateTime.month().day())) – \(w.end.formatted(.dateTime.month().day())))",
                     "Applications: \(w.applied) (week before: \(w.appliedBefore))",
                     "Interviews & offers: \(w.interviews + w.offers)",
                     "New jobs found: \(w.newJobs)",
                     "Possible scams filtered: \(w.scamsBlocked)"]
        if !w.topTypes.isEmpty { lines.append("Most applied: " + w.topTypes.map { "\($0.name) (\($0.count))" }.joined(separator: ", ")) }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        model.show("Summary copied")
    }
}

/// "How drained do you feel today?" with five faces, and a gentle nudge toward Low-energy mode when you're worn out.
struct EnergyCheckIn: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let today = model.todayEnergy
        HStack(spacing: 10) {
            Text(today == nil ? "How's your energy today?" : "Today's energy:").font(.sCallout).foregroundStyle(.secondary)
            ForEach(Array(energyLevels.enumerated()), id: \.offset) { i, e in
                let level = i + 1
                Button { model.setEnergy(level) } label: {
                    Text(e.emoji).font(.system(size: 22 * TextScale.factor))
                        .padding(4)
                        .background(today == level ? Color.accentColor.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 8))
                        .opacity(today == nil || today == level ? 1 : 0.45)
                }
                .buttonStyle(.plain).help(e.name)
            }
            if let t = today, (1...energyLevels.count).contains(t) { Text(energyLevels[t - 1].name).font(.sCallout.bold()) }
            Spacer()
            if let t = today, t >= 4, !model.settings.lowEnergy {
                Button { var x = model.settings; x.lowEnergy = true; model.settings = x; model.page = .jobs } label: {
                    Label("Show only quick applications", systemImage: "bolt.fill")
                }
                .help("Low-energy mode: hides jobs with long forms, tests, cover letters or video interviews")
            }
        }
    }
}

/// Set an interview's date, time, length and meeting link; optionally add it to Calendar.
struct InterviewTimeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var when = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: Date().addingTimeInterval(86400)) ?? Date()
    @State private var minutes = 30
    @State private var link = ""

    var body: some View {
        let t = model.state.tracker[id]
        VStack(alignment: .leading, spacing: 14) {
            Text("Interview with \(t?.job.company ?? "the employer")").font(.sTitle2.bold())
            Text(t?.job.title ?? "").foregroundStyle(.secondary)
            Form {
                DatePicker("Date and time", selection: $when, displayedComponents: [.date, .hourAndMinute])
                Picker("Length", selection: $minutes) {
                    ForEach([15, 20, 30, 45, 60, 90], id: \.self) { Text(durationText($0)).tag($0) }
                }
                TextField("Meeting link or phone number (optional)", text: $link)
            }
            .formStyle(.grouped)
            Text("You'll get a reminder an hour before. Times are in your Mac's time zone, so double-check if the employer named a different one.")
                .font(.sCaption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") { model.setInterview(id, at: when, minutes: minutes, link: link, addToCalendar: false); dismiss() }
                Button { model.setInterview(id, at: when, minutes: minutes, link: link, addToCalendar: true); dismiss() } label: {
                    Label("Save and add to Calendar", systemImage: "calendar.badge.plus")
                }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 460)
        .onAppear {
            if let t, let at = t.interviewAt { when = at; minutes = t.interviewMinutes; link = t.interviewLink }
        }
    }
}

/// What the jobs in your latest search say about each kind of work.
struct InsightsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let jobs = model.results.filter { !model.isHidden($0) }
        let m = marketInsights(jobs)
        let mine = Set(model.state.resumeProfile?.categories.prefix(3).map { $0 } ?? [])
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Job market insights").font(.sLargeTitle.bold())
                        Text("From the \(m.total) jobs in your latest search").font(.sCallout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                }
                if m.total == 0 {
                    Text("Run a search first, then come back to see typical pay and more for each kind of job.").foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 12) {
                        tile(hourlyText(m.medianPay), "typical pay", .green)
                        tile("\(m.healthShare)%", "with health insurance", .pink)
                        tile("\(m.noDegreeShare)%", "no degree needed", .teal)
                        tile("\(m.quickShare)%", "quick to apply", .orange)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("By job type").font(.sTitle3.bold())
                        Text("Typical pay is the middle of the jobs that list pay; the range is the middle half. Click a type to see its jobs.")
                            .font(.sCaption).foregroundStyle(.secondary)
                        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                            GridRow {
                                Text("Job type"); Text("Jobs"); Text("Typical pay"); Text("Range"); Text("Health ins."); Text("No degree"); Text("Daytime")
                            }
                            .font(.sCaption.bold()).foregroundStyle(.secondary)
                            Divider().gridCellColumns(7)
                            ForEach(m.types) { t in
                                GridRow {
                                    Button {
                                        var x = model.settings; x.filterCategories = [t.category]; model.settings = x
                                        model.page = .jobs; dismiss()
                                    } label: {
                                        HStack(spacing: 4) {
                                            if mine.contains(t.category) { Image(systemName: "star.fill").foregroundStyle(.yellow).help("Matches your resume") }
                                            Label(t.category, systemImage: categoryIcon(t.category)).lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(.link)
                                    Text("\(t.jobs)").monospacedDigit()
                                    Text(hourlyText(t.medianPay)).foregroundStyle(.green).monospacedDigit()
                                    Text(t.withPay >= 3 ? hourlyText(t.lowPay).replacingOccurrences(of: "/hr", with: "") + "–" + hourlyText(t.highPay) : "—")
                                        .foregroundStyle(.secondary).monospacedDigit()
                                    Text("\(t.share(t.healthInsurance))%").monospacedDigit()
                                    Text("\(t.share(t.noDegree))%").monospacedDigit()
                                    Text("\(t.share(t.dayHours))%").monospacedDigit()
                                }
                                .font(.sCallout)
                            }
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()

                    if !m.topPayers.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Best-paying companies").font(.sTitle3.bold())
                            ForEach(m.topPayers) { c in
                                HStack {
                                    Button(c.company) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { model.companySheet = CompanyRef(name: c.company) } }
                                        .buttonStyle(.link)
                                    Spacer()
                                    Text(hourlyText(c.medianPay, yearly: true)).foregroundStyle(.green).monospacedDigit()
                                    Text("· \(c.jobs) job\(c.jobs == 1 ? "" : "s")").foregroundStyle(.secondary)
                                }
                                .font(.sCallout)
                            }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                    }
                    Text("Health insurance, degree and hours come from what postings say, so the real numbers may be a little higher. Use typical pay as a guide when a job asks for your pay expectations.")
                        .font(.sCaption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(24)
        }
        .frame(width: 820, height: 680)
        .background { AppBackdrop() }
    }

    private func tile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 22 * TextScale.factor, weight: .bold, design: .rounded)).foregroundStyle(color)
            Text(label).font(.sCaption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        .glassCard(cornerRadius: 12)
    }
}

/// The pay offered, start date and answer deadline for one offer.
struct OfferSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var pay = ""
    @State private var hasStart = false
    @State private var start = Date().addingTimeInterval(14 * 86400)
    @State private var hasDeadline = false
    @State private var deadline = Date().addingTimeInterval(3 * 86400)

    var body: some View {
        let t = model.state.tracker[id]
        VStack(alignment: .leading, spacing: 14) {
            Label("Offer from \(t?.job.company ?? "the employer")", systemImage: "gift.fill").font(.sTitle2.bold()).foregroundStyle(.green)
            Text(t?.job.title ?? "").foregroundStyle(.secondary)
            Form {
                TextField("Pay offered", text: $pay, prompt: Text(t?.job.pay.isEmpty == false ? "Posted: \(t!.job.pay)" : "for example $19/hr or $42,000/yr"))
                Toggle("Start date", isOn: $hasStart)
                if hasStart { DatePicker("Starts", selection: $start, displayedComponents: .date) }
                Toggle("They need an answer by", isOn: $hasDeadline)
                if hasDeadline { DatePicker("Respond by", selection: $deadline, displayedComponents: .date) }
            }
            .formStyle(.grouped)
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") {
                    model.setOffer(id, pay: pay, start: hasStart ? start : nil, deadline: hasDeadline ? deadline : nil)
                    dismiss()
                }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 460)
        .onAppear {
            guard let t else { return }
            pay = t.offerPay
            if let s = t.offerStart { hasStart = true; start = s }
            if let d = t.offerDeadline { hasDeadline = true; deadline = d }
        }
    }
}

/// Offers side by side, strongest values highlighted, with things worth asking about.
struct OffersView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let offers = Array(model.offers.prefix(4))
        let rows = compareOffers(offers, profile: model.state.resumeProfile)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text(offers.count == 1 ? "Your offer 🎉" : "Compare your offers 🎉").font(.sLargeTitle.bold())
                    Spacer()
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                }
                Text("The strongest value in each row is in green. The numbers come from the postings and what you entered, so confirm the details with each employer before you decide.")
                    .font(.sCallout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow {
                        Text("")
                        ForEach(offers.indices, id: \.self) { i in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(offers[i].job.company).font(.sHeadline)
                                Button(offers[i].offerPay.isEmpty ? "Add offer details" : "Edit details") {
                                    let id = offers[i].job.id
                                    dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { model.offerSheet = OfferRef(id: id) }
                                }
                                .buttonStyle(.link).font(.sCaption)
                            }
                        }
                    }
                    Divider().gridCellColumns(offers.count + 1)
                    ForEach(rows) { r in
                        GridRow {
                            Text(r.label).font(.sCallout).foregroundStyle(.secondary)
                            ForEach(r.values.indices, id: \.self) { i in
                                Text(r.values[i]).font(r.best.contains(i) ? .sCallout.bold() : .sCallout)
                                    .foregroundStyle(r.best.contains(i) ? Color.green : Color.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: 200, alignment: .leading)
                            }
                        }
                    }
                }
                .padding(14).glassCard()
                ForEach(offers.indices, id: \.self) { i in
                    let notes = offerNotes(offers[i])
                    if !notes.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(offers[i].job.company).font(.sHeadline)
                            ForEach(notes, id: \.self) { n in
                                Label { Text(n).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "lightbulb").foregroundStyle(.yellow) }
                                    .font(.sCallout)
                            }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                    }
                }
                if model.offers.count > 4 { Text("Showing your 4 best-paying offers.").font(.sCaption).foregroundStyle(.secondary) }
            }
            .padding(24)
        }
        .frame(width: 860, height: 640)
        .background { AppBackdrop() }
    }
}

/// Interview rates from your own applications, by job type, where you applied, match, effort and timing.
struct WhatsWorkingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let w = whatsWorking(Array(model.state.tracker.values), profile: model.state.resumeProfile)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("What's working").font(.sLargeTitle.bold())
                        Text("From your \(w.total) application\(w.total == 1 ? "" : "s")").font(.sCallout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                }
                if !w.enough {
                    Text("Apply to a few more jobs (at least 5), and keep each one's status up to date on Applied (Interview, Rejected, No response). Then this shows which kinds of jobs and habits get you interviews.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: 12) {
                        tile("\(w.interviewRate)%", "got an interview", .indigo)
                        tile("\(w.responseRate)%", "heard back at all", .teal)
                        tile("\(w.interviews)", "interviews and offers", .green)
                    }
                    Text("Compare your own groups with each other: they show where your time pays off. Keep statuses up to date on Applied (Interview, Rejected, No response) for the most accurate picture.")
                        .font(.sCaption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    ForEach(w.sections) { sec in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(sec.title).font(.sTitle3.bold())
                            if let b = sec.best {
                                Label("Best so far: \(b.name), \(b.interviewRate)% interviews", systemImage: "star.fill")
                                    .font(.sCallout).foregroundStyle(.yellow)
                            }
                            ForEach(sec.groups) { g in
                                HStack(spacing: 10) {
                                    if sec.title == "Job type" { Image(systemName: categoryIcon(g.name)).foregroundStyle(categoryColor(g.name)).frame(width: 20) }
                                    Text(g.name).frame(width: 220, alignment: .leading).lineLimit(1)
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.primary.opacity(0.08))
                                            Capsule().fill(Color.teal.opacity(0.55)).frame(width: geo.size.width * CGFloat(g.responseRate) / 100)
                                            Capsule().fill(Color.indigo).frame(width: geo.size.width * CGFloat(g.interviewRate) / 100)
                                        }
                                    }
                                    .frame(height: 10)
                                    Text("\(g.interviewRate)%").font(.sCallout.bold()).monospacedDigit().frame(width: 46, alignment: .trailing)
                                    Text("of \(g.applied)").font(.sCaption).foregroundStyle(.secondary).frame(width: 50, alignment: .leading)
                                }
                                .font(.sCallout)
                                .help("\(g.applied) applied · \(g.responses) heard back · \(g.interviews) interview\(g.interviews == 1 ? "" : "s") or offer\(g.interviews == 1 ? "" : "s")")
                            }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                    }
                    HStack(spacing: 14) {
                        Label("Interviews", systemImage: "circle.fill").foregroundStyle(.indigo)
                        Label("Heard back", systemImage: "circle.fill").foregroundStyle(.teal)
                    }
                    .font(.sCaption)
                }
            }
            .padding(24)
        }
        .frame(width: 720, height: 660)
        .background { AppBackdrop() }
    }

    private func tile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 24 * TextScale.factor, weight: .bold, design: .rounded)).foregroundStyle(color)
            Text(label).font(.sCaption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
    }
}
