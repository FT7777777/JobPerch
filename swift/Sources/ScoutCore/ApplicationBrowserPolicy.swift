import Foundation

/// The embedded browser is deliberately restricted to public-looking HTTPS
/// destinations. This is syntactic screening, not DNS or identity verification.
public func applicationBrowserURLAllowed(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
          url.port == nil || url.port == 443,
          let raw = url.host?.lowercased() else { return false }
    let host = raw.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    guard host.contains("."), !host.contains(":"),
          let suffix = host.split(separator: ".").last, !suffix.allSatisfy({ $0.isNumber }) else { return false }
    return !["localhost", "local", "internal", "home.arpa"].contains {
        host == $0 || host.hasSuffix("." + $0)
    }
}

 
/// Server-provided filenames are untrusted. Use a single safe path component,
/// and keep the file's extension where possible without using hidden names.
public func safeApplicationDownloadName(_ suggested: String) -> String {
    let separators = CharacterSet(charactersIn: "/\\:").union(.controlCharacters)
    let name = suggested.components(separatedBy: separators).joined(separator: "_")
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .trimmingCharacters(in: CharacterSet(charactersIn: "."))
    return name.isEmpty ? "download" : String(name.prefix(180))
}
