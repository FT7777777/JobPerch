import Foundation

public struct BrowserBookmark: Codable, Equatable, Identifiable, Sendable {
    public var id: String { url }
    public let url: String
    public let name: String
    // Optional for compatibility with existing bookmark files.
    public let pinned: Bool?
    public var isPinned: Bool { pinned == true }
    public init(url: String, name: String, pinned: Bool = false) {
        self.url = url; self.name = name; self.pinned = pinned
    }
}

public func updatedBrowserBookmarks(_ entries: [BrowserBookmark], url: URL, name: String,
                                    limit: Int = 200) -> [BrowserBookmark]? {
    guard let address = browserHistoryAddress(url) else { return nil }
    let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
    let valid = openableBrowserBookmarks(entries)
    let item = BrowserBookmark(url: address, name: clean.isEmpty ? (url.host ?? address) : clean,
                               pinned: valid.first(where: { $0.url == address })?.isPinned ?? false)
    let remaining = valid.filter { $0.url != address }
    return Array(orderedBrowserBookmarks([item] + remaining).prefix(max(0, limit)))
}

/// Treat persisted entries as untrusted when offering them as browser destinations.
public func openableBrowserBookmarks(_ entries: [BrowserBookmark]) -> [BrowserBookmark] {
    var seen: Set<String> = []
    return orderedBrowserBookmarks(entries).filter { item in
        guard let url = URL(string: item.url), browserHistoryAddress(url) == item.url else { return false }
        return seen.insert(item.id).inserted
    }
}

public func matchingBrowserBookmarks(_ entries: [BrowserBookmark], query: String, pinnedOnly: Bool = false) -> [BrowserBookmark] {
    let terms = query.split(whereSeparator: \.isWhitespace).map { String($0) }
    return openableBrowserBookmarks(entries).filter { entry in
        guard !pinnedOnly || entry.isPinned else { return false }
        let address = entry.url.removingPercentEncoding ?? entry.url
        return terms.allSatisfy { term in
            entry.name.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil ||
                address.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}


/// Stable order within each group; pinned entries are protected from ordinary
/// recent-first eviction and appear first in local address suggestions.
public func orderedBrowserBookmarks(_ entries: [BrowserBookmark]) -> [BrowserBookmark] {
    entries.filter { $0.isPinned } + entries.filter { !$0.isPinned }
}

public func editedBrowserBookmark(_ entries: [BrowserBookmark], id: String,
                                  name: String? = nil, pinned: Bool? = nil) -> [BrowserBookmark]? {
    let valid = openableBrowserBookmarks(entries)
    guard let index = valid.firstIndex(where: { $0.id == id }) else { return nil }
    let old = valid[index]
    let clean = name.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100)) }
    let title = clean.flatMap { $0.isEmpty ? nil : $0 } ?? old.name
    var next = valid
    next[index] = BrowserBookmark(url: old.url, name: title, pinned: pinned ?? old.isPinned)
    return orderedBrowserBookmarks(next)
}
