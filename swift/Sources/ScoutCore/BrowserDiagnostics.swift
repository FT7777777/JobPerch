import Foundation

/// Interpret only HTTP response codes, not the page's claims or text.
public func browserHTTPProblem(_ status: Int) -> String? {
    switch status {
    case 401: return "The website requires authentication (HTTP 401). Sign in or try your external browser."
    case 403: return "The website refused access (HTTP 403). Try the external browser or contact the employer."
    case 404: return "The website couldn’t find this application page (HTTP 404). Look for the listing on the employer’s careers page."
    case 408: return "The website timed out waiting for the request (HTTP 408). Try opening the page again."
    case 410: return "The website reports that this page was removed (HTTP 410). Check the employer’s careers page for a current listing."
    case 429: return "The website is limiting requests (HTTP 429). Wait before trying again."
    case 503: return "The website is temporarily unavailable (HTTP 503). Try again later."
    case 504: return "The website didn’t get a response in time (HTTP 504). Try again later."
    case 500...599: return "The website reported a server error (HTTP \(status)). Try again later."
    case 400...499: return "The website reported a request error (HTTP \(status)). Check the page or use your external browser."
    default: return nil
    }
}

/// Convert WebKit errors to display-safe diagnostics without exposing an address or form contents.
public struct BrowserNavigationFailure: Equatable, Sendable {
    public let message: String
    public let code: String
}

public func browserNavigationFailure(_ error: Error) -> BrowserNavigationFailure? {
    let ns = error as NSError
    if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return nil }
    let network = ns.domain == NSURLErrorDomain
    let message: String
    if network {
        switch ns.code {
        case NSURLErrorNotConnectedToInternet:
            message = "You’re offline. Reconnect to the internet, then retry."
        case NSURLErrorNetworkConnectionLost:
            message = "The internet connection was interrupted. Retry when connected."
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed:
            message = "The website address could not be found. Check the listing or look for it on the employer’s careers page."
        case NSURLErrorCannotConnectToHost:
            message = "The website could not be reached. Try again later or use your external browser."
        case NSURLErrorHTTPTooManyRedirects, NSURLErrorRedirectToNonExistentLocation:
            message = "The website kept redirecting or redirected to a missing page. Look for the listing on the employer’s careers page."
        case NSURLErrorTimedOut:
            message = "The website took too long to respond. Retry or use your external browser."
        case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasBadDate,
             NSURLErrorSecureConnectionFailed, NSURLErrorServerCertificateHasUnknownRoot,
             NSURLErrorServerCertificateNotYetValid:
            message = "A secure connection could not be established. Do not enter personal information until the site is safe."
        default: message = "The page could not be loaded. Retry or use your external browser."
        }
    } else {
        message = "The website could not be displayed. Retry or use your external browser."
    }
    return BrowserNavigationFailure(message: message, code: "\(network ? "Network error" : "Web page error") \(ns.code)")
}

private func browserDiagnosticFailureLabel(_ value: String?) -> String {
    guard let value else { return "None recorded" }
    if value == "Web content process stopped" || value == "Unsupported response" { return value }
    for prefix in ["Network error ", "Web page error "] where value.hasPrefix(prefix) {
        let number = String(value.dropFirst(prefix.count))
        if let code = Int(number), String(code) == number { return prefix + String(code) }
    }
    return "Unavailable"
}

/// Attribute a failed navigation to its eligible destination, not the page still on screen.
public func browserDiagnosticHost(current: URL?, failed: URL?) -> String? {
    guard let destination = failed ?? current, applicationBrowserURLAllowed(destination) else { return nil }
    return destination.host
}

/// This report deliberately excludes complete addresses, query parameters,
/// page titles, form contents, website storage and browsing history.
public func browserDiagnosticSummary(host: String?, status: Int?, failureCode: String?,
                                     privateSession: Bool, trackerProtection: Bool) -> String {
    let safeHost: String
    // An unsupported response can leave a safe recovery URL in the browser.
    // It is not evidence that the recovery site returned the response.
    if failureCode != "Unsupported response", let host,
       let normalized = browserUploadOriginHost(scheme: "https", host: host, port: 443) {
        safeHost = normalized
    } else { safeHost = "Unavailable" }
    let httpStatus = (failureCode == "Unsupported response" ? nil : status)
        .flatMap { (100...599).contains($0) ? String($0) : nil }
    return [
        "JobPerch browser \(AppInfo.version)",
        "Website host: \(safeHost)",
        "HTTP status: " + (httpStatus ?? "Unavailable"),
        "Failure: " + browserDiagnosticFailureLabel(failureCode),
        "Session: " + (privateSession ? "Private" : "Remembered"),
        "Tracker protection: " + (trackerProtection ? "On" : "Off")
    ].joined(separator: "\n")
}
