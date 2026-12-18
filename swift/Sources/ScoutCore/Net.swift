import Foundation
import CryptoKit

public struct HTTPError: Error, LocalizedError {
    public let code: Int
    public var errorDescription: String? { "site answered \(code)" }
}
public struct ReplyError: Error, LocalizedError {
    public var errorDescription: String? { "unexpected reply from site" }
}

/// Network calls with retries, a browser-like user agent, and a 3-day cache for job detail pages.
public enum Net {
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 12
        c.timeoutIntervalForResource = 30
        c.httpMaximumConnectionsPerHost = 12
        c.waitsForConnectivity = false
        c.httpShouldUsePipelining = true
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()
    nonisolated(unsafe) public static var cacheDir: URL?
    static let detailTTL: TimeInterval = 72 * 3600

    public static func data(_ url: String, method: String = "GET", body: Data? = nil, headers: [String: String] = [:]) async throws -> Data {
        guard let u = URL(string: url) else { throw ReplyError() }
        var lastError: Error = ReplyError()
        var req = URLRequest(url: u)
        req.httpMethod = method
        req.httpBody = body
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json, text/html;q=0.9, */*;q=0.8", forHTTPHeaderField: "Accept")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        if body != nil { req.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        for attempt in 0..<2 {
            try Task.checkCancellation()
            do {
                let (d, resp) = try await session.data(for: req)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 200
                if code == 429 || code >= 500 {
                    lastError = HTTPError(code: code)
                    if attempt == 0 { try await Task.sleep(nanoseconds: 1_500_000_000) }
                    continue
                }
                if code >= 400 { throw HTTPError(code: code) }
                return d.count > 12 << 20 ? d.prefix(12 << 20) : d
            } catch let e as HTTPError {
                throw e
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                if attempt == 0 { try await Task.sleep(nanoseconds: 800_000_000) }
            }
        }
        throw lastError
    }

    public static func json(_ url: String, headers: [String: String] = [:]) async throws -> J {
        let d = try await data(url, headers: headers)
        guard let j = J(data: d) else { throw ReplyError() }
        return j
    }

    public static func postJSON(_ url: String, body: Any, headers: [String: String] = [:]) async throws -> J {
        let b = try JSONSerialization.data(withJSONObject: body)
        let d = try await data(url, method: "POST", body: b, headers: headers)
        guard let j = J(data: d) else { throw ReplyError() }
        return j
    }

    public static func text(_ url: String) async throws -> String {
        let d = try await data(url, headers: ["Accept": "text/html,application/xhtml+xml"])
        return String(decoding: d, as: UTF8.self)
    }

    // MARK: cache for detail pages (they rarely change)

    static func cacheFile(_ url: String) -> URL? {
        guard let dir = cacheDir else { return nil }
        return dir.appendingPathComponent(cacheDigest(url))
    }

    /// Same SHA-1 filenames as older versions, without 20 separate format calls.
    static func cacheDigest(_ url: String) -> String {
        let digits = Array("0123456789abcdef".utf8)
        var hex: [UInt8] = []
        hex.reserveCapacity(40)
        for byte in Insecure.SHA1.hash(data: Data(url.utf8)) {
            hex.append(digits[Int(byte >> 4)])
            hex.append(digits[Int(byte & 15)])
        }
        return String(decoding: hex, as: UTF8.self)
    }

    public static func cachedData(_ url: String, headers: [String: String] = [:], ttl: TimeInterval? = nil) async throws -> Data {
        try Task.checkCancellation()
        let file = cacheFile(url)
        if let file,
           let m = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           Date().timeIntervalSince(m) < (ttl ?? detailTTL),
           let d = try? Data(contentsOf: file), !d.isEmpty {
            return d
        }
        let d = try await data(url, headers: headers)
        // Atomic replacement prevents concurrent readers seeing a partial file.
        if let file, !d.isEmpty { try? d.write(to: file, options: .atomic) }
        return d
    }

    /// Cache a public feed only after checking its response structure. Preserve
    /// its actual data-fetch time so cached feeds never pretend to be newly retrieved.
    static func validatedCachedData(_ url: String, headers: [String: String], ttl: TimeInterval,
                                    validate: @Sendable (Data) -> Bool) async throws -> (Data, Date) {
        try Task.checkCancellation()
        let file = cacheFile(url)
        let now = Date()
        if let file, let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           modified <= now, now.timeIntervalSince(modified) < ttl,
           let bytes = try? Data(contentsOf: file), validate(bytes) {
            return (bytes, modified)
        }
        let bytes = try await data(url, headers: headers)
        guard validate(bytes) else { throw ReplyError() }
        let fetched = Date()
        if let file { try? bytes.write(to: file, options: .atomic) }
        return (bytes, fetched)
    }

    public static func cachedJSON(_ url: String, headers: [String: String] = [:]) async throws -> J {
        let d = try await cachedData(url, headers: headers)
        guard let j = J(data: d) else { throw ReplyError() }
        return j
    }

    public static func cachedText(_ url: String) async throws -> String {
        String(decoding: try await cachedData(url, headers: ["Accept": "text/html,application/xhtml+xml"]), as: UTF8.self)
    }

    /// Deletes cached pages older than the cache lifetime.
    public static func pruneCache() {
        guard let dir = cacheDir else { return }
        pruneCache(in: dir)
    }

    /// Explicit directory permits maintenance off the UI actor without consulting global cache state.
    public static func pruneCache(in dir: URL, now: Date = Date(), maxBytes: Int = 128 * 1024 * 1024) {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey]
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys)) else { return }
        let cutoff = now.addingTimeInterval(-detailTTL)
        var entries: [(url: URL, modified: Date, bytes: Int)] = []
        var total = 0
        for f in files {
            guard let values = try? f.resourceValues(forKeys: keys),
                  values.isRegularFile == true,
                  let attributes = try? fm.attributesOfItem(atPath: f.path),
                  let modified = attributes[.modificationDate] as? Date,
                  let bytes = (attributes[.size] as? NSNumber)?.intValue, bytes >= 0 else { continue }
            entries.append((f, modified, bytes))
            total += bytes
        }
        for item in entries.sorted(by: { $0.modified == $1.modified ? $0.url.path < $1.url.path : $0.modified < $1.modified }) {
            guard item.modified < cutoff || total > max(0, maxBytes) else { break }
            // Do not remove a file refreshed since the directory scan.
            guard let current = try? fm.attributesOfItem(atPath: item.url.path),
                  current[.modificationDate] as? Date == item.modified,
                  (current[.size] as? NSNumber)?.intValue == item.bytes else { continue }
            do { try fm.removeItem(at: item.url); total -= item.bytes } catch {}
        }
    }
}

/// Easy access to JSON from job sites: `j["jobs"][0]["title"].string`.
public struct J: @unchecked Sendable {
    public let v: Any?
    public init(_ v: Any?) { self.v = v }
    public init?(data: Data) {
        guard let o = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        v = o
    }
    public subscript(_ k: String) -> J { J((v as? [String: Any])?[k]) }
    public subscript(_ i: Int) -> J {
        guard let a = v as? [Any], i >= 0, i < a.count else { return J(nil) }
        return J(a[i])
    }
    public var array: [J] { (v as? [Any])?.map { J($0) } ?? [] }
    public var isArray: Bool { v is [Any] }
    public var dict: [String: J] { (v as? [String: Any])?.mapValues { J($0) } ?? [:] }
    public var exists: Bool { v != nil && !(v is NSNull) }
    /// Text value; numbers become text too.
    public var string: String {
        switch v {
        case let s as String: return s
        case let n as NSNumber: return CFGetTypeID(n) == CFBooleanGetTypeID() ? (n.boolValue ? "true" : "false") : n.stringValue
        default: return ""
        }
    }
    public var double: Double {
        switch v {
        case let n as NSNumber: return n.doubleValue
        case let s as String: return Double(s.replacingOccurrences(of: ",", with: "")) ?? 0
        default: return 0
        }
    }
    public var int: Int { Int(double) }
    public var bool: Bool {
        switch v {
        case let n as NSNumber: return n.boolValue
        case let s as String: return ["true", "1", "yes"].contains(s.lowercased())
        default: return false
        }
    }
    /// First non-empty string among several keys.
    public func first(_ keys: String...) -> String {
        for k in keys { let s = self[k].string; if !s.isEmpty { return s } }
        return ""
    }
}
