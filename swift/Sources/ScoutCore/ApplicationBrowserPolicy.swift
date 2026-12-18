import Foundation

/// The embedded browser is deliberately restricted to public-looking HTTPS
/// destinations. This is syntactic screening, not DNS or identity verification.
public func applicationBrowserURLAllowed(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
          url.port == nil || url.port == 443,
          let raw = url.host?.lowercased() else { return false }
    let host = raw.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    let labels = host.split(separator: ".", omittingEmptySubsequences: false)
    let asciiLetters = Set("abcdefghijklmnopqrstuvwxyz")
    let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
    guard host.utf8.count <= 253, labels.count >= 2,
          let suffix = labels.last, suffix.contains(where: { asciiLetters.contains($0) }),
          !suffix.hasPrefix("0x"),
          labels.allSatisfy({ label in
              !label.isEmpty && label.utf8.count <= 63 &&
              label.first != "-" && label.last != "-" &&
              label.allSatisfy { allowed.contains($0) }
          }) else { return false }
    return !["localhost", "local", "internal", "home.arpa", "onion", "test", "invalid"].contains {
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
    let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !cleaned.isEmpty else { return "download" }
    let ext = (cleaned as NSString).pathExtension
    let suffix = !ext.isEmpty && ext.utf8.count <= 20 ? "." + ext : ""
    let stem = suffix.isEmpty ? cleaned : (cleaned as NSString).deletingPathExtension
    var shortened = ""
    for character in stem {
        if shortened.utf8.count + String(character).utf8.count + suffix.utf8.count > 180 { break }
        shortened.append(character)
    }
    let result = shortened.trimmingCharacters(in: .whitespacesAndNewlines)
    return (result.isEmpty ? "download" : result) + suffix
}


/// Accept a bare hostname or an explicit HTTPS address. Never interpret
/// another scheme, whitespace, or a backslash as an implicit web destination.
public func parsedApplicationBrowserAddress(_ text: String) -> URL? {
    let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !raw.isEmpty, !raw.contains("\\"),
          raw.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil else { return nil }
    let candidate = raw.lowercased().hasPrefix("https://") ? raw : "https://" + raw
    guard let url = URL(string: candidate), applicationBrowserURLAllowed(url) else { return nil }
    return url
}

/// An exact host comparison is intentionally conservative: a different host
/// is not necessarily unsafe, but the applicant should notice the change.
public func applicationBrowserHostChanged(from original: URL, to current: URL) -> Bool {
    guard let first = original.host?.lowercased(), let second = current.host?.lowercased() else { return true }
    return first.trimmingCharacters(in: CharacterSet(charactersIn: ".")) != second.trimmingCharacters(in: CharacterSet(charactersIn: "."))
}

public func applicationBrowserHasInternationalHost(_ url: URL) -> Bool {
    (url.host ?? "").lowercased().split(separator: ".").contains { $0.hasPrefix("xn--") }
}


/// Display only hostnames, not private URL paths, credentials, or tokens.
public struct BrowserSiteIdentity: Equatable, Sendable {
    public let originalHost: String?
    public let currentHost: String?
    public let hostChanged: Bool
    public let usesInternationalDomain: Bool
}

public func browserSiteIdentity(original: URL, current: URL) -> BrowserSiteIdentity {
    func shownHost(_ address: URL) -> String? {
        guard applicationBrowserURLAllowed(address) else { return nil }
        return address.host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }
    let start = shownHost(original)
    let now = shownHost(current)
    return BrowserSiteIdentity(originalHost: start, currentHost: now,
                               hostChanged: start != now,
                               usesInternationalDomain: now != nil && applicationBrowserHasInternationalHost(current))
}

/// Keep a short in-memory trail of committed top-level sites, without paths,
/// tokens, or repeated domains. This is independent of saved history.
public func updatedBrowserSiteTrail(_ hosts: [String], committedAddress: URL, limit: Int = 8) -> [String] {
    guard limit > 0 else { return [] }
    guard let host = browserSiteIdentity(original: committedAddress, current: committedAddress).currentHost else {
        return Array(hosts.suffix(limit))
    }
    // Revisiting a domain moves it to the most recent position.
    return Array(hosts.filter { $0 != host }.suffix(limit - 1)) + [host]
}

/// Open the original application in a separate nonpersistent session, not
/// the current page or its form request. Do not stack private companions.
public func privateApplicationCompanionAddress(original: URL, alreadyPrivate: Bool) -> URL? {
    guard !alreadyPrivate, applicationBrowserURLAllowed(original) else { return nil }
    return original
}

/// Separate windows require an eligible HTTPS destination and either an
/// explicit navigation action or the user's per-window opt-in.
public func applicationBrowserPopupAllowed(_ url: URL, userAction: Bool, allowScripts: Bool) -> Bool {
    if applicationBrowserBlankPopupAddress(url) { return allowScripts }
    return applicationBrowserURLAllowed(url) && (userAction || allowScripts)
}

/// Only the exact empty bootstrap page is supported. It is not a valid main
/// application address and is permitted solely inside an opted-in child.
public func applicationBrowserBlankPopupAddress(_ url: URL) -> Bool {
    url.absoluteString == "about:blank"
}


/// Never retry an unsafe reported URL. Prefer the actual failed HTTPS
/// destination, then the explicitly requested page, then the current page.
public func browserRecoveryAddress(reported: URL?, requested: URL?, current: URL) -> URL? {
    [reported, requested, Optional(current)].compactMap { $0 }.first(where: applicationBrowserURLAllowed)
}


/// An explicitly confirmed handoff is a URL only: there is no form request or
/// web-view state to transfer. Never substitute another site for a blocked address.
public struct BrowserFailureHandoff: Equatable, Sendable {
    public let address: URL
    public let host: String

    public var explanation: String {
        let base = "Open " + host + " in your external browser? JobPerch does not copy form fields or cookies. The external browser may use its own existing session."
        if browserExactAddressCopyPlan(address)?.requiresConfirmation == true {
            return base + " The link itself may contain private information."
        }
        return base
    }
}

public func browserFailureHandoff(knownAddress: URL?, privateSession: Bool) -> BrowserFailureHandoff? {
    guard let knownAddress,
          let host = browserSiteIdentity(original: knownAddress, current: knownAddress).currentHost else { return nil }
    // Do not send a potentially sensitive address out of a private web view.
    if privateSession, browserHistoryAddress(knownAddress) != knownAddress.absoluteString { return nil }
    return BrowserFailureHandoff(address: knownAddress, host: host)
}

/// Identify the actual requesting frame for a file picker, not just the
/// top-level page. Reject insecure and unsupported origins.
public func browserUploadOriginHost(scheme: String, host: String, port: Int) -> String? {
    guard scheme.lowercased() == "https", port == 0 || port == 443,
          !host.isEmpty else { return nil }
    var components = URLComponents()
    components.scheme = "https"
    components.host = host
    if port != 0 { components.port = port }
    guard let url = components.url, applicationBrowserURLAllowed(url) else { return nil }
    return url.host
}


/// Permit only a single explicit email recipient. Reject extra recipients,
/// attachments and unexpected mail headers. Subject/body may be prefilled
/// by the website; the user reviews them in their email client.
public func browserMailRecipient(_ url: URL) -> String? {
    guard url.scheme?.lowercased() == "mailto", url.absoluteString.utf8.count <= 4096,
          let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          parts.host == nil, parts.fragment == nil else { return nil }
    let recipient = parts.path
    let pieces = recipient.split(separator: "@", omittingEmptySubsequences: false)
    guard pieces.count == 2, !pieces[0].isEmpty,
          recipient.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
          !recipient.contains(","), !recipient.contains(";"), !recipient.contains("<"), !recipient.contains(">"),
          browserUploadOriginHost(scheme: "https", host: String(pieces[1]), port: 443) != nil else { return nil }
    var seen = Set<String>()
    for item in parts.queryItems ?? [] {
        let key = item.name.lowercased()
        guard ["subject", "body"].contains(key), seen.insert(key).inserted else { return nil }
        if key == "subject", let value = item.value,
           value.rangeOfCharacter(from: .controlCharacters) != nil { return nil }
    }
    return recipient
}


/// An opt-in applies to the exact eligible host, never a sibling subdomain.
public func applicationBrowserPopupPermissionHost(_ url: URL) -> String? {
    guard applicationBrowserURLAllowed(url) else { return nil }
    return url.host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
}

public func browserScriptPopupPermissionAllowed(authorizedHost: String?, scheme: String,
                                               host: String, port: Int, current: URL) -> Bool {
    guard let authorizedHost,
          applicationBrowserPopupPermissionHost(current) == authorizedHost,
          let source = browserUploadOriginHost(scheme: scheme, host: host, port: port) else { return false }
    return source.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) == authorizedHost
}


/// Separate user-opened links are GET-only. Never replay a submission or
/// transfer a request body from an unfinished application.
public func browserSeparateGETAllowed(url: URL, method: String?, hasBody: Bool) -> Bool {
    applicationBrowserURLAllowed(url) && method?.uppercased() == "GET" && !hasBody
}
