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
    let terms = query.split(whereSeparator: \.isWhitespace).map { String($0) }
    let cutoff = now.addingTimeInterval(-90 * 86_400)
    let phrase = terms.joined(separator: " ").lowercased()
    func relevance(_ address: String, _ title: String) -> Int {
        guard !phrase.isEmpty else { return 0 }
        let candidates = [title.lowercased(), (URL(string: address)?.host ?? "").lowercased(), address.lowercased()]
        if candidates.contains(phrase) { return 0 }
        return candidates.contains(where: { $0.hasPrefix(phrase) }) ? 1 : 2
    }
    var seen = Set<String>()
    var result: [BrowserAddressSuggestion] = []
    func append(_ address: String, title: String, bookmark: Bool) {
        guard result.count < limit, let url = URL(string: address),
              browserHistoryAddress(url) == address,
              terms.allSatisfy({ address.localizedCaseInsensitiveContains($0) ||
                                 title.localizedCaseInsensitiveContains($0) }),
              seen.insert(address).inserted else { return }
        result.append(BrowserAddressSuggestion(url: address, title: title, isBookmark: bookmark))
    }
    let rankedBookmarks = bookmarks.enumerated().map {
        (index: $0.offset, item: $0.element, rank: relevance($0.element.url, $0.element.name))
    }.sorted {
        if $0.item.isPinned != $1.item.isPinned { return $0.item.isPinned }
        if $0.rank != $1.rank { return $0.rank < $1.rank }
        return $0.index < $1.index
    }
    for entry in rankedBookmarks {
        let item = entry.item
        append(item.url, title: item.name, bookmark: true)
        if result.count == limit { return result }
    }
    let rankedHistory = history.filter { $0.visited >= cutoff && $0.visited <= now }.map {
        (item: $0, rank: relevance($0.url, URL(string: $0.url)?.host ?? $0.url))
    }.sorted {
        if $0.rank != $1.rank { return $0.rank < $1.rank }
        return $0.item.visited == $1.item.visited ? $0.item.url < $1.item.url : $0.item.visited > $1.item.visited
    }
    for entry in rankedHistory {
        let item = entry.item
        append(item.url, title: URL(string: item.url)?.host ?? item.url, bookmark: false)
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
