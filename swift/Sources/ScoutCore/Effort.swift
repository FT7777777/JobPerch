import Foundation

// MARK: - Effort and energy
//
// How much an application takes out of you, before you start (effort per job), and afterwards
// (time spent, and how drained you felt).

public struct Effort: Sendable, Equatable {
    /// 1 quick, 2 medium, 3 draining.
    public var level: Int
    public var minutes: Int
    public var why: [String]
    public var label: String { level <= 1 ? "Quick apply" : level == 2 ? "Medium effort" : "Draining" }
    public var icon: String { level <= 1 ? "bolt.fill" : level == 2 ? "battery.50percent" : "battery.25percent" }
}

/// The effort a job's application takes: length of the form, plus tests, cover letters and recorded video interviews.
public func effortOf(_ j: Job) -> Effort {
    var pts = 0
    var why: [String] = []
    let mins = j.applyMins > 0 ? j.applyMins : 15
    if j.applyMins > 0 {
        why.append("About \(j.applyMins) minutes on \(j.applyVia.isEmpty ? "the hiring site" : j.applyVia)")
    } else {
        why.append("Application length unknown")
    }
    pts += mins <= 10 ? 0 : mins <= 20 ? 1 : 2
    var extra = mins
    if j.reqs.other.contains("Skills test") { pts += 1; extra += 20; why.append("A skills or typing test") }
    if j.reqs.other.contains("Cover letter") { pts += 1; extra += 15; why.append("A cover letter") }
    if j.reqs.other.contains("Recorded video interview") { pts += 1; extra += 20; why.append("A recorded video interview") }
    let level = pts <= 1 ? 1 : pts == 2 ? 2 : 3
    return Effort(level: level, minutes: extra, why: why)
}

/// Energy check-in levels: 1 fresh … 5 drained.
public let energyLevels: [(emoji: String, name: String)] = [("😄", "Fresh"), ("🙂", "Good"), ("😐", "Okay"), ("😮‍💨", "Tired"), ("😩", "Drained")]

/// "2026-12-14" for a date, the key for energy check-ins.
public func dayKey(_ d: Date = Date()) -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}

/// "3 h 20 min", "45 min".
public func durationText(_ minutes: Int) -> String {
    let h = minutes / 60, m = minutes % 60
    if h == 0 { return "\(m) min" }
    return m == 0 ? "\(h) h" : "\(h) h \(m) min"
}
