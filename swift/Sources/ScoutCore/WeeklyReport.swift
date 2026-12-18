import Foundation

// MARK: - Your week
//
// A summary of the last 7 days next to the 7 before: applications, interviews, follow-ups, searches,
// new jobs, scams blocked and which employers scammers pretended to be.

public struct WeekReport: Sendable, Equatable {
    public var start = Date(), end = Date()
    public var applied = 0, appliedBefore = 0
    public var goalDays = 0
    public var interviews = 0, offers = 0, rejections = 0
    public var followUpsWaiting = 0
    public var searches = 0
    public var newJobs = 0
    public var scamsBlocked = 0, scamsBlockedBefore = 0
    /// Employers scammers pretended to be in blocked listings, most first.
    public var impersonated: [(name: String, count: Int)] = []
    /// Job types you applied to most.
    public var topTypes: [(name: String, count: Int)] = []
    /// The weekday you applied most, and how many.
    public var bestDay: (name: String, count: Int)?
    public var companies = 0
    /// Time spent on timed applications, and how many were timed.
    public var minutesSpent = 0, timedApps = 0
    /// Energy check-ins this week (1 fresh … 5 drained), oldest first, and their average.
    public var energy: [(day: String, level: Int)] = []
    public var averageEnergy: Double? { energy.isEmpty ? nil : Double(energy.map(\.level).reduce(0, +)) / Double(energy.count) }
    public var drainedDays: Int { energy.filter { $0.level >= 4 }.count }
    public var averageMinutes: Int? { timedApps == 0 ? nil : Int((Double(minutesSpent) / Double(timedApps)).rounded()) }

    public static func == (a: WeekReport, b: WeekReport) -> Bool {
        a.applied == b.applied && a.appliedBefore == b.appliedBefore && a.interviews == b.interviews && a.scamsBlocked == b.scamsBlocked
            && a.newJobs == b.newJobs && a.searches == b.searches && a.impersonated.map(\.name) == b.impersonated.map(\.name)
    }

    /// One line for a notification.
    public var headline: String {
        var p = ["\(applied) application\(applied == 1 ? "" : "s")"]
        if interviews > 0 { p.append("\(interviews) interview\(interviews == 1 ? "" : "s")") }
        if newJobs > 0 { p.append("\(newJobs) new jobs found") }
        if scamsBlocked > 0 { p.append("\(scamsBlocked) possible scam\(scamsBlocked == 1 ? "" : "s") filtered") }
        if minutesSpent > 0 { p.append(durationText(minutesSpent) + " applying") }
        return p.joined(separator: " · ")
    }
}

private let reClaims = Rx(#"claims to be (.+?) but doesn't link"#)

/// Builds the report for the 7 days ending `now`.
public func weekReport(_ st: AppState, history: [HistoryEntry], now: Date = Date()) -> WeekReport {
    var r = WeekReport()
    let cal = Calendar.current
    let end = now, start = now.addingTimeInterval(-7 * 86400), before = now.addingTimeInterval(-14 * 86400)
    r.start = start; r.end = end
    var perDay: [Date: Int] = [:], perWeekday: [Int: Int] = [:], types: [String: Int] = [:], companies = Set<String>()
    for t in st.tracker.values {
        if t.applied >= start && t.applied <= end {
            r.applied += 1
            perDay[cal.startOfDay(for: t.applied), default: 0] += 1
            perWeekday[cal.component(.weekday, from: t.applied), default: 0] += 1
            if !t.job.category.isEmpty { types[t.job.category, default: 0] += 1 }
            if !t.job.company.isEmpty { companies.insert(t.job.company.lowercased()) }
            if let m = t.minutes, m > 0 { r.minutesSpent += m; r.timedApps += 1 }
        } else if t.applied >= before && t.applied < start {
            r.appliedBefore += 1
        }
        // Status changes this week.
        if t.updated >= start && t.updated <= end {
            switch t.status {
            case "Interview": r.interviews += 1
            case "Offer": r.offers += 1
            case "Rejected": r.rejections += 1
            default: break
            }
        }
        if t.needsFollowUp(now: now) { r.followUpsWaiting += 1 }
    }
    let goal = st.settings.dailyGoal
    if goal > 0 { r.goalDays = perDay.values.filter { $0 >= goal }.count }
    r.companies = companies.count
    r.topTypes = types.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(3).map { ($0.key, $0.value) }
    if let best = perWeekday.max(by: { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }) {
        r.bestDay = (cal.weekdaySymbols[(best.key - 1 + 7) % 7], best.value)
    }
    // Energy check-ins in the last 7 days.
    for i in stride(from: 6, through: 0, by: -1) {
        guard let d = cal.date(byAdding: .day, value: -i, to: now), let e = st.energyLog[dayKey(d)] else { continue }
        r.energy.append((cal.shortWeekdaySymbols[cal.component(.weekday, from: d) - 1], e))
    }
    // Searches, new jobs and scams from search history.
    var brands: [String: Int] = [:]
    for h in history {
        if h.finished >= start && h.finished <= end {
            r.searches += 1
            r.newJobs += h.new
            r.scamsBlocked += h.filtered["possible scams"] ?? 0
            for l in h.leftOut where l.reason.hasPrefix("possible scam") {
                if let g = reClaims.groups(l.reason) { brands[g[1].trimmingCharacters(in: .whitespaces), default: 0] += 1 }
            }
        } else if h.finished >= before && h.finished < start {
            r.scamsBlockedBefore += h.filtered["possible scams"] ?? 0
        }
    }
    r.impersonated = brands.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(5).map { ($0.key, $0.value) }
    return r
}
