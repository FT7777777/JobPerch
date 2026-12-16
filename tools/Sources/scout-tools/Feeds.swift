import Foundation

// Reading job feeds (RSS and Atom), even slightly broken ones, tag by tag, the same way the app does.

private let entities = ["nbsp": "#160", "rsquo": "#8217", "lsquo": "#8216", "rdquo": "#8221", "ldquo": "#8220", "ndash": "#8211",
                        "mdash": "#8212", "hellip": "#8230", "bull": "#8226", "copy": "#169", "reg": "#174", "trade": "#8482"]
private let reControl = Rx("[\\x00-\\x08\\x0b\\x0c\\x0e-\\x1f]")
private let reBareAmp = Rx("&(?!(?:amp|lt|gt|quot|apos|#[0-9]+|#x[0-9A-Fa-f]+);)")
private let entityRx: [(Rx, String)] = entities.map { (Rx("&\($0.key);", .caseInsensitive), "&\($0.value);") }

/// Removes control characters, turns HTML-only entities into numbers, and escapes bare ampersands.
func cleanXML(_ s: String) -> String {
    var t = reControl.replace(s, "")
    for (rx, rep) in entityRx { t = rx.replace(t, rep) }
    return reBareAmp.replace(t, "&amp;")
}

private let reItem = Rx("(?is)<(item|entry)\\b[^>]*>(.*?)</\\1\\s*>")
private let reTag = Rx("(?is)<([A-Za-z][\\w:.\\-]*)\\b([^>]*?)(?:/>|>(.*?)</\\1\\s*>)")
private let reCDATA = Rx("(?s)<!\\[CDATA\\[(.*?)\\]\\]>")

/// Each item's tags (both "job_listing:company" and "company") and their text.
func feedItems(_ s: String) -> [[String: String]] {
    var out: [[String: String]] = []
    for m in reItem.all(s) {
        var cur: [String: String] = [:]
        for t in reTag.all(m[2]) {
            var text = t[3]
            if let c = reCDATA.first(text) { text = c[1] }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let tag = t[1], local = tag.split(separator: ":").last.map(String.init) ?? tag
            if cur[tag] == nil { cur[tag] = text }
            if cur[local] == nil { cur[local] = text }
        }
        if !cur.isEmpty { out.append(cur) }
    }
    return out
}

/// Decodes the common entities in a feed's text.
func unescape(_ s: String) -> String {
    var t = s
    for (a, b) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&#39;", "'"), ("&#8217;", "’"), ("&#8211;", "–"), ("&#160;", " "), ("&amp;", "&")] {
        t = t.replacingOccurrences(of: a, with: b)
    }
    return t
}

/// A feed's item titles, and the tags its first items use.
func feedTitles(_ raw: String) -> (titles: [String], tags: [String], how: String) {
    let items = feedItems(cleanXML(raw))
    let tags = Set(items.prefix(3).flatMap { $0.keys }).sorted()
    return (items.map { unescape($0["title"] ?? "") }, tags, "loose")
}
