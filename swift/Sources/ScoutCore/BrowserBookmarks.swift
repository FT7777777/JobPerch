import Foundation

public struct BrowserBookmark: Codable, Equatable, Identifiable, Sendable {
    public var id: String { url }
    public let url: String
    public let name: String
    public init(url: String, name: String) { self.url = url; self.name = name }
}

public func updatedBrowserBookmarks(_ entries: [BrowserBookmark], url: URL, name: String,
                                    limit: Int = 200) -> [BrowserBookmark]? {
    guard let address = browserHistoryAddress(url) else { return nil }
    let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
    let item = BrowserBookmark(url: address, name: clean.isEmpty ? (url.host ?? address) : clean)
    let remaining = entries.filter { $0.url != address }
    return Array(([item] + remaining).prefix(max(0, limit)))
}

public func matchingBrowserBookmarks(_ entries: [BrowserBookmark], query: String) -> [BrowserBookmark] {
    let terms = query.split(whereSeparator: \.isWhitespace).map { String($0) }
    return entries.filter { entry in
        terms.allSatisfy { term in
            entry.name.localizedCaseInsensitiveContains(term) || entry.url.localizedCaseInsensitiveContains(term)
        }
    }
}
