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
