import Foundation

public struct BrowserHistoryEntry: Codable, Identifiable, Equatable, Sendable {
    public var id: String { url }
    public let url: String
    public let visited: Date
    public init(url: String, visited: Date) { self.url = url; self.visited = visited }
}

/// Do not retain query strings, fragments, common credential-flow pages or
/// unusually long opaque path components. This reduces, but cannot eliminate,
/// potentially sensitive URL content.
public func browserHistoryAddress(_ url: URL) -> String? {
    guard applicationBrowserURLAllowed(url),
          var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
    let segments = url.pathComponents.map { $0.lowercased() }
    let privateWords = ["login", "log-in", "signin", "sign-in", "sign_in", "auth", "oauth", "sso",
                        "saml", "callback", "token", "password", "reset", "verify", "account", "profile"]
    guard !segments.contains(where: { segment in
        segment.count > 64 || privateWords.contains(where: { segment.contains($0) })
    }) else { return nil }
    parts.query = nil
    parts.fragment = nil
    return parts.url?.absoluteString
}

public func updatedBrowserHistory(_ entries: [BrowserHistoryEntry], visit: URL,
                                  now: Date = Date(), limit: Int = 300) -> [BrowserHistoryEntry] {
    guard let address = browserHistoryAddress(visit) else { return entries }
    let cutoff = now.addingTimeInterval(-90 * 86_400)
    let older = entries.filter { $0.url != address && $0.visited >= cutoff }
    return Array(([BrowserHistoryEntry(url: address, visited: now)] + older).prefix(max(0, limit)))
}

 
public func matchingBrowserHistory(_ entries: [BrowserHistoryEntry], query: String) -> [BrowserHistoryEntry] {
    let terms = query.split(whereSeparator: \.isWhitespace).map { String($0) }
    guard !terms.isEmpty else { return entries }
    return entries.filter { entry in
        terms.allSatisfy { entry.url.localizedCaseInsensitiveContains($0) }
    }
}


public enum BrowserHistoryPeriod: String, CaseIterable, Identifiable, Sendable {
    case all, today, week, month
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .all: return "All history"
        case .today: return "Today"
        case .week: return "Last 7 days"
        case .month: return "Last 30 days"
        }
    }

    public func contains(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let start: Date
        switch self {
        case .all: return true
        case .today: start = calendar.startOfDay(for: now)
        case .week: start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
        case .month: start = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now)) ?? now
        }
        return date >= start && date <= now
    }
}

public struct BrowserHistoryDay: Identifiable, Sendable {
    public var id: Date { day }
    public let day: Date
    public let entries: [BrowserHistoryEntry]
}

public func groupedBrowserHistory(_ entries: [BrowserHistoryEntry], query: String,
                                  period: BrowserHistoryPeriod = .all,
                                  now: Date = Date(), calendar: Calendar = .current) -> [BrowserHistoryDay] {
    let filtered = matchingBrowserHistory(entries, query: query).filter {
        $0.visited >= now.addingTimeInterval(-90 * 86_400) &&
        period.contains($0.visited, now: now, calendar: calendar)
    }
    let groups = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.visited) }
    return groups.keys.sorted(by: >).map { day in
        BrowserHistoryDay(day: day, entries: (groups[day] ?? []).sorted {
            $0.visited == $1.visited ? $0.url < $1.url : $0.visited > $1.visited
        })
    }
}
