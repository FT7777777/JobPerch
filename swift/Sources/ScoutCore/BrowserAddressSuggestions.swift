import Foundation

public struct BrowserAddressSuggestion: Identifiable, Equatable, Sendable {
    public var id: String { url }
    public let url: String
    public let title: String
    public let isBookmark: Bool
}

/// Local-only suggestions. Validate stored URLs again, never return a query
/// string or credential-flow page, prefer bookmarks, then recent history.
public func browserAddressSuggestions(query: String, bookmarks: [BrowserBookmark],
                                      history: [BrowserHistoryEntry], limit: Int = 5,
                                      now: Date = Date()) -> [BrowserAddressSuggestion] {
    guard limit > 0 else { return [] }
    func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
    let terms = normalized(query).split(whereSeparator: \.isWhitespace).map(String.init)
    let cutoff = now.addingTimeInterval(-90 * 86_400)
    let phrase = terms.joined(separator: " ")
    // Filter and validate before sorting. Parse each candidate URL only once,
    // while leaving the sanitized destination itself completely unchanged.
    func candidate(_ address: String, title: String?, bookmark: Bool) -> (item: BrowserAddressSuggestion, rank: Int)? {
        guard let url = URL(string: address), browserHistoryAddress(url) == address else { return nil }
        let title = title ?? url.host ?? address
        let name = normalized(title), link = normalized(address)
        guard terms.allSatisfy({ name.contains($0) || link.contains($0) }) else { return nil }
        let candidates = [name, normalized(url.host ?? ""), link]
        let rank = phrase.isEmpty || candidates.contains(phrase) ? 0 : candidates.contains(where: { $0.hasPrefix(phrase) }) ? 1 : 2
        return (BrowserAddressSuggestion(url: address, title: title, isBookmark: bookmark), rank)
    }
    var seen = Set<String>()
    var result: [BrowserAddressSuggestion] = []
    let rankedBookmarks: [(index: Int, pinned: Bool, item: BrowserAddressSuggestion, rank: Int)] = bookmarks.enumerated().compactMap { index, bookmark in
        candidate(bookmark.url, title: bookmark.name, bookmark: true).map {
            (index: index, pinned: bookmark.isPinned, item: $0.item, rank: $0.rank)
        }
    }.sorted {
        if $0.pinned != $1.pinned { return $0.pinned }
        if $0.rank != $1.rank { return $0.rank < $1.rank }
        return $0.index < $1.index
    }
    for entry in rankedBookmarks where seen.insert(entry.item.url).inserted {
        result.append(entry.item)
        if result.count == limit { return result }
    }
    let rankedHistory: [(item: BrowserAddressSuggestion, rank: Int, visited: Date)] = history.filter { $0.visited >= cutoff && $0.visited <= now }.compactMap { entry in
        candidate(entry.url, title: nil, bookmark: false).map {
            (item: $0.item, rank: $0.rank, visited: entry.visited)
        }
    }.sorted {
        if $0.rank != $1.rank { return $0.rank < $1.rank }
        return $0.visited == $1.visited ? $0.item.url < $1.item.url : $0.visited > $1.visited
    }
    for entry in rankedHistory where seen.insert(entry.item.url).inserted {
        result.append(entry.item)
        if result.count == limit { break }
    }
    return result
}


/// Return nil when there are no suggestions; otherwise move through the
/// bounded selection without ever indexing past the current result list.
public func browserSuggestionSelection(current: Int?, direction: Int, count: Int) -> Int? {
    guard count > 0 else { return nil }
    guard let current, (0..<count).contains(current) else {
        return direction < 0 ? count - 1 : 0
    }
    return min(count - 1, max(0, current + (direction < 0 ? -1 : 1)))
}
