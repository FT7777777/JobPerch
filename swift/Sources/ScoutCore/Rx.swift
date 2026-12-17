import Foundation

/// A small wrapper around NSRegularExpression with the same syntax the Go version used
/// (`(?i)` for case-insensitive, `\b` word boundaries).
public struct Rx: @unchecked Sendable {
    public let re: NSRegularExpression
    /// Lowercase words every match starts with, worked out from patterns like `(?i)\b(five9|genesys)…`.
    /// When none of them is in the text there can't be a match, so the slow search is skipped. Nil when unknown.
    public let hints: [String]?

    public init(_ pattern: String) {
        do { re = try NSRegularExpression(pattern: pattern) }
        catch { fatalError("bad pattern \(pattern): \(error)") }
        hints = Rx.deriveHints(pattern)
    }

    /// A pattern that can only match text containing at least one of `anyOf` (lowercase), so the search is
    /// skipped when none of them is there. List every word a match needs one of.
    public init(_ pattern: String, anyOf: [String]) {
        do { re = try NSRegularExpression(pattern: pattern) }
        catch { fatalError("bad pattern \(pattern): \(error)") }
        hints = anyOf.map { $0.lowercased() }
    }

    /// Like `matches`, but first looks for the pattern's hint words in `lower` (the same text, lowercased),
    /// which is much faster than searching when the answer is no.
    public func matches(_ s: String, lower: LowerText) -> Bool {
        if let h = hints, !h.contains(where: { lower.contains($0) }) { return false }
        return matches(s)
    }

    /// Text in the form the pattern engine reads directly. Make it once per posting, then run every pattern on it:
    /// plain Swift text would otherwise be converted again for each pattern.
    public static func prepare(_ s: String) -> String { NSString(string: s) as String }

    /// The words a match must start with: only for case-insensitive patterns that begin with one group of
    /// alternatives, like `(?i)\b(call center|contact center)…`. Each alternative's literal start must be 3+ letters.
    static func deriveHints(_ p: String) -> [String]? {
        var s = Substring(p)
        guard s.hasPrefix("(?i)") else { return nil }
        s = s.dropFirst(4)
        if s.hasPrefix("\\b") { s = s.dropFirst(2) }
        if s.hasPrefix("(?:") { s = s.dropFirst(3) } else if s.hasPrefix("(") && !s.hasPrefix("(?") { s = s.dropFirst(1) } else { return nil }
        var alts: [String] = [], cur = "", depth = 0, escaped = false, inClass = false
        var end: Substring.Index?
        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if escaped { cur.append(c); escaped = false }
            else if c == "\\" { cur.append(c); escaped = true }
            else if inClass { cur.append(c); if c == "]" { inClass = false } }
            else if c == "[" { cur.append(c); inClass = true }
            else if c == "(" { cur.append(c); depth += 1 }
            else if c == ")" {
                if depth == 0 { alts.append(cur); end = s.index(after: i); break }
                cur.append(c); depth -= 1
            }
            else if c == "|" && depth == 0 { alts.append(cur); cur = "" }
            else { cur.append(c) }
            i = s.index(after: i)
        }
        guard let end else { return nil }
        let rest = s[end...]
        // The group must be required ("(a|b)?" can be skipped) and the whole pattern can't be "(…)…|other".
        if let f = rest.first, "?*{".contains(f) { return nil }
        var d = 0, esc = false, cls = false
        for c in rest {
            if esc { esc = false; continue }
            if c == "\\" { esc = true } else if cls { if c == "]" { cls = false } } else if c == "[" { cls = true }
            else if c == "(" { d += 1 } else if c == ")" { d -= 1 } else if c == "|" && d == 0 { return nil }
        }
        var out: [String] = []
        for a in alts {
            let lit = leadingLiteral(a)
            if lit.count < 3 { return nil }
            out.append(lit.lowercased())
        }
        return out.isEmpty ? nil : out
    }

    /// The plain letters an alternative starts with: "athena(health|one)?" → "athena", "cashier'?s" → "cashier".
    static func leadingLiteral(_ a: String) -> String {
        let chars = Array(a)
        var lit = ""
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if "\\[](){}.*+?^$|".contains(c) { break }
            if i + 1 < chars.count, "?*{".contains(chars[i + 1]) { break }   // this letter is optional
            lit.append(c)
            i += 1
        }
        return lit
    }

    private func range(_ s: String) -> NSRange { NSRange(s.startIndex..<s.endIndex, in: s) }

    public func matches(_ s: String) -> Bool {
        re.firstMatch(in: s, range: range(s)) != nil
    }

    /// The whole first match, or nil.
    public func first(_ s: String) -> String? {
        guard let m = re.firstMatch(in: s, range: range(s)), let r = Range(m.range, in: s) else { return nil }
        return String(s[r])
    }

    /// Range of the first match (character offsets as String.Index).
    public func firstRange(_ s: String) -> Range<String.Index>? {
        guard let m = re.firstMatch(in: s, range: range(s)) else { return nil }
        return Range(m.range, in: s)
    }

    /// Capture groups of the first match; index 0 is the whole match. Missing groups are "".
    public func groups(_ s: String) -> [String]? {
        guard let m = re.firstMatch(in: s, range: range(s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            Range(m.range(at: i), in: s).map { String(s[$0]) } ?? ""
        }
    }

    /// Capture groups of every match.
    public func allGroups(_ s: String) -> [[String]] {
        re.matches(in: s, range: range(s)).map { m in
            (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
        }
    }

    public func all(_ s: String) -> [String] {
        // Whole matches do not need arrays of every capture group.
        re.matches(in: s, range: range(s)).map { match in
            Range(match.range, in: s).map { String(s[$0]) } ?? ""
        }
    }

    public func replace(_ s: String, with template: String) -> String {
        re.stringByReplacingMatches(in: s, range: range(s), withTemplate: template)
    }

    /// Splits like Go's Regexp.Split(s, -1).
    public func split(_ s: String) -> [String] {
        var out: [String] = []
        var last = s.startIndex
        for m in re.matches(in: s, range: range(s)) {
            guard let r = Range(m.range, in: s) else { continue }
            out.append(String(s[last..<r.lowerBound]))
            last = r.upperBound
        }
        out.append(String(s[last...]))
        return out
    }
}

/// The first `n` UTF-16 characters, ready for the pattern engine. Much faster than `prefix(n)` on long or
/// prepared text, which Swift walks one character at a time.
public func head(_ s: String, _ n: Int) -> String {
    let ns = s as NSString
    return ns.length <= n ? Rx.prepare(s) : ns.substring(to: n)
}

/// Text lowercased once, for quick "is this word in it at all?" checks before running patterns.
public struct LowerText: Sendable {
    public let lower: String
    public init(_ s: String) { var l = s.lowercased(); l.makeContiguousUTF8(); lower = l }
    /// A plain byte search (the text is lowercase; `word` must be too).
    public func contains(_ word: String) -> Bool {
        var w = word, h = lower
        return h.withUTF8 { hb in
            w.withUTF8 { wb in
                guard wb.count > 0, wb.count <= hb.count, let hp = hb.baseAddress, let wp = wb.baseAddress else { return wb.count == 0 }
                return memmem(hp, hb.count, wp, wb.count) != nil
            }
        }
    }
}

/// `kw("a", "b")` → case-insensitive `\b(a|b)`, like the Go helper.
func kw(_ words: String...) -> Rx { Rx("(?i)\\b(" + words.joined(separator: "|") + ")") }

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func prefixChars(_ n: Int) -> String { count <= n ? self : String(prefix(n)) }
}
