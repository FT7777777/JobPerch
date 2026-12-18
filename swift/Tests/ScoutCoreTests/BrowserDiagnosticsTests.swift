import Foundation
import XCTest
@testable import ScoutCore

final class BrowserDiagnosticsTests: XCTestCase {
    func testHTTPProblems() {
        for status in [200, 204, 302, 304] { XCTAssertNil(browserHTTPProblem(status)) }
        for status in [401, 403, 404, 408, 410, 429, 500, 503, 504] {
            XCTAssertTrue(browserHTTPProblem(status)?.contains(String(status)) == true)
        }
    }

    func testHTTPFailuresDistinguishMissingPagesFromTemporaryErrors() {
        XCTAssertTrue(browserHTTPProblem(404)?.contains("couldn’t find") == true)
        XCTAssertTrue(browserHTTPProblem(410)?.contains("page was removed") == true)
        XCTAssertTrue(browserHTTPProblem(408)?.contains("opening the page again") == true)
        XCTAssertTrue(browserHTTPProblem(503)?.contains("temporarily unavailable") == true)
        XCTAssertTrue(browserHTTPProblem(504)?.contains("Try again later") == true)
        XCTAssertFalse(browserHTTPProblem(404)?.contains("page was removed") == true)
    }

    func testNavigationFailuresNeverExposeUnderlyingDescriptionOrURL() {
        let secret = "https://example.org/submit?secret=private"
        let info: [String: Any] = [NSLocalizedDescriptionKey: secret, NSURLErrorFailingURLStringErrorKey: secret]
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut, userInfo: info)
        let issue = browserNavigationFailure(error)
        XCTAssertEqual(issue?.code, "Network error -1001")
        XCTAssertTrue(issue?.message.contains("too long") == true)
        XCTAssertFalse(issue?.message.contains(secret) == true)
        XCTAssertNil(browserNavigationFailure(NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled, userInfo: info)))
        XCTAssertNotNil(browserNavigationFailure(NSError(domain: "PrivateDomain", code: NSURLErrorCancelled, userInfo: info)))
        let cert = NSError(domain: NSURLErrorDomain, code: NSURLErrorServerCertificateHasUnknownRoot, userInfo: info)
        XCTAssertTrue(browserNavigationFailure(cert)?.message.contains("Do not enter personal information") == true)
    }

    func testCommonNetworkFailuresExplainWhatToTryWithoutExposingDetails() {
        let cases: [(Int, String)] = [
            (NSURLErrorNotConnectedToInternet, "offline"),
            (NSURLErrorNetworkConnectionLost, "interrupted"),
            (NSURLErrorCannotFindHost, "address could not be found"),
            (NSURLErrorDNSLookupFailed, "address could not be found"),
            (NSURLErrorCannotConnectToHost, "could not be reached"),
            (NSURLErrorHTTPTooManyRedirects, "redirecting"),
            (NSURLErrorRedirectToNonExistentLocation, "missing page")
        ]
        let privateDetail = "private-token-fixture"
        for (code, guidance) in cases {
            let error = NSError(domain: NSURLErrorDomain, code: code, userInfo: [NSLocalizedDescriptionKey: privateDetail])
            let failure = browserNavigationFailure(error)
            XCTAssertTrue(failure?.message.contains(guidance) == true)
            XCTAssertFalse(failure?.message.contains(privateDetail) == true)
            XCTAssertEqual(failure?.code, "Network error \(code)")
        }

        let sameCodeInAnotherDomain = NSError(domain: "UnrecognizedWebDomain", code: NSURLErrorCannotFindHost)
        XCTAssertFalse(browserNavigationFailure(sameCodeInAnotherDomain)?.message.contains("address could not be found") == true)
    }

    func testReportAllowsOnlyKnownFailureLabelsAndValidHTTPStatuses() {
        let report = browserDiagnosticSummary(host: "work.example.com", status: -1001,
                                              failureCode: "Network error -1001", privateSession: true, trackerProtection: true)
        XCTAssertTrue(report.contains("HTTP status: Unavailable"))
        XCTAssertTrue(report.contains("Failure: Network error -1001"))
        for value in ["Unsupported response", "Web content process stopped", "Web page error 101"] {
            let valid = browserDiagnosticSummary(host: nil, status: 503, failureCode: value,
                                                  privateSession: false, trackerProtection: false)
            XCTAssertTrue(valid.contains(value == "Unsupported response" ? "HTTP status: Unavailable" : "HTTP status: 503"))
            XCTAssertTrue(valid.contains("Failure: " + value))
        }
        let unsafe = browserDiagnosticSummary(host: nil, status: 700,
                                              failureCode: "Network error -1001 https://example.org/?token=hidden",
                                              privateSession: true, trackerProtection: false)
        XCTAssertTrue(unsafe.contains("Failure: Unavailable"))
        XCTAssertTrue(unsafe.contains("HTTP status: Unavailable"))
        XCTAssertFalse(unsafe.contains("token"))
    }

    func testReportsFailedSiteWithoutFallingBackToUnsafeDestination() {
        let current = URL(string: "https://jobs.example.com/listing")
        let failed = URL(string: "https://careers.example.org/apply?private=token")
        XCTAssertEqual(browserDiagnosticHost(current: current, failed: failed), "careers.example.org")
        XCTAssertNil(browserDiagnosticHost(current: current, failed: URL(string: "http://blocked.example.org")))
        XCTAssertEqual(browserDiagnosticHost(current: current, failed: nil), "jobs.example.com")
        XCTAssertNil(browserDiagnosticHost(current: nil, failed: URL(string: "https://127.0.0.1")))
    }

    func testUnsupportedResponseDoesNotBlameRecoverySiteOrStaleStatus() {
        let report = browserDiagnosticSummary(host: "careers.example.com", status: 200,
                                              failureCode: "Unsupported response", privateSession: true, trackerProtection: true)
        XCTAssertTrue(report.contains("Website host: Unavailable"))
        XCTAssertTrue(report.contains("HTTP status: Unavailable"))
        XCTAssertTrue(report.contains("Failure: Unsupported response"))
        XCTAssertFalse(report.contains("careers.example.com"))
    }

    func testSummaryDoesNotIncludeUnsafeHost() {
        let report = browserDiagnosticSummary(host: "example.com/path?secret=value", status: 403,
                                              failureCode: nil, privateSession: true, trackerProtection: false)
        XCTAssertFalse(report.contains("secret"))
        XCTAssertTrue(report.contains("403"))
        XCTAssertTrue(report.contains("Private"))
        let normal = browserDiagnosticSummary(host: "careers.example.com", status: 200,
                                              failureCode: nil, privateSession: false, trackerProtection: true)
        XCTAssertTrue(normal.contains("careers.example.com"))
    }
}
