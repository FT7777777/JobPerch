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
    for item in bookmarks {
        append(item.url, title: item.name, bookmark: true)
    }
    for item in history.sorted(by: { $0.visited > $1.visited }) where item.visited >= cutoff {
        append(item.url, title: URL(string: item.url)?.host ?? item.url, bookmark: false)
    }
    return result
}
