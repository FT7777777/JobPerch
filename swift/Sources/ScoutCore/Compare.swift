import Foundation

// Side-by-side comparison of up to three jobs: one row per question that helps you pick between them,
// with the best answer in each row marked when there is a clear one.

public struct CompareRow: Equatable, Sendable, Identifiable {
    public let label: String
    public let icon: String
    public let values: [String]
    /// Which columns have the best value in this row (empty when there's no clear winner).
    public let best: [Int]
    public var id: String { label }
}

/// The columns that share the best score, when at least one other column scores lower.
func winners(_ scores: [Double?]) -> [Int] {
    let known = scores.compactMap { $0 }
    guard known.count >= 2, let top = known.max(), known.contains(where: { $0 < top }) else { return [] }
    return scores.indices.filter { scores[$0] == top }
}

/// Rows comparing the jobs. `matches` holds each job's resume match percent, when you've added a resume.
public func compareJobs(_ jobs: [Job], matches: [Int?] = [], myWPM: Int = 0, myKPH: Int = 0,
                        tz: TimeZone = .current, now: Date = Date()) -> [CompareRow] {
    var rows: [CompareRow] = []
    func add(_ label: String, _ icon: String, _ values: [String], _ scores: [Double?] = []) {
        guard values.contains(where: { !$0.isEmpty && $0 != "–" }) else { return }
        rows.append(CompareRow(label: label, icon: icon, values: values, best: scores.isEmpty ? [] : winners(scores)))
    }
    let dash = "–"

    add("Pay", "dollarsign.circle", jobs.map { $0.pay.isEmpty ? "Not listed" : $0.pay },
        jobs.map { let h = $0.payHourly > 0 ? $0.payHourly : payHourly($0.pay); return h > 0 ? h : nil })
    if matches.contains(where: { $0 != nil }) {
        add("Resume match", "person.text.rectangle", jobs.indices.map { i in (i < matches.count ? matches[i] : nil).map { "\($0)%" } ?? dash },
            jobs.indices.map { i in (i < matches.count ? matches[i] : nil).map(Double.init) })
    }
    add("Source", "globe", jobs.map { jobSourceText($0) })
    add("Job type", "briefcase", jobs.map { $0.jobType.isEmpty ? dash : $0.jobType })
    add("Hours", "clock", jobs.map { j in
        let sched = j.reqs.schedule.filter { !$0.hasSuffix("hrs/week") }
        if let y = yourHours(j.reqs.schedule, in: tz, on: now) { return y.text }
        return sched.first ?? dash
    }, jobs.map { j in
        guard let y = yourHours(j.reqs.schedule, in: tz, on: now) else { return nil }
        return y.early || y.late ? 0 : 1
    })
    add("Hours per week", "calendar", jobs.map { $0.reqs.schedule.first { $0.hasSuffix("hrs/week") } ?? dash })
    add("Effort to apply", "bolt", jobs.map { let e = effortOf($0); return "\(e.label) (~\(e.minutes) min)" },
        jobs.map { Double(4 - effortOf($0).level) })
    add("Experience", "graduationcap", jobs.map { $0.reqs.experience.isEmpty ? dash : $0.reqs.experience.joined(separator: ", ") })
    add("Benefits", "heart.text.square", jobs.map { $0.reqs.benefits.isEmpty ? dash : $0.reqs.benefits.joined(separator: ", ") },
        jobs.map { Double($0.reqs.benefits.count) })
    add("Setup", "desktopcomputer", jobs.map { $0.reqs.setup.isEmpty ? dash : $0.reqs.setup.joined(separator: ", ") })
    if myKPH > 0 {
        add("10-key speed", "number.square", jobs.map { j in
            guard let n = tenKeyNeeded(j.reqs) else { return "Not listed" }
            return n > myKPH ? "Needs \(kphText(n)) KPH (you: \(kphText(myKPH)))" : "Needs \(kphText(n)) KPH ✓"
        })
    }
    if myWPM > 0 {
        add("Typing speed", "keyboard", jobs.map { j in
            guard let n = typingNeeded(j.reqs) else { return "Not listed" }
            return n > myWPM ? "Needs \(n) WPM (you: \(myWPM))" : "Needs \(n) WPM ✓"
        })
    }
    add("Other requirements", "checklist", jobs.map { j in
        let o = j.reqs.other.filter { !$0.hasPrefix("Typing ") && !(myKPH > 0 && $0.hasPrefix("10-key ")) }
        return o.isEmpty ? dash : o.joined(separator: ", ")
    })
    add("Applications close", "hourglass", jobs.map { j in
        guard let d = daysUntilClose(j, now: now) else { return "No deadline given" }
        return d <= 0 ? "Today" : d == 1 ? "Tomorrow" : "In \(d) days"
    })
    add("Listed for", "calendar.badge.clock", jobs.map { j in
        guard j.listedSince != nil else { return dash }
        let d = daysListed(j, now: now)
        return d <= 0 ? "New today" : "\(d) day\(d == 1 ? "" : "s")"
    }, jobs.map { $0.listedSince == nil ? nil : -Double(daysListed($0, now: now)) })
    return rows
}
