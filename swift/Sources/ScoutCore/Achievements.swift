import Foundation

// MARK: - Achievements
//
// Badges in tiered families (searching, applying, streaks, job types, interviews, pay, timing…).
// Progress comes from your Applied list, your searches and a few lifetime counters in state.json.
// The first 17 keep their original ids, so badges earned in earlier versions stay earned.

public struct Achievement: Identifiable, Sendable, Equatable {
    public let id: String, icon: String, name: String, desc: String
    public let goal: Int, have: Int
    public let unlocked: Date?
    /// Family the badge belongs to ("Searching", "Applying"…), and its tier within it (1 = easiest).
    public let group: String
    public let tier: Int
    public init(id: String, icon: String, name: String, desc: String, goal: Int, have: Int, unlocked: Date?, group: String = "", tier: Int = 1) {
        self.id = id; self.icon = icon; self.name = name; self.desc = desc; self.goal = goal; self.have = have
        self.unlocked = unlocked; self.group = group; self.tier = tier
    }
}

/// Lifetime counters kept in `AppState.counters`.
public enum Counter {
    public static let jobsFound = "jobsFound", newJobs = "newJobs", autoAdded = "autoAdded", catalogAdded = "catalogAdded", catalogRetired = "catalogRetired"
    public static let myAdded = "myAdded", hidden = "hidden", trusted = "trusted", exports = "exports", stopped = "stopped"
    public static let bigSearch = "bigSearch", resume = "resume", scamsAvoided = "scamsAvoided", fastSearch = "fastSearch"
    public static let saved = "saved", favorited = "favorited", searchDays = "searchDays", lastSearchDay = "lastSearchDay"
    public static let reported = "reported"
    public static let searchSnapshots = "searchSnapshots", searchExports = "searchExports", comparisonExports = "comparisonExports"
    public static let quickArchiveReviews = "quickArchiveReviews"
    public static let sitesOpened = "sitesOpened", discovered = "discovered", boardsFound = "boardsFound"
    public static let earlySearch = "earlySearch", lateSearch = "lateSearch", weekendSearch = "weekendSearch"
    public static let coverNotes = "coverNotes", thankYous = "thankYous", prepOpened = "prepOpened", applyModeRuns = "applyModeRuns"
    public static let jobChecks = "jobChecks", scamsCaught = "scamsCaught"
}

public struct Stats: Sendable, Equatable {
    public init() {}
    public var today = 0, week = 0, total = 0, streak = 0, bestDay = 0, searches = 0, types = 0, interviews = 0, topRated = 0
    public var longestStreak = 0, activeDays = 0, bigWeeks = 0, offers = 0, rejections = 0, perfect = 0, companies = 0
    public var notes = 0, early = 0, late = 0, weekend = 0, quick = 0, direct = 0, board = 0, stateOnly = 0, noDegree = 0
    public var callCenter = 0, bestWeek = 0, months = 0, lowCompetition = 0, favApplied = 0, systems = 0, weekStreak = 0, chatApplied = 0, dataApplied = 0, goalDays = 0, goalStreak = 0
    public var applicationsByMode: [WorkMode: Int] = [:]
    public var activeWeeks = 0, steadyWeeks = 0
    public var organizedDays = 0, employersFollowedUp = 0
    public var recentApplications = 0, documentedInterviews = 0
    public var earlySubmissions = 0, interviewNotes = 0
    public var documentedFollowUps = 0, scheduledInterviews = 0
    public var followUps = 0, weekdays = 0, comebacks = 0
    public var perType: [String: Int] = [:]
    public var payAtLeast: [Int: Int] = [:]
    public var counters: [String: Int] = [:]
}

public func computeStats(_ st: AppState, now: Date = Date()) -> Stats {
    var s = Stats(); s.searches = max(0, st.searches - st.achievementsSearchBase); s.counters = st.counters
    let since = st.achievementsSince ?? .distantPast
    let cal = Calendar.current
    let today = cal.startOfDay(for: now)
    let monday = cal.date(byAdding: .day, value: -((cal.component(.weekday, from: today) + 5) % 7), to: today) ?? today
    var perDay: [Date: Int] = [:], perWeek: [Date: Int] = [:], months = Set<Date>(), companies = Set<String>(), systemsSeen = Set<String>()
    var weekdaySet = Set<Int>()
    var notedDays = Set<Date>(), followedCompanies = Set<String>()
    let favorites = Set(st.favoriteCompanies)
    for t in st.tracker.values where t.applied >= since {
        let j = t.job
        s.total += 1
        s.applicationsByMode[j.workMode, default: 0] += 1
        let day = cal.startOfDay(for: t.applied)
        perDay[day, default: 0] += 1
        if t.applied >= today { s.today += 1 }
        if t.applied >= monday { s.week += 1 }
        if !j.category.isEmpty { s.perType[j.category, default: 0] += 1 }
        let company = j.company.trimmed.lowercased()
        if t.followedUp {
            s.followUps += 1
            if !company.isEmpty { followedCompanies.insert(company) }
        }
        if j.category == Cat.callCenter || j.category == Cat.service || j.category == Cat.chat { s.callCenter += 1 }
        switch t.status {
        case "Interview": s.interviews += 1
        case "Offer": s.interviews += 1; s.offers += 1
        case "Rejected": s.rejections += 1
        default: break
        }
        if j.stars >= 5 { s.topRated += 1 }
        if j.stars >= 6 { s.perfect += 1 }
        if !company.isEmpty { companies.insert(company) }
        if t.interviewAt != nil { s.scheduledInterviews += 1 }
        if !t.notes.trimmed.isEmpty {
            notedDays.insert(day)
            s.notes += 1
            if t.interviewAt != nil {
                s.interviewNotes += 1
                if t.followedUp { s.documentedInterviews += 1 }
            }
            if t.followedUp { s.documentedFollowUps += 1 }
        }
        let h = cal.component(.hour, from: t.applied)
        if h < 8 { s.early += 1 }
        if h >= 22 { s.late += 1 }
        if let seen = j.firstSeen ?? j.posted, (0..<86400).contains(t.applied.timeIntervalSince(seen)) { s.quick += 1 }
        if let posted = j.posted, (0...48 * 3600).contains(t.applied.timeIntervalSince(posted)) {
            s.recentApplications += 1
        }
        if let deadline = j.closes, deadline.timeIntervalSince(t.applied) >= 48 * 3600 { s.earlySubmissions += 1 }
        if readers[j.source] != nil { s.direct += 1 } else if !j.source.isEmpty { s.board += 1 }
        if j.scope != "US-wide" && !j.scope.isEmpty { s.stateOnly += 1 }
        if j.degree == "No degree required" { s.noDegree += 1 }
        for p in [15, 18, 20, 25, 30, 40, 50] where j.payHourly >= Double(p) { s.payAtLeast[p, default: 0] += 1 }
        if competition(j, now: t.applied).level == "Low" { s.lowCompetition += 1 }
        if !favorites.isEmpty && favorites.contains(company) { s.favApplied += 1 }
        if j.category == Cat.chat { s.chatApplied += 1 }
        if j.category == Cat.data { s.dataApplied += 1 }
        let sys = j.applyVia.isEmpty ? j.source : j.applyVia
        if !sys.isEmpty { systemsSeen.insert(sys) }
    }
    s.types = s.perType.count
    // Calculate calendar boundaries once per active day, with Monday as
    // week start throughout the dashboard and achievement history.
    var daysByWeek: [Date: Int] = [:]
    for (day, count) in perDay {
        let weekday = cal.component(.weekday, from: day)
        weekdaySet.insert(weekday)
        if cal.isDateInWeekend(day) { s.weekend += count }
        if let month = cal.dateInterval(of: .month, for: day)?.start { months.insert(month) }
        if let start = cal.date(byAdding: .day, value: -((weekday + 5) % 7), to: day) {
            perWeek[start, default: 0] += count
            daysByWeek[start, default: 0] += 1
        }
    }
    s.activeWeeks = perWeek.count
    s.steadyWeeks = daysByWeek.values.filter { $0 >= 2 }.count
    s.weekdays = weekdaySet.count
    s.systems = systemsSeen.count
    // Longest run of weeks in a row with at least one application.
    var wrun = 0, wprev: Date?
    for w in perWeek.keys.sorted() {
        if let p = wprev, let next = cal.date(byAdding: .weekOfYear, value: 1, to: p), cal.isDate(next, inSameDayAs: w) { wrun += 1 } else { wrun = 1 }
        s.weekStreak = max(s.weekStreak, wrun); wprev = w
    }
    s.organizedDays = notedDays.count
    s.employersFollowedUp = followedCompanies.count
    s.companies = companies.count
    s.months = months.count
    s.activeDays = perDay.count
    // Coming back to applying after a week or more off.
    let days = perDay.keys.sorted()
    for (a, b) in zip(days, days.dropFirst()) where (cal.dateComponents([.day], from: a, to: b).day ?? 0) >= 7 { s.comebacks += 1 }
    s.bestDay = perDay.values.max() ?? 0
    // Days you met your daily goal, and the longest run of them.
    let goal = max(st.settings.dailyGoal, 1)
    let goalDates = st.settings.dailyGoal > 0 ? days.filter { (perDay[$0] ?? 0) >= goal } : []
    s.goalDays = st.settings.dailyGoal > 0 ? goalDates.count : 0
    var grun = 0, gprev: Date?
    for d in goalDates where st.settings.dailyGoal > 0 {
        if let p = gprev, let next = cal.date(byAdding: .day, value: 1, to: p), cal.isDate(next, inSameDayAs: d) { grun += 1 } else { grun = 1 }
        s.goalStreak = max(s.goalStreak, grun); gprev = d
    }
    s.bestWeek = perWeek.values.max() ?? 0
    s.bigWeeks = perWeek.values.filter { $0 >= 5 }.count
    // Current streak (today or yesterday counts as still going) and longest streak ever.
    var day = today
    if perDay[day] == nil { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
    while perDay[day] != nil { s.streak += 1; guard let d = cal.date(byAdding: .day, value: -1, to: day) else { break }; day = d }
    var run = 0, prev: Date?
    for d in days {
        if let p = prev, let next = cal.date(byAdding: .day, value: 1, to: p), cal.isDate(next, inSameDayAs: d) { run += 1 } else { run = 1 }
        s.longestStreak = max(s.longestStreak, run); prev = d
    }
    return s
}

private struct Def {
    let id: String, icon: String, name: String, desc: String, goal: Int, group: String, tier: Int
    let have: @Sendable (Stats) -> Int
}

/// Builds one family: a badge per goal, named from `names` (or "<base> <roman numeral>").
private func family(_ key: String, _ group: String, _ icon: String, _ goals: [Int], names: [String] = [], base: String = "",
                    _ desc: @escaping (Int) -> String, _ have: @escaping @Sendable (Stats) -> Int) -> [Def] {
    goals.enumerated().map { i, originalGoal in
        // IDs remain tied to the original goal so earned badges survive rebalancing.
        let easier = ["found", "newjobs", "companies", "nodegree", "direct", "board",
                      "contact", "notes", "toprated", "perfect", "sites", "saved",
                      "favapplied", "lowcomp", "checks", "followups", "covernotes",
                      "prep", "thanks", "applymode"].contains(key)
                     || key.hasPrefix("type-") || key.hasPrefix("pay")
        let g = easier ? max(1, (originalGoal + 2) / 3) : originalGoal
        let name = i < names.count ? names[i] : "\(base) \(roman(i + 1))"
        return Def(id: "\(key)-\(originalGoal)", icon: icon, name: name, desc: desc(g), goal: g, group: group, tier: i + 1, have: have)
    }
}

private func roman(_ n: Int) -> String {
    let v = [(10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]
    var n = n, out = ""
    for (k, s) in v { while n >= k { out += s; n -= k } }
    return out
}

private func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String { n == 1 ? "1 \(one)" : "\(n) \(many ?? one + "s")" }

/// Short names and symbols for each job type's badges.
private let typeBadges: [(cat: String, short: String, icon: String)] = [
    (Cat.data, "Data Entry", "keyboard"), (Cat.service, "Customer Service", "person.2"), (Cat.callCenter, "Call Center", "headphones"), (Cat.chat, "Chat Support", "bubble.left.and.bubble.right"),
    (Cat.health, "Healthcare Admin", "cross.case"), (Cat.insClaim, "Claims", "doc.text.magnifyingglass"), (Cat.it, "IT Support", "desktopcomputer"),
    (Cat.sales, "Sales", "chart.line.uptrend.xyaxis"), (Cat.accounting, "Bookkeeping", "dollarsign.circle"), (Cat.finance, "Banking", "building.columns"),
    (Cat.hr, "HR", "person.crop.rectangle.stack"), (Cat.marketing, "Marketing", "megaphone"), (Cat.writing, "Writing", "pencil.line"),
    (Cat.design, "Design", "paintpalette"), (Cat.project, "Coordination", "list.bullet.clipboard"), (Cat.education, "Education", "graduationcap"),
    (Cat.translation, "Translation", "character.bubble"), (Cat.legal, "Legal", "scale.3d"), (Cat.logistics, "Logistics", "shippingbox"),
    (Cat.ai, "AI Training", "cpu"), (Cat.tech, "Tech", "chevron.left.forwardslash.chevron.right"), (Cat.clinical, "Clinical", "stethoscope"),
    (Cat.realEstate, "Real Estate", "house"),
]
private let typeTierNames = ["Rookie", "Regular", "Pro", "Expert", "Master", "Legend"]

private let allDefs: [Def] = {
    var d: [Def] = []
    // The original 17 (ids kept so they stay unlocked).
    func orig(_ id: String, _ icon: String, _ name: String, _ desc: String, _ goal: Int, _ group: String, _ tier: Int, _ have: @escaping @Sendable (Stats) -> Int) {
        d.append(Def(id: id, icon: icon, name: name, desc: desc, goal: goal, group: group, tier: tier, have: have))
    }
    orig("search1", "magnifyingglass", "First Scout", "Run your first search", 1, "Searching", 1, { $0.searches })
    orig("search10", "safari", "Regular Scout", "Run 5 searches", 5, "Searching", 3, { $0.searches })
    orig("search50", "antenna.radiowaves.left.and.right", "Dedicated Scout", "Run 15 searches", 15, "Searching", 5, { $0.searches })
    orig("search100", "mountain.2", "Master Scout", "Run 30 searches", 30, "Searching", 6, { $0.searches })
    orig("app1", "paperplane", "Shot Taken", "Apply to your first job", 1, "Applying", 1, { $0.total })
    orig("app5", "hand.raised", "High Five", "Apply to 5 jobs", 5, "Applying", 3, { $0.total })
    orig("app10", "10.circle", "Ten Down", "Apply to 10 jobs", 10, "Applying", 4, { $0.total })
    orig("app25", "target", "Quarter Century", "Apply to 25 jobs", 25, "Applying", 7, { $0.total })
    orig("app50", "medal", "Half Hundred", "Apply to 50 jobs", 50, "Applying", 10, { $0.total })
    orig("app100", "trophy", "Century Club", "Apply to 100 jobs", 100, "Applying", 13, { $0.total })
    orig("day5", "bolt", "Power Hour", "Apply to 5 jobs in one day", 5, "Big days", 3, { $0.bestDay })
    orig("day10", "flame", "On Fire", "Apply to 10 jobs in one day", 10, "Big days", 5, { $0.bestDay })
    orig("streak3", "calendar", "On a Roll", "Apply on 3 days in a row", 3, "Streaks", 2, { max($0.streak, $0.longestStreak) })
    orig("streak7", "calendar.badge.checkmark", "Week Warrior", "Apply on 7 days in a row", 7, "Streaks", 4, { max($0.streak, $0.longestStreak) })
    orig("types3", "rainbow", "Explorer", "Apply in 3 different job types", 3, "Job types", 2, { $0.types })
    orig("star5", "star", "Aim High", "Apply to a job rated 5 stars or more", 1, "Top jobs", 1, { $0.topRated })
    orig("interview1", "mic", "Got the Call", "Mark an application as Interview", 1, "Interviews & offers", 1, { $0.interviews })

    // Searching
    d += family("searches", "Searching", "magnifyingglass.circle", [5, 25, 75, 150, 200, 250, 365, 500, 750, 1000],
                names: ["Warming Up", "Getting Serious", "Seasoned Scout", "Trailblazer", "Pathfinder", "Hawk Eye", "Year of Scouting", "Search Machine", "Relentless", "Thousand Searches"],
                { "Run \($0) searches" }, { $0.searches })
    d += family("found", "Searching", "sparkle.magnifyingglass", [10, 50, 100, 250, 500, 1000, 2500, 5000, 10000, 25000],
                base: "Job Hunter", { "Find \($0) matching jobs across all searches" }, { $0.counters[Counter.jobsFound] ?? 0 })
    d += family("newjobs", "Searching", "sparkles", [5, 25, 100, 250, 500, 1000, 2500, 5000],
                base: "First Look", { "See \($0) brand-new jobs" }, { $0.counters[Counter.newJobs] ?? 0 })
    d += family("bigsearch", "Searching", "square.stack.3d.up", [1, 5, 25, 50],
                names: ["Jackpot", "Rich Vein", "Gold Mine", "Mother Lode"], { "Get 100+ jobs in one search \(plural($0, "time"))" }, { $0.counters[Counter.bigSearch] ?? 0 })
    d += family("fast", "Searching", "hare", [1, 10, 50],
                names: ["Quick Draw", "Speed Run", "Lightning Scout"], { "Finish a full search in under 2 minutes \(plural($0, "time"))" }, { $0.counters[Counter.fastSearch] ?? 0 })
    d += family("scams", "Staying safe", "shield.lefthalf.filled", [1, 10, 50, 100, 250, 500, 1000, 2500],
                names: ["Scam Spotter", "Scam Dodger", "Shield Up", "Fraud Fighter", "Watchdog", "Guardian", "Fortress", "Safety Veteran"],
                { "Have \($0) likely scams filtered out for you" }, { $0.counters[Counter.scamsAvoided] ?? 0 })
    d += family("reported", "Staying safe", "exclamationmark.shield", [1, 5, 10], names: ["Whistleblower", "Scam Buster", "Neighborhood Watch"],
                { "Report \(plural($0, "scam"))" }, { $0.counters[Counter.reported] ?? 0 })
    d += family("trust", "Staying safe", "checkmark.shield", [1, 5, 10], names: ["Second Opinion", "Fact Checker", "Fair Judge"],
                { "Mark \(plural($0, "company", "companies")) as Reviewed after checking" }, { $0.counters[Counter.trusted] ?? 0 })

    // Applying
    d += family("apps", "Applying", "paperplane.circle", [3, 15, 20, 30, 40, 60, 75, 125, 150, 200, 250, 300, 400, 500, 750, 1000],
                names: ["Hat Trick", "Fifteen Strong", "Twenty Deep", "Thirty Thrown", "Forty Flying", "Sixty Sent", "Diamond Jubilee", "Unstoppable", "Sesquicentennial",
                        "Double Century", "Quarter Thousand", "Spartan", "Four Hundred Club", "Five Hundred Club", "Marathoner", "The Thousand"],
                { "Apply to \($0) jobs" }, { $0.total })
    d += family("companies", "Applying", "building.2", [3, 5, 10, 25, 50, 100, 200, 300],
                base: "Networker", { "Apply at \($0) different companies" }, { $0.companies })
    d += family("months", "Applying", "calendar.circle", [2, 3, 6, 9, 12],
                names: ["Two Months In", "Quarter Strong", "Half-Year Hustle", "Nine Lives", "All Year Long"], { "Apply in \($0) different months" }, { $0.months })
    d += family("nodegree", "Applying", "graduationcap.circle", [1, 10, 25, 50, 100],
                base: "Skills First", { "Apply to \(plural($0, "job")) that don't require a degree" }, { $0.noDegree })
    d += family("direct", "Applying", "arrow.right.circle", [1, 10, 25, 50, 100, 250],
                base: "Straight to the Source", { "Apply to \(plural($0, "job")) on an employer's own hiring site" }, { $0.direct })
    d += family("board", "Applying", "list.bullet.rectangle", [1, 10, 25, 50, 100],
                base: "Board Explorer", { "Apply to \(plural($0, "job")) found on job boards" }, { $0.board })
    d += family("local", "Applying", "mappin.circle", [1, 5, 10, 25],
                names: ["Home Field", "Local Hero", "State Pride", "Hometown Legend"], { "Apply to \(plural($0, "job")) open only to a few states, including yours" }, { $0.stateOnly })
    d += family("contact", "Applying", "phone.bubble", [1, 5, 10, 25, 50, 100, 250],
                base: "Voice of the Customer", { "Apply to \(plural($0, "customer service or call center job")) " }, { $0.callCenter })
    d += family("notes", "Applying", "note.text", [1, 5, 10, 25, 50, 100],
                names: ["Note Taker", "Organized", "Record Keeper", "Archivist", "Historian", "Librarian"], { "Write notes on \(plural($0, "application"))" }, { $0.notes })

    // Big days and weeks
    d += family("bestday", "Big days", "bolt.circle", [2, 3, 7, 15, 20, 25, 30],
                names: ["Double Up", "Triple Play", "Lucky Seven", "Blitz", "Twenty Rush", "Overdrive", "Supernova"], { "Apply to \($0) jobs in one day" }, { $0.bestDay })
    d += family("bestweek", "Big days", "calendar.day.timeline.left", [5, 10, 20, 30, 50, 75],
                names: ["Solid Week", "Big Week", "Huge Week", "Monster Week", "Legendary Week", "Week of the Century"], { "Apply to \($0) jobs in one week" }, { $0.bestWeek })
    d += family("bigweeks", "Big days", "chart.bar", [1, 2, 4, 8, 12, 26, 52],
                base: "Consistent", { "Have \(plural($0, "week")) with 5 or more applications" }, { $0.bigWeeks })
    d += family("active", "Big days", "sun.max", [1, 5, 10, 20, 30, 50, 75, 100, 150, 200, 365],
                base: "Showing Up", { "Apply on \(plural($0, "different day"))" }, { $0.activeDays })

    // Streaks
    d += family("streak", "Streaks", "flame.circle", [2, 5, 10, 14, 21, 30, 45, 60, 90, 100, 180, 365],
                names: ["Back-to-Back", "High Five Days", "Ten-Day Run", "Fortnight", "Three Weeks Strong", "Month of Momentum", "Forty-Five", "Two-Month Grind",
                        "Ninety Days", "Hundred-Day Hero", "Half-Year Streak", "Every Single Day"],
                { "Apply on \($0) days in a row" }, { max($0.streak, $0.longestStreak) })

    // Timing
    d += family("early", "Timing", "sunrise", [1, 10, 25, 50], names: ["Early Bird", "Dawn Patrol", "Sunrise Squad", "Up Before Everyone"], { "Apply before 8 a.m. \(plural($0, "time"))" }, { $0.early })
    d += family("late", "Timing", "moon.stars", [1, 10, 25, 50], names: ["Night Owl", "Midnight Oil", "After Hours", "Nocturnal"], { "Apply after 10 p.m. \(plural($0, "time"))" }, { $0.late })
    d += family("weekend", "Timing", "beach.umbrella", [1, 10, 25, 50, 100], base: "Weekend Warrior", { "Apply on a weekend \(plural($0, "time"))" }, { $0.weekend })
    d += family("quick", "Timing", "stopwatch", [1, 5, 10, 25, 50, 100, 250],
                names: ["Quick Draw Apply", "First in Line", "Fast Mover", "Early Applicant", "Speed Demon", "Always First", "Front of the Line"],
                { "Apply within a day of a job appearing, \(plural($0, "time"))" }, { $0.quick })

    // Job types
    d += family("types", "Job types", "rainbow", [2, 4, 5, 6, 8, 10, 12, 15, 20],
                names: ["Two Paths", "Open Mind", "Versatile", "Jack of All Trades", "Renaissance", "Multi-Talented", "Wide Net", "Everything Everywhere", "Completionist"],
                { "Apply in \($0) different job types" }, { $0.types })
    for t in typeBadges {
        let key = "type-" + slug(t.short)
        let cat = t.cat
        d += family(key, "Job types", t.icon, [1, 5, 10, 25, 50, 100], names: typeTierNames.map { "\(t.short) \($0)" },
                    { "Apply to \(plural($0, "job")) in \(cat)" }, { $0.perType[cat] ?? 0 })
    }

    // Pay
    for p in [15, 18, 20, 25, 30, 40, 50] {
        d += family("pay\(p)", "Pay", "dollarsign.circle", [1, 5, 10, 25],
                    names: ["$\(p)/hr Club", "$\(p)/hr Regular", "$\(p)/hr Pro", "$\(p)/hr Veteran"], { "Apply to \(plural($0, "job")) paying $\(p)/hr or more" }, { $0.payAtLeast[p] ?? 0 })
    }

    // Top jobs
    d += family("toprated", "Top jobs", "star.circle", [5, 10, 25, 50, 100, 250], base: "High Standards", { "Apply to \($0) jobs rated 5 stars or more" }, { $0.topRated })
    d += family("perfect", "Top jobs", "star.square", [1, 5, 10, 25, 50], names: ["Perfect Six", "Six Pack", "Star Collector", "Constellation", "Galaxy"],
                { "Apply to \(plural($0, "job")) with a perfect 6 stars" }, { $0.perfect })

    // Interviews and offers
    d += family("interviews", "Interviews & offers", "person.wave.2", [2, 3, 5, 10, 15, 20, 30, 50],
                names: ["Callback", "Hat Trick Interviews", "In Demand", "Talk of the Town", "Interview Pro", "Smooth Talker", "Hot Ticket", "Everybody Wants You"],
                { "Get \($0) interviews" }, { $0.interviews })
    d += family("offers", "Interviews & offers", "gift", [1, 2, 3, 5], names: ["You're Hired!", "Options", "Bidding War", "Pick of the Litter"],
                { "Get \(plural($0, "offer"))" }, { $0.offers })
    d += family("resilience", "Interviews & offers", "arrow.uturn.up", [1, 5, 10, 25, 50, 100],
                names: ["Shake It Off", "Thick Skin", "Bounce Back", "Unshakeable", "Iron Will", "Never Give Up"], { "Keep going after \(plural($0, "rejection"))" }, { $0.rejections })

    // Searching habits
    d += family("searchdays", "Searching", "calendar.badge.clock", [3, 7, 14, 30, 60, 100, 200, 365],
                names: ["Three Days In", "Week of Searching", "Two-Week Habit", "Monthly Regular", "Two-Month Habit", "Hundred Days", "Two Hundred Days", "Every Day for a Year"],
                { "Search on \($0) different days" }, { $0.counters[Counter.searchDays] ?? 0 })
    d += family("earlysearch", "Timing", "sun.horizon", [1, 10, 50], names: ["Morning Scout", "Coffee and Jobs", "Sunrise Searcher"], { "Search before 8 a.m. \(plural($0, "time"))" }, { $0.counters[Counter.earlySearch] ?? 0 })
    d += family("latesearch", "Timing", "moon.zzz", [1, 10, 50], names: ["Late-Night Scout", "Night Shift", "Moonlight Searcher"], { "Search after 10 p.m. \(plural($0, "time"))" }, { $0.counters[Counter.lateSearch] ?? 0 })
    d += family("weekendsearch", "Timing", "sofa", [1, 10, 25], names: ["Weekend Scout", "Saturday Hustle", "Seven-Day Searcher"], { "Search on a weekend \(plural($0, "time"))" }, { $0.counters[Counter.weekendSearch] ?? 0 })
    // Daily goal
    d += family("goaldays", "Streaks", "target", [1, 5, 10, 30, 60, 100], names: ["Goal Getter", "Five Good Days", "Ten Out of Ten", "Month of Wins", "Unstoppable Goals", "Hundred-Goal Hero"],
                { "Meet your daily application goal on \(plural($0, "day"))" }, { $0.goalDays })
    d += family("goalstreak", "Streaks", "flag.checkered", [3, 7, 14, 30], names: ["Three in a Row", "Perfect Week", "Two Perfect Weeks", "Perfect Month"],
                { "Meet your daily goal \($0) days in a row" }, { $0.goalStreak })

    // More job sites, discovery and variety
    d += family("sites", "Searching", "safari", [1, 10, 25, 50, 100, 250], names: ["Explorer of the Web", "Site Hopper", "Browser Pro", "Net Caster", "Everywhere at Once", "Omnipresent"],
                { "Open \(plural($0, "job site search", "job site searches")) from More Job Sites" }, { $0.counters[Counter.sitesOpened] ?? 0 })
    d += family("discovered", "Your setup", "binoculars", [1, 10, 50, 100, 500], names: ["Trailfinder", "Scout's Honor", "Cartographer", "Pioneer", "Discoverer"],
                { "Have JobPerch find \(plural($0, "new company", "new companies")) on its own" }, { $0.counters[Counter.discovered] ?? 0 })
    d += family("boardsfound", "Your setup", "list.bullet.rectangle.portrait", [1, 3, 10], names: ["New Board", "Board Collector", "Board Baron"],
                { "Have JobPerch find \(plural($0, "new job board")) on its own" }, { $0.counters[Counter.boardsFound] ?? 0 })
    d += family("systems", "Applying", "square.grid.3x3", [2, 3, 5, 8, 12], names: ["Two Systems", "System Savvy", "Portal Pro", "Platform Master", "Seen Them All"],
                { "Apply through \($0) different hiring systems or job boards" }, { $0.systems })
    d += family("weekstreak", "Streaks", "calendar.badge.plus", [2, 4, 8, 12, 26, 52], names: ["Two Good Weeks", "Month of Effort", "Two-Month Run", "Quarter Strong", "Half-Year Habit", "Year-Round Hustle"],
                { "Apply in \($0) weeks in a row" }, { $0.weekStreak })
    d += family("chatpro", "Job types", "bubble.left.and.text.bubble.right", [3, 15, 40], names: ["Chatterbox", "Typing Pro", "Inbox Hero"],
                { "Apply to \($0) chat or email support jobs" }, { $0.chatApplied })
    d += family("datapro", "Job types", "tablecells", [3, 15, 40], names: ["Spreadsheet Starter", "Keystroke King", "Data Dynamo"],
                { "Apply to \($0) data entry or admin jobs" }, { $0.dataApplied })

    d += family("prepared-submission", "Applying", "list.clipboard", [1, 3, 7],
                names: ["Ready to Send", "Prepared Trio", "Seven Strong"],
                { "Add application notes, copy cover notes and save jobs at least \($0) times each" },
                { min($0.notes, $0.counters[Counter.coverNotes] ?? 0, $0.counters[Counter.saved] ?? 0) })
    d += family("interview-calendar", "Applying", "calendar.badge.clock", [1, 2, 5],
                names: ["On the Calendar", "Second Date", "Practice Pays"],
                { "Schedule interviews and open interview prep at least \($0) times each" },
                { min($0.scheduledInterviews, $0.counters[Counter.prepOpened] ?? 0) })

    d += family("site-shortlist", "Searching", "safari", [1, 3, 5],
                names: ["Branching Out", "Wider Search", "Beyond the Boards"],
                { "Open \($0) site searches and save \($0) jobs across your searches" },
                { min($0.counters[Counter.sitesOpened] ?? 0, $0.counters[Counter.saved] ?? 0) })

    // Saving and favorites
    d += family("saved", "Your setup", "bookmark", [1, 5, 10, 25, 50, 100], names: ["Bookmarked", "Short List", "Wish List", "Long List", "Collector", "Archivist of Jobs"],
                { "Save \(plural($0, "job")) to apply to later" }, { $0.counters[Counter.saved] ?? 0 })
    d += family("favorites", "Your setup", "heart", [1, 3, 5, 10, 25], names: ["First Crush", "Top Three", "High Five Favorites", "Dream Team", "Fan Club"],
                { "Favorite \(plural($0, "company", "companies"))" }, { $0.counters[Counter.favorited] ?? 0 })
    d += family("favapplied", "Applying", "heart.circle", [1, 5, 10, 25], names: ["Shot at a Favorite", "Loyal Applicant", "Dream Chaser", "Devoted"],
                { "Apply to \(plural($0, "job")) at favorite companies" }, { $0.favApplied })
    d += family("lowcomp", "Top jobs", "person.crop.circle.badge.checkmark", [1, 5, 10, 25, 50], names: ["Hidden Gem", "Gem Hunter", "Smart Picker", "Strategist", "Quiet Pro"],
                { "Apply to \(plural($0, "job")) with low estimated competition" }, { $0.lowCompetition })

    // Your setup
    d += family("myadded", "Your setup", "plus.circle", [1, 5, 10, 25, 50, 100], base: "Curator", { "Add \(plural($0, "company", "companies")) yourself" }, { $0.counters[Counter.myAdded] ?? 0 })
    d += family("autoadded", "Your setup", "wand.and.stars", [1, 10, 25, 50, 100, 250, 500], base: "Growing List", { "Have \(plural($0, "company", "companies")) added automatically" },
                { ($0.counters[Counter.autoAdded] ?? 0) + ($0.counters[Counter.catalogAdded] ?? 0) })
    d += family("hidden", "Your setup", "eye.slash", [1, 10, 50, 100], names: ["Tidy Up", "Declutter", "Clean Slate", "Minimalist"], { "Hide \(plural($0, "job")) you don't want" }, { $0.counters[Counter.hidden] ?? 0 })
    d += family("export", "Your setup", "square.and.arrow.up", [1, 5], names: ["Spreadsheet Pro", "Data Keeper"], { "Export your applications \(plural($0, "time"))" }, { $0.counters[Counter.exports] ?? 0 })
    d += family("resume", "Your setup", "doc.text", [1], names: ["Resume Ready"], { _ in "Add your resume to see how you fit each job" }, { $0.counters[Counter.resume] ?? 0 })

    // Added in 2.2.1: the newer tools.
    d += family("checks", "Staying safe", "checkmark.shield", [1, 5, 10, 25, 50], names: ["Double-Checker", "Detective", "Investigator", "Sherlock", "Scam Whisperer"],
                { "Check \(plural($0, "job")) on Check a Job" }, { $0.counters[Counter.jobChecks] ?? 0 })
    d += family("caught", "Staying safe", "xmark.shield", [1, 3, 10, 25], names: ["Gotcha", "Not Today", "Scam Slayer", "Scammer's Nightmare"],
                { "Flag \(plural($0, "likely scam")) with Check a Job" }, { $0.counters[Counter.scamsCaught] ?? 0 })
    d += family("followups", "Applying", "arrow.turn.up.right", [1, 5, 10, 25, 50], names: ["Checking In", "Persistent", "On Their Radar", "Follow-Through", "Can't Be Ignored"],
                { "Follow up on \(plural($0, "application"))" }, { $0.followUps })
    d += family("covernotes", "Applying", "envelope.open", [1, 5, 10, 25, 50], names: ["Personal Touch", "Wordsmith", "Pitch Perfect", "Cover Star", "Letter Legend"],
                { "Copy \(plural($0, "cover note"))" }, { $0.counters[Counter.coverNotes] ?? 0 })
    d += family("applymode", "Applying", "play.rectangle", [1, 5, 10, 25], names: ["In the Zone", "Flow State", "Assembly Line", "Apply Machine"],
                { "Apply to jobs in Apply mode \(plural($0, "time"))" }, { $0.counters[Counter.applyModeRuns] ?? 0 })
    d += family("prep", "Interviews & offers", "list.bullet.clipboard", [1, 5, 10], names: ["Did My Homework", "Well Prepared", "Interview Ready"],
                { "Prepare for \(plural($0, "interview"))" }, { $0.counters[Counter.prepOpened] ?? 0 })
    d += family("thanks", "Interviews & offers", "envelope.badge", [1, 5, 10, 25], names: ["Gracious", "Thoughtful", "Class Act", "Thank-You Champion"],
                { "Copy \(plural($0, "thank-you note"))" }, { $0.counters[Counter.thankYous] ?? 0 })
    d += family("weekdays", "Big days", "calendar", [3, 5, 7], names: ["Midweek Mover", "Full Work Week", "Every Day of the Week"],
                { "Apply on \($0) different days of the week" }, { $0.weekdays })
    d += family("comeback", "Streaks", "arrow.uturn.forward.circle", [1, 3, 5], names: ["Comeback Kid", "Back in the Game", "Phoenix"],
                { "Get back to applying after a week or more off, \(plural($0, "time"))" }, { $0.comebacks })

    // Reachable steps and routines use existing history, so upgrades count past progress.
    orig("starter-search2", "magnifyingglass", "Finding Your Feet", "Run 2 searches", 2, "Searching", 1, { $0.searches })
    orig("starter-search3", "safari", "Getting the Hang of It", "Run 3 searches", 3, "Searching", 2, { $0.searches })
    orig("starter-app2", "paperplane", "Another Door Open", "Apply to 2 jobs", 2, "Applying", 2, { $0.total })
    orig("starter-active2", "sun.max", "Back Again", "Apply on 2 different days, with breaks allowed", 2, "Big days", 1, { $0.activeDays })
    orig("starter-week2", "calendar", "A Week in Motion", "Apply to 2 jobs in one week", 2, "Big days", 1, { $0.bestWeek })
    orig("starter-searchday1", "calendar", "Day One", "Search on your first day", 1, "Searching", 1, { $0.counters[Counter.searchDays] ?? 0 })
    orig("starter-searchday2", "calendar", "Return Visit", "Search on 2 different days, with breaks allowed", 2, "Searching", 2, { $0.counters[Counter.searchDays] ?? 0 })
    orig("starter-goal2", "target", "Small Wins Add Up", "Meet your daily goal on 2 days, with breaks allowed", 2, "Streaks", 1, { $0.goalDays })
    d += family("routine-shortlist", "Your setup", "bookmark.circle", [1, 2, 3],
                names: ["A Place to Start", "Options Open", "Ready List"],
                { "Run at least \($0) searches and save at least \($0) jobs" },
                { min($0.searches, $0.counters[Counter.saved] ?? 0) })
    d += family("routine-record", "Applying", "note.text", [1, 2, 3],
                names: ["Paper Trail", "Details Matter", "Organized Effort"],
                { "Apply to at least \($0) jobs and add notes to at least \($0) applications" },
                { min($0.total, $0.notes) })
    d += family("routine-check", "Staying safe", "checkmark.shield", [1, 2, 3],
                names: ["Pause and Check", "Checking Habit", "Careful Scout"],
                { "Run at least \($0) searches and use Check a Job at least \($0) times" },
                { min($0.searches, $0.counters[Counter.jobChecks] ?? 0) })
    d += family("routine-prepare", "Interviews & offers", "list.bullet.clipboard", [1, 2, 3],
                names: ["Ready to Talk", "Building Confidence", "Prepared and Present"],
                { "Add notes to at least \($0) applications and open interview preparation at least \($0) times" },
                { min($0.notes, $0.counters[Counter.prepOpened] ?? 0) })

    // Small routines and flexible days use existing counters and application history.
    d += family("path-organized", "Applying", "note.text", [1, 2, 4],
                names: ["Keeping Track","Clear Records","Follow-Up Ready"],
                { "Add notes to at least \($0) applications and follow up on at least \($0) applications" }, { min($0.notes, $0.followUps) })
    d += family("path-checksave", "Staying safe", "checkmark.shield", [1, 2, 4],
                names: ["Check Before You Leap","Careful Choices","Thoughtful Shortlist"],
                { "Use Check a Job at least \($0) times and save at least \($0) jobs" }, { min($0.counters[Counter.jobChecks] ?? 0, $0.counters[Counter.saved] ?? 0) })
    d += family("path-favorites", "Your setup", "heart", [1, 2, 4],
                names: ["Know Your Options","Personal Picks","Your Kind of Work"],
                { "Favorite at least \($0) companies and save at least \($0) jobs" }, { min($0.counters[Counter.favorited] ?? 0, $0.counters[Counter.saved] ?? 0) })
    d += family("path-personal", "Applying", "envelope.open", [1, 2, 4],
                names: ["Make It Personal","A Little Extra","Personal Approach"],
                { "Copy at least \($0) cover notes and apply to at least \($0) jobs" }, { min($0.counters[Counter.coverNotes] ?? 0, $0.total) })
    d += family("path-courtesy", "Interviews & offers", "envelope", [1, 2, 4],
                names: ["Good Preparation","Ready and Grateful","Thoughtful Candidate"],
                { "Open interview preparation at least \($0) times and copy at least \($0) thank-you notes" }, { min($0.counters[Counter.prepOpened] ?? 0, $0.counters[Counter.thankYous] ?? 0) })
    d += family("path-plan", "Your setup", "bookmark", [1, 2, 4],
                names: ["A Simple Plan","Getting Organized","Plans in Motion"],
                { "Save at least \($0) jobs and add notes to at least \($0) applications" }, { min($0.counters[Counter.saved] ?? 0, $0.notes) })
    d += family("path-steady", "Big days", "sun.max", [3, 4, 7],
                names: ["Your Own Pace","Room to Breathe","Progress Over Time"],
                { "Apply on \($0) different days, with breaks allowed" }, { $0.activeDays })
    d += family("path-explore", "Searching", "safari", [1, 2, 4],
                names: ["Look Around","Wider View","More Possibilities"],
                { "Run at least \($0) searches and open at least \($0) searches in More Job Sites" }, { min($0.searches, $0.counters[Counter.sitesOpened] ?? 0) })
    d += family("documented", "Applying", "checklist", [1, 3, 5],
                names: ["Closed the Loop", "Paper Trail", "Follow-Up Pro"],
                { "Add notes and mark a follow-up done on the same \(plural($0, "application"))" }, { $0.documentedFollowUps })
    d += family("followupready", "Applying", "checkmark.bubble", [1, 2, 4],
                names: ["Ready to Reconnect", "Thoughtful Follow-Ups", "Follow-Up Rhythm"],
                { "Document at least \($0) follow-ups and open interview preparation at least \($0) times" },
                { min($0.documentedFollowUps, $0.counters[Counter.prepOpened] ?? 0) })
    d += family("scheduled", "Interviews & offers", "calendar.badge.clock", [1, 2, 5],
                names: ["On the Calendar", "Double Booking", "Interview Circuit"],
                { "Set an interview date for \(plural($0, "application"))" }, { $0.scheduledInterviews })
    d += family("ahead", "Timing", "clock.badge.checkmark", [1, 3, 5],
                names: ["Ahead of Time", "Room to Spare", "Deadline Pro"],
                { "Apply at least 48 hours before the listed deadline for \(plural($0, "job"))" }, { $0.earlySubmissions })
    d += family("interviewnotes", "Interviews & offers", "note.text", [1, 2, 4],
                names: ["Talking Points", "Ready for Questions", "Interview Notebook"],
                { "Keep notes and an interview date on \(plural($0, "application"))" }, { $0.interviewNotes })
    for (mode, key, icon, names) in [
        (WorkMode.remote, "remote", "house", ["Home Base", "Remote Regular", "Home Office Pro"]),
        (.hybrid, "hybrid", "arrow.left.arrow.right", ["Both Worlds", "Flexible Week", "Hybrid Pro"]),
        (.office, "office", "building.2", ["On Site", "Office Explorer", "Office Pro"])
    ] {
        d += family("arrangement-" + key, "Applying", icon, [1, 3, 5], names: names,
                    { "Apply to \($0) \(mode.rawValue.lowercased()) " + ($0 == 1 ? "job" : "jobs") },
                    { $0.applicationsByMode[mode] ?? 0 })
    }
    d += family("freshposting", "Timing", "clock", [1, 3, 7],
                names: ["Fresh Find", "Quick Start", "First in Line"],
                { "Apply within 48 hours of posting for \(plural($0, "job"))" }, { $0.recentApplications })
    d += family("interviewtrail", "Interviews & offers", "checklist", [1, 2, 4],
                names: ["All Set", "Keeping Track", "Interview Organizer"],
                { "Add notes, set an interview date and mark a follow-up on \(plural($0, "application"))" }, { $0.documentedInterviews })
    d += family("favoritejournal", "Applying", "heart.text.square", [1, 3, 5],
                names: ["Personal Touch", "Shortlist Journal", "Organized Favorites"],
                { "Apply to at least \($0) jobs at favorite companies and keep notes on at least \($0) applications" },
                { min($0.favApplied, $0.notes) })
    d += family("noteddays", "Applying", "calendar", [2, 4, 7],
                names: ["Good Records", "Keep It Going", "A Week of Notes"],
                { "Keep notes on applications submitted on \($0) different days" }, { $0.organizedDays })
    d += family("followcompanies", "Applying", "building.2", [2, 3, 5],
                names: ["Checking Back", "Keeping in Touch", "Follow-Up Network"],
                { "Follow up with \($0) different employers" }, { $0.employersFollowedUp })
    d += family("activeweeks", "Streaks", "calendar", [2, 4, 8],
                names: ["Back in Action", "Four on the Board", "Eight Active Weeks"],
                { "Apply in \($0) different weeks, with breaks allowed" }, { $0.activeWeeks })
    d += family("steadyweeks", "Streaks", "calendar.badge.checkmark", [1, 3, 6],
                names: ["Two Day Start", "Finding a Rhythm", "Steady Effort"],
                { "Apply on two different days in each of \(plural($0, "week"))" }, { $0.steadyWeeks })
    d += family("carefulresearch", "Staying safe", "checkmark.shield", [1, 3, 5, 10],
                names: ["Research Ready", "Careful Explorer", "Informed Applicant", "Research Regular"],
                { "Check at least \($0) jobs and open at least \($0) job sites" },
                { min($0.counters[Counter.jobChecks] ?? 0, $0.counters[Counter.sitesOpened] ?? 0) })
    d += family("balancedpreparation", "Applying", "list.clipboard", [1, 2, 4],
                names: ["Plan and Prepare", "Prepared Applicant", "Preparation Habit"],
                { "Save at least \($0) jobs and write application notes on at least \($0) applications while preparing for interviews at least \($0) times" },
                { min($0.counters[Counter.saved] ?? 0, min($0.notes, $0.counters[Counter.prepOpened] ?? 0)) })
    d += family("searcharchive", "Your setup", "folder.badge.plus", [1, 3, 5, 10],
                names: ["Search Collector", "Organized Search", "Archive Regular", "Archive Curator"],
                { "Save at least \($0) search snapshots and export at least \($0) sets of search results" },
                { min($0.counters[Counter.searchSnapshots] ?? 0, $0.counters[Counter.searchExports] ?? 0) })
    d += family("comparisonexport", "Your setup", "arrow.left.arrow.right", [1, 3, 5, 10],
                names: ["Change Log", "Search Historian", "Trend Tracker", "Comparison Expert"],
                { "Export \(plural($0, "saved-search comparison"))" },
                { $0.counters[Counter.comparisonExports] ?? 0 })
    d += family("quickarchivereview", "Your setup", "folder.badge.plus", [1, 3, 5, 10],
                names: ["First Look", "Quick Review", "Review Habit", "Review Regular"],
                { "Use Save and review for \(plural($0, "search snapshot"))" },
                { $0.counters[Counter.quickArchiveReviews] ?? 0 })
    d += family("archiveinsight", "Your setup", "chart.bar.doc.horizontal", [1, 3, 5, 10],
                names: ["Search Reviewer", "Pattern Finder", "Archive Analyst", "Archive Expert"],
                { "Review at least \($0) newly saved searches and export at least \($0) comparisons" },
                { min($0.counters[Counter.quickArchiveReviews] ?? 0, $0.counters[Counter.comparisonExports] ?? 0) })
    d += family("searchshortlist", "Searching", "magnifyingglass.circle", [1, 3, 7],
                names: ["Search to Shortlist", "Shortlist Builder", "Focused Explorer"],
                { "Complete at least \($0) searches and save at least \($0) search snapshots" },
                { min($0.searches, $0.counters[Counter.searchSnapshots] ?? 0) })
    return d
}()

/// Every badge with progress; newly earned ones are recorded in `state.unlocked` and returned in `fresh`.
public func achievements(_ state: inout AppState, now: Date = Date()) -> (all: [Achievement], fresh: [Achievement]) {
    achievements(&state, stats: computeStats(state, now: now), now: now)
}

/// Reuse the same computed stats for the dashboard and badges.
public func achievements(_ state: inout AppState, stats st: Stats, now: Date = Date()) -> (all: [Achievement], fresh: [Achievement]) {
    var all: [Achievement] = [], fresh: [Achievement] = []
    all.reserveCapacity(allDefs.count)
    var totals: [String: Int] = [:], earnedByGroup: [String: Int] = [:]
    for d in allDefs {
        let have = max(0, min(d.have(st), d.goal))
        var when = state.unlocked[d.id]
        var isNew = false
        if when == nil && have >= d.goal { when = now; state.unlocked[d.id] = now; isNew = true }
        let a = Achievement(id: d.id, icon: d.icon, name: d.name, desc: d.desc, goal: d.goal, have: when == nil ? have : d.goal, unlocked: when, group: d.group, tier: d.tier)
        if isNew { fresh.append(a) }
        all.append(a)
        totals[d.group, default: 0] += 1
        if when != nil { earnedByGroup[d.group, default: 0] += 1 }
    }
    // Category milestones require three badges. Existing completion unlocks stay earned.
    var completions: [Achievement] = []
    for (g, c) in completionBadges {
        guard let count = totals[g], count > 0 else { continue }
        let target = min(3, count)
        let earned = earnedByGroup[g] ?? 0
        let id = "complete-" + slug(g)
        var when = state.unlocked[id]
        var isNew = false
        if when == nil && earned >= target { when = now; state.unlocked[id] = now; isNew = true }
        let a = Achievement(id: id, icon: c.icon, name: c.name, desc: "Earn \(target) badges in \(g)", goal: target,
                            have: when == nil ? min(earned, target) : target, unlocked: when, group: completionGroup, tier: 10)
        if isNew { fresh.append(a) }
        completions.append(a)
    }
    let done = completions.filter { $0.unlocked != nil }.count
    var when = state.unlocked[overallBadgeID]
    var overallNew = false
    if when == nil && done >= completions.count { when = now; state.unlocked[overallBadgeID] = now; overallNew = true }
    let overall = Achievement(id: overallBadgeID, icon: "crown.fill", name: "Hall of Fame", desc: "Earn 3 badges in every category",
                              goal: completions.count, have: when == nil ? min(done, completions.count) : completions.count, unlocked: when, group: completionGroup, tier: 11)
    if overallNew { fresh.append(overall) }
    return ([overall] + completions + all, fresh)
}

/// The category whose completion badges live together at the top of the Achievements page.
public let completionGroup = "Completion"
/// The overall badge: every category milestone earned.
public let overallBadgeID = "complete-all"
/// A completion badge (a category's, or the overall one)?
public func isCompletionBadge(_ id: String) -> Bool { id.hasPrefix("complete-") }

/// The categories, in page order, each with its completion badge's name and symbol.
private let completionBadges: [(String, (name: String, icon: String))] = [
    ("Searching", ("Search Master", "binoculars.fill")), ("Applying", ("Application Ace", "paperplane.fill")),
    ("Big days", ("Big Day Legend", "bolt.fill")), ("Streaks", ("Streak Master", "flame.fill")),
    ("Timing", ("Around the Clock", "clock.fill")), ("Job types", ("Jack of Every Trade", "rainbow")),
    ("Pay", ("Top Earner", "dollarsign.circle.fill")), ("Top jobs", ("Best of the Best", "star.fill")),
    ("Interviews & offers", ("Interview Icon", "person.wave.2.fill")), ("Staying safe", ("Safety Scout", "shield.fill")),
    ("Your setup", ("Fully Loaded", "gearshape.2.fill")),
]

/// Group names in the order the Achievements page shows them.
public let achievementGroups = [completionGroup] + completionBadges.map(\.0)

/// Total number of badges.
public var achievementCount: Int { allDefs.count }

extension AppState {
    /// Adds to a lifetime counter.
    public mutating func bump(_ key: String, by n: Int = 1) { if n != 0 { counters[key, default: 0] += n } }

    public mutating func recordSearchExport(comparing: Bool) {
        bump(Counter.searchExports)
        if comparing { bump(Counter.comparisonExports) }
    }
}

public extension Achievement {
    var oneAway: Bool { unlocked == nil && goal > 0 && have == goal - 1 }

    var remainingSteps: Int { max(0, goal - max(0, have)) }

    /// Only offer a shortcut when the badge's action has a clear destination.
    var goalActionPage: PerchPage? {
        guard unlocked == nil else { return nil }
        let routes: [(PerchPage, [String])] = [
            (.jobs, ["searches-", "found-", "newjobs-", "bigsearch-", "fast-", "searchdays-",
                     "searcharchive-", "comparisonexport-", "quickarchivereview-", "archiveinsight-"]),
            (.saved, ["saved-", "routine-shortlist-", "path-plan-"]),
            (.check, ["checks-", "caught-", "routine-check-", "carefulresearch-"]),
            (.applied, ["interviews-", "offers-", "scheduled-", "interviewnotes-", "interviewtrail-"])
        ]
        return routes.first { route in route.1.contains { id.hasPrefix($0) } }?.0
    }
    var progressAccessibilityLabel: String {
        "\(min(max(0, have), max(0, goal))) of \(max(0, goal)) complete"
    }
}

public func searchBadges(_ badges: [Achievement], query: String) -> [Achievement] {
    let words = searchWords(query)
    guard !words.isEmpty else { return badges }
    let phrase = words.joined(separator: " ")
    // Rank matching names ahead of description-only matches; preserve catalog
    // order within each tier so repeated searches remain stable.
    var exact: [Achievement] = [], named: [Achievement] = [], other: [Achievement] = []
    for badge in badges {
        let name = searchWords(badge.name).joined(separator: " ")
        if name == phrase { exact.append(badge); continue }
        if words.allSatisfy({ name.contains($0) }) { named.append(badge); continue }
        let content = name + " " + searchWords(badge.group + " " + badge.desc).joined(separator: " ")
        if words.allSatisfy({ content.contains($0) }) { other.append(badge) }
    }
    return exact + named + other
}

/// The same display filters and ordering are used by the desktop and mobile badge lists.
public enum AchievementListMode: String, CaseIterable, Sendable {
    case all = "All", next = "Next up", quickWins = "Quick wins", starter = "Starter goals", oneAway = "One away", started = "In progress", notStarted = "Not started", actionable = "With shortcuts", locked = "Not yet", earned = "Earned", recent = "Recently earned"

    public func badges(in matches: [Achievement]) -> [Achievement] {
        switch self {
        case .all: return matches
        case .next: return nextMilestones(matches, limit: 8)
        case .quickWins:
            return matches.filter { $0.unlocked == nil && $0.goal > 0 && $0.remainingSteps > 0 }
                .sorted { a, b in
                    if a.remainingSteps != b.remainingSteps { return a.remainingSteps < b.remainingSteps }
                    return milestonePrecedes(a, b)
                }
        case .starter:
            return matches.filter { $0.unlocked == nil && (1...3).contains($0.goal) && $0.have < $0.goal }
                .sorted { a, b in
                    if a.goal != b.goal { return a.goal < b.goal }
                    return milestonePrecedes(a, b)
                }
        case .oneAway: return matches.filter(\.oneAway)
        case .started: return matches.filter { $0.unlocked == nil && $0.have > 0 && $0.have < $0.goal }.sorted(by: milestonePrecedes)
        case .notStarted: return matches.filter { $0.unlocked == nil && $0.goal > 0 && $0.have == 0 }.sorted { a, b in
            if a.goal != b.goal { return a.goal < b.goal }
            return a.id < b.id
        }
        case .actionable: return matches.filter { $0.goalActionPage != nil }.sorted(by: milestonePrecedes)
        case .locked: return matches.filter { $0.unlocked == nil }
        case .earned, .recent:
            let earned = matches.compactMap { badge in badge.unlocked.map { ($0, badge) } }.sorted {
                if $0.0 != $1.0 { return $0.0 > $1.0 }
                return $0.1.id < $1.1.id
            }
            return (self == .recent ? earned.prefix(8) : earned[...]).map { $0.1 }
        }
    }
}

public func nextMilestones(_ badges: [Achievement], limit: Int = 4) -> [Achievement] {
    guard limit > 0 else { return [] }
    let open = badges.filter { $0.unlocked == nil && $0.goal > 0 && $0.have < $0.goal }
    let sorted = open.sorted(by: milestonePrecedes)
    // Show a range of goals before repeating the same category.
    var seen = Set<String>(), selected: [Achievement] = [], extra: [Achievement] = []
    for badge in sorted {
        if seen.insert(badge.group).inserted { selected.append(badge) }
        else if extra.count < limit { extra.append(badge) }
        if selected.count == limit { break }
    }
    return selected + extra.prefix(limit - selected.count)
}

/// A chosen goal stays visible when earned. Otherwise suggest the closest
/// unfinished milestone and break ties by remaining steps and stable ID.
public func todayAchievement(_ badges: [Achievement], focus: String) -> Achievement? {
    if !focus.isEmpty, let pinned = badges.first(where: { $0.id == focus }) { return pinned }
    var best: Achievement?
    for candidate in badges where candidate.unlocked == nil && candidate.goal > candidate.have && candidate.goal > 0 {
        if let current = best {
            if milestonePrecedes(candidate, current) { best = candidate }
        } else { best = candidate }
    }
    return best
}

/// After completing a goal, keep momentum in its category if an unfinished badge remains.
public func nextAchievementGoal(after goal: Achievement, in badges: [Achievement]) -> Achievement? {
    guard goal.unlocked != nil else { return nil }
    let candidates = badges.filter { $0.id != goal.id }
    let related = candidates.filter { $0.group == goal.group }
    return todayAchievement(related, focus: "") ?? todayAchievement(candidates, focus: "")
}

private func milestonePrecedes(_ a: Achievement, _ b: Achievement) -> Bool {
    let x = Double(a.have) / Double(max(a.goal, 1)), y = Double(b.have) / Double(max(b.goal, 1))
    if x != y { return x > y }
    let leftA = max(0, a.goal - a.have), leftB = max(0, b.goal - b.have)
    return leftA != leftB ? leftA < leftB : a.id < b.id
}
