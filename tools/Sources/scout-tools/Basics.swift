import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Web

let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"

let session: URLSession = {
    let c = URLSessionConfiguration.default
    c.httpMaximumConnectionsPerHost = 8
    c.timeoutIntervalForResource = 120
    return URLSession(configuration: c)
}()

struct WebError: Error, CustomStringConvertible { let description: String }

/// Downloads a page as text. Posts `json` as a JSON body when given. Fails on HTTP errors, like Python's urlopen.
func get(_ url: String, json: Any? = nil, headers: [String: String] = [:], timeout: Double = 20) throws -> String {
    guard let u = URL(string: url) else { throw WebError(description: "bad address \(url)") }
    var r = URLRequest(url: u, timeoutInterval: timeout)
    r.setValue(userAgent, forHTTPHeaderField: "User-Agent")
    r.setValue("application/json, text/html;q=0.9, */*;q=0.8", forHTTPHeaderField: "Accept")
    for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
    if let json {
        r.httpMethod = "POST"
        r.httpBody = try JSONSerialization.data(withJSONObject: json)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    let done = DispatchSemaphore(value: 0)
    let box = ResultBox()
    session.dataTask(with: r) { data, response, error in
        if let error { box.result = .failure(error) }
        else if let h = response as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
            box.result = .failure(WebError(description: "HTTP \(h.statusCode)"))
        } else {
            box.result = .success(String(decoding: data ?? Data(), as: UTF8.self))
        }
        done.signal()
    }.resume()
    done.wait()
    return try box.result.get()
}

final class ResultBox: @unchecked Sendable { var result: Result<String, Error> = .failure(WebError(description: "no answer")) }

/// Downloads and reads JSON, or nil.
func jget(_ url: String, json: Any? = nil, headers: [String: String] = [:], timeout: Double = 20) -> Any? {
    guard let text = try? get(url, json: json, headers: headers, timeout: timeout) else { return nil }
    return try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])
}

/// The host name of an address, lowercased, without "www.".
func hostOf(_ url: String) -> String {
    let h = (URL(string: url)?.host ?? "").lowercased()
    return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
}

/// `relative` resolved against `base`, like urljoin.
func join(_ base: String, _ relative: String) -> String {
    URL(string: relative, relativeTo: URL(string: base))?.absoluteURL.absoluteString ?? relative
}

/// `?a=1&b=2`, encoded.
func query(_ items: [String: String]) -> String {
    var c = URLComponents()
    c.queryItems = items.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
    return c.percentEncodedQuery.map { "?" + $0 } ?? ""
}

func encode(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }

// MARK: - Text patterns

final class Rx: @unchecked Sendable {
    let re: NSRegularExpression
    init(_ pattern: String, _ options: NSRegularExpression.Options = []) {
        re = try! NSRegularExpression(pattern: pattern, options: options)
    }
    private func range(_ s: String) -> NSRange { NSRange(s.startIndex..., in: s) }
    func matches(_ s: String) -> Bool { re.firstMatch(in: s, range: range(s)) != nil }
    /// Every match: the whole match, then each group ("" when a group didn't take part).
    func all(_ s: String) -> [[String]] {
        re.matches(in: s, range: range(s)).map { m in
            (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
        }
    }
    func first(_ s: String) -> [String]? {
        guard let m = re.firstMatch(in: s, range: range(s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
    }
    func count(_ s: String) -> Int { re.numberOfMatches(in: s, range: range(s)) }
    func replace(_ s: String, _ template: String) -> String {
        re.stringByReplacingMatches(in: s, range: range(s), withTemplate: template)
    }
}

// MARK: - Loose JSON values (job board APIs all differ)

typealias J = [String: Any]

func str(_ v: Any?) -> String {
    switch v {
    case let s as String: return s
    case let n as NSNumber: return n.stringValue
    default: return ""
    }
}
func dict(_ v: Any?) -> J { v as? J ?? [:] }
func list(_ v: Any?) -> [Any] { v as? [Any] ?? [] }
func dicts(_ v: Any?) -> [J] { list(v).compactMap { $0 as? J } }
func int(_ v: Any?) -> Int {
    switch v {
    case let i as Int: return i
    case let n as NSNumber: return n.intValue
    case let s as String: return Int(s) ?? 0
    default: return 0
    }
}
/// Python's idea of true: a non-empty, non-zero, non-null value.
func truthy(_ v: Any?) -> Bool {
    switch v {
    case nil, is NSNull: return false
    case let b as Bool: return b
    case let n as NSNumber: return n.doubleValue != 0
    case let s as String: return !s.isEmpty
    case let a as [Any]: return !a.isEmpty
    case let d as J: return !d.isEmpty
    default: return true
    }
}
/// The first non-empty of several values, like `a or b` in Python.
func or(_ vs: Any?...) -> Any? { vs.first { truthy($0) } ?? nil }

func null(_ v: Any?) -> Any { v ?? NSNull() }

// MARK: - Files and dates

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)

func readJSON(_ path: String) -> Any? {
    guard let d = try? Data(contentsOf: root.appendingPathComponent(path)) else { return nil }
    return try? JSONSerialization.jsonObject(with: d)
}

func writeJSON(_ value: Any, _ path: String, pretty: Bool = true) {
    var opts: JSONSerialization.WritingOptions = [.sortedKeys, .withoutEscapingSlashes]
    if pretty { opts.insert(.prettyPrinted) }
    let url = root.appendingPathComponent(path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    var data = (try? JSONSerialization.data(withJSONObject: value, options: opts)) ?? Data()
    if pretty { data.append(contentsOf: Array("\n".utf8)) }
    try? data.write(to: url)
}

func today() -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
    return f.string(from: Date())
}

func nowStamp() -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
    return f.string(from: Date())
}

func log(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

// MARK: - Doing many things at once

/// `f` over `items`, `width` at a time, results in the same order.
func pmap<T, U>(_ items: [T], _ width: Int, _ f: @escaping (T) -> U) -> [U] {
    let out = Collector<U>(items.count)
    let slots = DispatchSemaphore(value: width)
    let group = DispatchGroup()
    let q = DispatchQueue(label: "pmap", attributes: .concurrent)
    for (i, x) in items.enumerated() {
        slots.wait()
        group.enter()
        q.async {
            out.set(i, f(x))
            slots.signal()
            group.leave()
        }
    }
    group.wait()
    return out.values
}

final class Collector<U>: @unchecked Sendable {
    private var items: [U?]
    private let lock = NSLock()
    init(_ n: Int) { items = Array(repeating: nil, count: n) }
    func set(_ i: Int, _ v: U) { lock.lock(); items[i] = v; lock.unlock() }
    var values: [U] { items.map { $0! } }
}

/// Keeps the first of each, in order.
func uniq<T: Hashable>(_ xs: [T]) -> [T] { var seen = Set<T>(); return xs.filter { seen.insert($0).inserted } }
