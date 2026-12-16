import Foundation

/// Interpret only HTTP response codes, not the page's claims or text.
public func browserHTTPProblem(_ status: Int) -> String? {
    switch status {
    case 401: return "The website requires authentication (HTTP 401). Sign in or try your external browser."
    case 403: return "The website refused access (HTTP 403). Try the external browser or contact the employer."
    case 404, 410: return "This application page is unavailable (HTTP \(status)). The link may have expired."
    case 429: return "The website is limiting requests (HTTP 429). Wait before trying again."
    case 500...599: return "The website reported a server error (HTTP \(status)). Try again later."
    case 400...499: return "The website reported a request error (HTTP \(status)). Check the page or use your external browser."
    default: return nil
    }
}

/// This report deliberately excludes complete addresses, query parameters,
/// page titles, form contents, website storage and browsing history.
public func browserDiagnosticSummary(host: String?, status: Int?, failureCode: String?,
                                     privateSession: Bool, trackerProtection: Bool) -> String {
    let safeHost: String
    if let host, let normalized = browserUploadOriginHost(scheme: "https", host: host, port: 443) {
        safeHost = normalized
    } else { safeHost = "Unavailable" }
    return [
        "JobPerch browser \(AppInfo.version)",
        "Website host: \(safeHost)",
        "HTTP status: " + (status.map { String($0) } ?? "Unavailable"),
        "Failure: " + (failureCode ?? "None recorded"),
        "Session: " + (privateSession ? "Private" : "Remembered"),
        "Tracker protection: " + (trackerProtection ? "On" : "Off")
    ].joined(separator: "\n")
}
