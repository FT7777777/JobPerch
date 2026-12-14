import Foundation

/// A small wrapper around NSRegularExpression with the same syntax the Go version used
/// (`(?i)` for case-insensitive, `\b` word boundaries).
public struct Rx: @unchecked Sendable {
    public let re: NSRegularExpression

    public init(_ pattern: String) {
        do { re = try NSRegularExpression(pattern: pattern) }
        catch { fatalError("bad pattern \(pattern): \(error)") }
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

    public func all(_ s: String) -> [String] { allGroups(s).map { $0[0] } }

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

/// `kw("a", "b")` → case-insensitive `\b(a|b)`, like the Go helper.
func kw(_ words: String...) -> Rx { Rx("(?i)\\b(" + words.joined(separator: "|") + ")") }

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func prefixChars(_ n: Int) -> String { count <= n ? self : String(prefix(n)) }
}
