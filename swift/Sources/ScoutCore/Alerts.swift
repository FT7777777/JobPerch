import Foundation

/// A saved search: you're told when new jobs match it.
public struct JobAlert: Codable, Hashable, Identifiable, Sendable {
    public var id: String = UUID().uuidString
    public var name: String = ""
    /// Words that must appear in the title (any of them). Empty = any title.
    public var words: [String] = []
    /// Job types to match. Empty = any.
    public var categories: [String] = []
    public var minStars: Double = 0
    public var minPayHourly: Double = 0
    public var onlyVerified: Bool = false
    /// Only jobs that match your resume at least this well (0 = any; ignored without a resume).
    public var minMatch: Int = 0
    public var enabled: Bool = true

    public init(name: String = "", words: [String] = [], categories: [String] = [], minStars: Double = 0, minPayHourly: Double = 0) {
        self.name = name; self.words = words; self.categories = categories; self.minStars = minStars; self.minPayHourly = minPayHourly
    }
    enum CodingKeys: String, CodingKey { case id, name, words, categories, minStars, minPayHourly, onlyVerified, minMatch, enabled }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        words = (try? c.decode([String].self, forKey: .words)) ?? []
        categories = (try? c.decode([String].self, forKey: .categories)) ?? []
        minStars = (try? c.decode(Double.self, forKey: .minStars)) ?? 0
        minPayHourly = (try? c.decode(Double.self, forKey: .minPayHourly)) ?? 0
        onlyVerified = (try? c.decode(Bool.self, forKey: .onlyVerified)) ?? false
        minMatch = (try? c.decode(Int.self, forKey: .minMatch)) ?? 0
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? true
    }

    /// Does this job match the alert?
    public func matches(_ j: Job, profile: ResumeProfile? = nil) -> Bool {
        prepared().matches(j) { profile.map { matchJob(j, $0).percent } }
    }

    public static func titleTerms(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.split(separator: ",").compactMap {
            let term = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            return !term.isEmpty && seen.insert(term.lowercased()).inserted ? term : nil
        }
    }

    public func prepared() -> PreparedJobAlert { PreparedJobAlert(self) }

    /// A short description, e.g. "“chat”, “email” · 4+ stars · $18+/hr".
    public var summary: String {
        var p: [String] = []
        let ws = words.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if !ws.isEmpty { p.append(ws.map { "“\($0)”" }.joined(separator: " or ")) }
        if !categories.isEmpty { p.append(categories.count == 1 ? categories[0] : "\(categories.count) job types") }
        if minStars > 0 { p.append("\(minStars.formatted())+ stars") }
        if minPayHourly > 0 { p.append("$\(Int(minPayHourly))+/hr") }
        if onlyVerified { p.append("verified employers") }
        if minMatch > 0 { p.append("\(minMatch)%+ match") }
        return p.isEmpty ? "Any new job" : p.joined(separator: " · ")
    }
}

/// Starter alerts for new users.
public let defaultAlerts: [JobAlert] = [
    JobAlert(name: "Call & contact center", categories: [Cat.callCenter], minStars: 4),
    JobAlert(name: "Chat & email support", categories: [Cat.chat], minStars: 4),
    JobAlert(name: "Data entry", categories: [Cat.data], minStars: 4),
]

/// Compile an alert once per list and defer scoring until simpler checks pass.
public struct PreparedJobAlert: Sendable {
    private let alert: JobAlert
    private let words: [String]
    private let categories: Set<String>
    fileprivate init(_ alert: JobAlert) {
        self.alert = alert
        categories = Set(alert.categories)
        words = alert.words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty }
    }

    public func matches(_ job: Job, score: () -> Int?) -> Bool {
        matches(job, title: { job.title.lowercased() }, verified: { verification(job) != nil }, score: score)
    }

    fileprivate func matches(_ job: Job, title: () -> String, verified: () -> Bool, score: () -> Int?) -> Bool {
        if job.stars < alert.minStars || (alert.minPayHourly > 0 && job.payHourly < alert.minPayHourly) { return false }
        if !categories.isEmpty && !categories.contains(job.category) { return false }
        if !words.isEmpty {
            let normalized = title()
            guard words.contains(where: { normalized.contains($0) }) else { return false }
        }
        if alert.onlyVerified && !verified() { return false }
        if alert.minMatch > 0, let value = score(), value < alert.minMatch { return false }
        return true
    }
}

/// Positions refer to a single immutable result snapshot. A listing can match
/// several alerts, but is counted just once in the search completion summary.
public struct AlertMatches: Sendable {
    public private(set) var positions: [String: [Int]] = [:]
    public private(set) var fresh: [String: Int] = [:]
    public private(set) var newCount = 0

    public init(jobs: [Job], alerts: [JobAlert], excluding: Set<String> = [],
                now: Date = Date(), score: (Job) -> Int?) {
        guard !alerts.isEmpty else { return }
        let rules = alerts.map { ($0.id, $0.enabled, $0.prepared()) }
        for (i, job) in jobs.enumerated() {
            if Task.isCancelled { return }
            guard !excluding.contains(job.id), (job.closes ?? .distantFuture) >= now else { continue }
            var title: String?
            var verified: Bool?
            var scored = false
            var percent: Int?
            var counted = false
            for (id, enabled, rule) in rules {
                let hit = rule.matches(job, title: {
                    if let title { return title }
                    let text = job.title.lowercased()
                    title = text
                    return text
                }, verified: {
                    if let verified { return verified }
                    let value = verification(job) != nil
                    verified = value
                    return value
                }, score: {
                    if !scored { percent = score(job); scored = true }
                    return percent
                })
                if hit {
                    positions[id, default: []].append(i)
                    if job.isNew {
                        fresh[id, default: 0] += 1
                        if enabled && !counted { newCount += 1; counted = true }
                    }
                }
            }
        }
    }
}
