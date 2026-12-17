import SwiftUI
import ScoutCore

/// One place to start the day: progress, energy, anything urgent, today's plan and the best new jobs.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let jobs = model.results.filter { !model.isHidden($0) }
        let plan = model.todaysPlan(jobs)
        let fresh = jobs.filter { $0.isNew && !model.isApplied($0) }
        let best = bestJobs(fresh, limit: 3, score: { model.pickScore($0) })
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                quickActions(freshCount: fresh.count)
                EnergyCheckIn().padding(14).glassCard()
                urgent
                TodayAchievementCard(badges: model.achievements).padding(14).glassCard()
                planCard(plan)
                if !best.isEmpty { newJobs(best, total: fresh.count) }
                searchCard
            }
            .padding(20)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: greeting and progress

    private var header: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        let hello = hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
        let name = (model.settings.myDetails["name"] ?? "").split(separator: " ").first.map(String.init) ?? ""
        let goal = model.settings.dailyGoal, done = model.stats.today
        return HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(name.isEmpty ? hello : "\(hello), \(name)").font(.sLargeTitle.bold())
                Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.sCallout).foregroundStyle(.secondary)
                Text(goal > 0 ? (done >= goal ? "Today's goal is done. Anything more is a bonus 🎉" : "\(done) of \(goal) applications today")
                              : "\(done) application\(done == 1 ? "" : "s") today")
                    .font(.sTitle3).padding(.top, 4)
            }
            Spacer()
            if goal > 0 {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.12), lineWidth: 10)
                    Circle().trim(from: 0, to: min(1, Double(done) / Double(goal)))
                        .stroke(done >= goal ? Color.green : Color.orange, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(done)/\(goal)").font(.system(size: 20 * TextScale.factor, weight: .bold, design: .rounded))
                        Text("today").font(.sCaption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 92, height: 92)
                .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.73), value: done)
            }
            VStack(spacing: 8) {
                StatTile(value: model.stats.week, label: "this week", color: .teal)
                StatTile(value: model.stats.streak, label: "day streak", color: .orange)
            }
        }
        .padding(20)
        .modernPanel(tint: .teal)

    }

    private func quickActions(freshCount: Int) -> some View {
        let earned = model.achievements.filter { $0.unlocked != nil }.count
        return HStack(spacing: 12) {
            DashboardTile(title: "Discover", detail: "\(freshCount) new jobs", icon: "sparkle.magnifyingglass", tint: .blue) {
                model.page = .jobs
            }
            DashboardTile(title: "Shortlist", detail: "\(model.state.savedJobs.count) saved", icon: "bookmark.fill", tint: .teal) {
                model.page = .saved
            }
            DashboardTile(title: "Scam check", detail: "Check an offer", icon: "checkmark.shield.fill", tint: .indigo) {
                model.page = .check
            }
            DashboardTile(title: "Trophy room", detail: "\(earned) earned", icon: "trophy.fill", tint: .orange) {
                model.page = .achievements
            }
        }
    }

    // MARK: anything with a time on it

    @ViewBuilder private var urgent: some View {
        let interviews = model.upcomingInterviews.filter { ($0.interviewAt ?? .distantFuture) < Date().addingTimeInterval(3 * 86400) }
        let offers = model.offers.filter { $0.offerDeadline != nil }
        let follow = model.followUps
        let saved = model.staleSaved
        let closing = model.results.filter { j in
            guard let d = daysUntilClose(j) else { return false }
            return d >= 0 && d <= 3 && !model.isApplied(j) && !model.isHidden(j)
        }.sorted { ($0.closes ?? .distantFuture) < ($1.closes ?? .distantFuture) }
        if !interviews.isEmpty || !offers.isEmpty || !follow.isEmpty || !saved.isEmpty || !closing.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Coming up", systemImage: "bell.badge").font(.sTitle3.bold())
                ForEach(interviews, id: \.job.id) { t in
                    row(icon: "person.wave.2.fill", color: .indigo,
                        title: "Interview with \(t.job.company)",
                        detail: (t.interviewAt.map { $0.formatted(.dateTime.weekday(.wide).hour().minute()) + " · " + $0.formatted(.relative(presentation: .named)) } ?? "")) {
                        if !t.interviewLink.isEmpty, URL(string: t.interviewLink)?.scheme?.hasPrefix("http") == true {
                            Button { model.open(t.interviewLink) } label: { Label("Join", systemImage: "video") }
                        }
                        Button { model.page = .applied } label: { Label("Prepare", systemImage: "list.bullet.clipboard") }
                    }
                }
                ForEach(offers, id: \.job.id) { t in
                    row(icon: "gift.fill", color: .green, title: "Offer from \(t.job.company)",
                        detail: "Answer by " + (t.offerDeadline?.formatted(.dateTime.weekday(.wide).month().day()) ?? "")) {
                        Button { model.page = .applied; model.showOffers = true } label: { Label("Compare offers", systemImage: "rectangle.split.3x1") }
                    }
                }
                if !closing.isEmpty {
                    row(icon: "hourglass.bottomhalf.filled", color: .orange,
                        title: "\(closing.count) job\(closing.count == 1 ? " closes" : "s close") in the next 3 days",
                        detail: closing.prefix(3).map { "\($0.title) at \($0.company)" }.joined(separator: " · ")) {
                        Button { var x = model.settings; x.sortBy = "closing"; model.settings = x; model.page = .jobs } label: { Label("Show them", systemImage: "arrow.right") }
                    }
                }
                if !saved.isEmpty {
                    row(icon: "bookmark.fill", color: .teal,
                        title: "\(saved.count) saved job\(saved.count == 1 ? "" : "s") from 4+ days ago: apply before \(saved.count == 1 ? "it closes" : "they close")",
                        detail: saved.prefix(3).map { $0.job.company }.joined(separator: ", ") + (saved.count > 3 ? " and more" : "")) {
                        Button { model.page = .saved } label: { Label("Show them", systemImage: "arrow.right") }
                    }
                }
                if !follow.isEmpty {
                    row(icon: "arrow.turn.up.right", color: .orange,
                        title: "\(follow.count) application\(follow.count == 1 ? " is" : "s are") ready for a follow-up",
                        detail: follow.prefix(3).map(\.job.company).joined(separator: ", ") + (follow.count > 3 ? " and more" : "")) {
                        Button { model.page = .applied } label: { Label("Show them", systemImage: "arrow.right") }
                    }
                }
            }
            .padding(16).glassCard()
        }
    }

    private func row<Actions: View>(icon: String, color: Color, title: String, detail: String, @ViewBuilder actions: () -> Actions) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.sTitle3).foregroundStyle(color).frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.sHeadline)
                if !detail.isEmpty { Text(detail).font(.sCallout).foregroundStyle(.secondary) }
            }
            Spacer()
            actions()
        }
    }

    // MARK: today's plan

    private func planCard(_ plan: (jobs: [Job], tired: Bool)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Today's plan", systemImage: plan.tired ? "bolt.fill" : "sparkles").font(.sTitle3.bold()).foregroundStyle(.orange)
                Spacer()
                if !plan.jobs.isEmpty {
                    Button { model.planRequest = plan.jobs; model.page = .jobs } label: {
                        Label("Start today's \(plan.jobs.count)", systemImage: "play.fill").font(.sHeadline)
                    }
                    .buttonStyle(.borderedProminent).tint(.yellow).foregroundStyle(.black).controlSize(.large)
                }
            }
            if plan.jobs.isEmpty {
                Text(model.results.isEmpty ? "Search for jobs to get your plan for today."
                     : model.settings.dailyGoal > 0 && model.stats.today >= model.settings.dailyGoal ? "You've done today's goal. Rest counts too."
                     : "No jobs left to plan from. A fresh search may turn up more.")
                    .foregroundStyle(.secondary)
            } else {
                Text(plan.tired ? "A low-energy day, so these are all quick applications." : "Your best matches, one at a time in Apply mode.")
                    .font(.sCallout).foregroundStyle(.secondary)
                ForEach(plan.jobs) { j in
                    HStack(spacing: 10) {
                        CompanyBadge(name: j.company, size: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(j.title).font(.sBody.weight(.medium)).lineLimit(1)
                            Text(j.company + (j.pay.isEmpty ? "" : " · " + payText(j, model.settings.payDisplay))).font(.sCaption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        let e = effortOf(j)
                        Label(e.label, systemImage: e.icon).font(.sCaption).foregroundStyle(e.level == 1 ? .green : e.level == 3 ? .orange : .secondary)
                        if let m = model.match(j) { Text("\(m.percent)%").font(.sCaption.bold()).foregroundStyle(m.percent >= 75 ? .green : .teal) }
                    }
                }
            }
        }
        .padding(16).modernPanel(tint: .orange)
    }

    // MARK: best new jobs

    private func newJobs(_ best: [Job], total: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("New since your last search", systemImage: "sparkle").font(.sTitle3.bold())
                Text("\(total)").font(.sHeadline).foregroundStyle(.secondary)
                Spacer()
                Button { var x = model.settings; x.viewOnlyNew = true; model.settings = x; model.page = .jobs } label: { Label("See all new jobs", systemImage: "arrow.right") }
            }
            HStack(alignment: .top, spacing: 12) {
                ForEach(best) { j in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) { CompanyBadge(name: j.company, size: 24); Text(j.company).font(.sCallout.weight(.medium)).lineLimit(1) }
                        Text(j.title).font(.sHeadline).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        if !j.pay.isEmpty { Text(payText(j, model.settings.payDisplay)).font(.sCaption.bold()).foregroundStyle(.green) }
                        Spacer(minLength: 0)
                        HStack(spacing: 6) {
                            Button { model.apply(j) } label: { Label("Apply", systemImage: "arrow.up.right.square.fill").font(.sHeadline) }
                                .buttonStyle(.borderedProminent).controlSize(.large)
                            Button { model.applyInExternalBrowser(j) } label: { Image(systemName: "arrow.up.right.square") }
                                .help("Open in external browser").accessibilityLabel("Open in external browser")
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(16).glassCard()
    }

    // MARK: searching

    private var searchCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.sTitle3).foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.searching ? "Searching now…" : "Last search " + (model.state.lastScan.map { $0.formatted(.relative(presentation: .named)) } ?? "never"))
                    .font(.sHeadline)
                Text("\(model.results.count) jobs in your list").font(.sCallout).foregroundStyle(.secondary)
            }
            Spacer()
            Button { model.page = .jobs; if !model.searching { model.search() } } label: { Label("Search now", systemImage: "arrow.clockwise") }
                .buttonStyle(.bordered).controlSize(.large).disabled(model.searching)
        }
        .padding(16).glassCard()
    }
}
