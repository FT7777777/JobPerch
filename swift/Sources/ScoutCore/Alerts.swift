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
        let t = j.title.lowercased()
        let ws = words.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        if !ws.isEmpty && !ws.contains(where: { t.contains($0) }) { return false }
        if !categories.isEmpty && !categories.contains(j.category) { return false }
        if j.stars < minStars { return false }
        if minPayHourly > 0 && j.payHourly < minPayHourly { return false }
        if onlyVerified && verification(j) == nil { return false }
        if minMatch > 0, let p = profile, matchJob(j, p).percent < minMatch { return false }
        return true
    }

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
