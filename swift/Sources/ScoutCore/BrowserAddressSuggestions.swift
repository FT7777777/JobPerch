import Foundation

public struct BrowserAddressSuggestion: Identifiable, Equatable, Sendable {
    public var id: String { url }
    public let url: String
    public let title: String
    public let isBookmark: Bool
}

/// Insert a candidate into a stable, sorted top-k buffer. Address suggestions
/// show only a handful of matches, so this avoids sorting the full local history.
private func insertBrowserSuggestionCandidate<T>(
    _ candidate: T, into values: inout [T], limit: Int, precedes: (T, T) -> Bool
) {
    let position = values.firstIndex(where: { precedes(candidate, $0) }) ?? values.endIndex
    guard position < limit else { return }
    values.insert(candidate, at: position)
    if values.count > limit { values.removeLast() }
}

/// Local-only suggestions. Validate stored URLs again, never return a query
/// string or credential-flow page, prefer bookmarks, then recent history.
public func browserAddressSuggestions(query: String, bookmarks: [BrowserBookmark],
                                      history: [BrowserHistoryEntry], limit: Int = 5,
                                      now: Date = Date()) -> [BrowserAddressSuggestion] {
    guard limit > 0 else { return [] }
    func normalized(_ input: String) -> String {
        input.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
    let terms = query.split(whereSeparator: \.isWhitespace).map { normalized(String($0)) }
    let cutoff = now.addingTimeInterval(-90 * 86_400)
    let phrase = terms.joined(separator: " ")
    // Parse and fold each eligible address once. Include decoded path
    // components in relevance, so a matching career-page path can rank first.
    func relevance(_ address: String, title: String?, validated: Bool = false) -> Int? {
        guard let url = URL(string: address), validated || browserHistoryAddress(url) == address else { return nil }
        let full = normalized(address.removingPercentEncoding ?? address)
        let name = normalized(title ?? (url.host ?? address))
        guard terms.allSatisfy({ full.contains($0) || name.contains($0) }) else { return nil }
        guard !phrase.isEmpty else { return 0 }
        let host = normalized(url.host ?? "")
        let path = normalized(url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        let primary = [name, host, full]
        if primary.contains(phrase) { return 0 }
        if primary.contains(where: { $0.hasPrefix(phrase) }) { return 1 }
        if path == phrase { return 2 }
        return path.hasPrefix(phrase) ? 3 : 4
    }
    var seen = Set<String>()
    var result: [BrowserAddressSuggestion] = []
    func append(_ address: String, title: String, bookmark: Bool) {
        guard result.count < limit, seen.insert(address).inserted else { return }
        result.append(BrowserAddressSuggestion(url: address, title: title, isBookmark: bookmark))
    }
    // Use the canonical pinned winner even if a discarded legacy title matches.
    var rankedBookmarks: [(index: Int, item: BrowserBookmark, rank: Int)] = []
    for (index, item) in openableBrowserBookmarks(bookmarks).enumerated() {
        guard let rank = relevance(item.url, title: item.name, validated: true) else { continue }
        let candidate = (index, item, rank)
        insertBrowserSuggestionCandidate(candidate, into: &rankedBookmarks, limit: limit) {
            if $0.item.isPinned != $1.item.isPinned { return $0.item.isPinned }
            if $0.rank != $1.rank { return $0.rank < $1.rank }
            return $0.index < $1.index
        }
    }
    for entry in rankedBookmarks {
        let item = entry.item
        append(item.url, title: item.name, bookmark: true)
        if result.count == limit { return result }
    }
    var historySeen = seen
    var rankedHistory: [(item: BrowserHistoryEntry, rank: Int)] = []
    for entry in history {
        guard entry.visited >= cutoff, entry.visited <= now,
              historySeen.insert(entry.url).inserted,
              let rank = relevance(entry.url, title: nil) else { continue }
        let candidate = (entry, rank)
        insertBrowserSuggestionCandidate(candidate, into: &rankedHistory, limit: max(0, limit - result.count)) {
            if $0.rank != $1.rank { return $0.rank < $1.rank }
            return $0.item.visited == $1.item.visited ? $0.item.url < $1.item.url : $0.item.visited > $1.item.visited
        }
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
