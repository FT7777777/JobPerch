import Foundation

// MARK: - What's new
//
// The release notes ship inside the app (CHANGELOG.md); after an update JobPerch shows what changed since
// the version you last used.

public struct ReleaseNotes: Sendable, Identifiable {
    public var id: String { version }
    public let version: String
    public let date: String
    /// Short lines, markdown bold removed; sub-points start with "  • ".
    public let lines: [String]
}

func versionParts(_ v: String) -> [Int] { v.split(separator: ".").map { Int($0) ?? 0 } }
/// Is version a newer than b? ("2.3.10" is newer than "2.3.9".)
public func versionIsNewer(_ a: String, than b: String) -> Bool {
    let x = versionParts(a), y = versionParts(b)
    for i in 0..<max(x.count, y.count) {
        let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
        if p != q { return p > q }
    }
    return false
}

/// Releases in a changelog, newest first.
public func parseChangelog(_ text: String) -> [ReleaseNotes] {
    var out: [ReleaseNotes] = []
    var version = "", date = "", lines: [String] = []
    func flush() { if !version.isEmpty { out.append(ReleaseNotes(version: version, date: date, lines: lines)) } }
    for raw in text.components(separatedBy: .newlines) {
        if raw.hasPrefix("## ") {
            flush()
            let head = raw.dropFirst(3).components(separatedBy: " — ")
            version = head.first?.trimmingCharacters(in: .whitespaces) ?? ""
            date = head.count > 1 ? head[1].trimmingCharacters(in: .whitespaces) : ""
            lines = []
            continue
        }
        guard !version.isEmpty else { continue }
        let plain = raw.replacingOccurrences(of: "**", with: "")
        let t = plain.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { continue }
        if plain.hasPrefix("  - ") || plain.hasPrefix("    - ") { lines.append("  • " + t.dropFirst(2)) }
        else if t.hasPrefix("- ") { lines.append(String(t.dropFirst(2))) }
        else { lines.append(t) }
    }
    flush()
    return out
}

/// Releases newer than `seen` and no newer than `current` (the newest `limit` of them).
public func releasesSince(_ seen: String, current: String, in all: [ReleaseNotes], limit: Int = 10) -> [ReleaseNotes] {
    Array(all.filter { versionIsNewer($0.version, than: seen) && !versionIsNewer($0.version, than: current) }.prefix(limit))
}

/// The release notes shipped with the app.
public func bundledReleaseNotes() -> [ReleaseNotes] {
    guard let u = ResourceFiles.url("CHANGELOG", "md"), let t = try? String(contentsOf: u, encoding: .utf8) else { return [] }
    return parseChangelog(t)
}
