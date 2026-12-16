import Foundation

/// Narrow third-party resource rules. Never block top-level documents,
/// first-party requests, identity providers or generic application scripts.
public func applicationBrowserTrackerRulesJSON() -> String {
    let domains = ["doubleclick.net", "googlesyndication.com", "google-analytics.com",
                   "adservice.google.com", "scorecardresearch.com", "adnxs.com"]
    let rules: [[String: Any]] = domains.map { host in
        let escaped = host.replacingOccurrences(of: ".", with: "\\.")
        return [
            "trigger": [
                "url-filter": "^https?://([a-z0-9-]+\\.)*" + escaped + "([/:?]|$)",
                "load-type": ["third-party"],
                "resource-type": ["image", "script", "raw"]
            ],
            "action": ["type": "block"]
        ]
    }
    guard let data = try? JSONSerialization.data(withJSONObject: rules, options: [.sortedKeys]),
          let json = String(data: data, encoding: .utf8) else { return "[]" }
    return json
}
