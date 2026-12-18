import Foundation

public struct BrowserHistoryEntry: Codable, Identifiable, Equatable, Sendable {
    public var id: String { url }
    public let url: String
    public let visited: Date
    public init(url: String, visited: Date) { self.url = url; self.visited = visited }
}

/// A display label for a live WebKit tab's navigation list, not persisted history.
public func browserSessionPageTitle(_ title: String?, address: URL?, fallback: String) -> String {
    let cleanTitle = title?.split(whereSeparator: \.isWhitespace).joined(separator: " ") ?? ""
    if !cleanTitle.isEmpty { return String(cleanTitle.prefix(160)) }
    if let address, applicationBrowserURLAllowed(address), let host = address.host, !host.isEmpty { return host }
    return fallback
}

/// Live navigation search uses displayed titles and domains, never URL paths,
/// query parameters, or fragments. Unsupported destinations do not appear.
public func browserSessionPageMatches(_ query: String, title: String?, address: URL) -> Bool {
    guard applicationBrowserURLAllowed(address) else { return false }
    let words = query.split(whereSeparator: \.isWhitespace)
    let fields = [browserSessionPageTitle(title, address: address, fallback: ""), address.host ?? ""]
    return words.allSatisfy { word in
        fields.contains { $0.range(of: String(word), options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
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

/// Exact copies are deliberate: parameters, fragments, and sign-in paths can
/// carry sensitive information. The clean-copy action remains separate.
public struct BrowserAddressCopyPlan: Equatable, Sendable {
    public let address: String
    public let requiresConfirmation: Bool
}

public func browserExactAddressCopyPlan(_ url: URL) -> BrowserAddressCopyPlan? {
    guard applicationBrowserURLAllowed(url) else { return nil }
    let address = url.absoluteString
    return BrowserAddressCopyPlan(address: address, requiresConfirmation: browserHistoryAddress(url) != address)
}

/// Record visited pages only with both explicit preferences and never in private sessions.
public func browserVisitedPageAddress(_ url: URL, rememberLinks: Bool, rememberPages: Bool, privateSession: Bool) -> String? {
    guard rememberLinks, rememberPages, !privateSession else { return nil }
    return browserHistoryAddress(url)
}

public func updatedBrowserHistory(_ entries: [BrowserHistoryEntry], visit: URL,
                                  now: Date = Date(), limit: Int = 300) -> [BrowserHistoryEntry] {
    guard let address = browserHistoryAddress(visit) else { return entries }
    let cutoff = now.addingTimeInterval(-90 * 86_400)
    guard limit > 0 else { return [] }
    var seen: Set<String> = [address]
    var result = [BrowserHistoryEntry(url: address, visited: now)]
    for entry in entries.sorted(by: { $0.visited == $1.visited ? $0.url < $1.url : $0.visited > $1.visited }) {
        guard result.count < limit else { break }
        guard entry.visited >= cutoff, entry.visited <= now, let url = URL(string: entry.url),
              browserHistoryAddress(url) == entry.url, seen.insert(entry.url).inserted else { continue }
        result.append(entry)
    }
    return result
}

 
public func matchingBrowserHistory(_ entries: [BrowserHistoryEntry], query: String) -> [BrowserHistoryEntry] {
    let terms = query.split(whereSeparator: \.isWhitespace).map { String($0) }
    guard !terms.isEmpty else { return entries }
    return entries.filter { entry in
        let display = entry.url.removingPercentEncoding ?? entry.url
        return terms.allSatisfy { display.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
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
        case .all: return date <= now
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
    let cutoff = now.addingTimeInterval(-90 * 86_400)
    let recent = matchingBrowserHistory(entries, query: query).filter { entry in
        guard entry.visited >= cutoff, period.contains(entry.visited, now: now, calendar: calendar),
              let url = URL(string: entry.url) else { return false }
        return browserHistoryAddress(url) == entry.url
    }.sorted {
        $0.visited == $1.visited ? $0.url < $1.url : $0.visited > $1.visited
    }
    var seen: Set<String> = []
    let unique = recent.filter { seen.insert($0.id).inserted }
    let groups = Dictionary(grouping: unique) { calendar.startOfDay(for: $0.visited) }
    return groups.keys.sorted(by: >).map { day in
        BrowserHistoryDay(day: day, entries: groups[day] ?? [])
    }
}
