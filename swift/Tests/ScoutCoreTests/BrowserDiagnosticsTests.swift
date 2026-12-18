import XCTest
@testable import ScoutCore

final class BrowserDiagnosticsTests: XCTestCase {
    func testHTTPProblems() {
        for status in [200, 204, 302, 304] { XCTAssertNil(browserHTTPProblem(status)) }
        for status in [401, 403, 404, 410, 429, 500, 503] {
            XCTAssertTrue(browserHTTPProblem(status)?.contains(String(status)) == true)
        }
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

    func testClipboardSummaryIncludesOnlyRecognizedFailureCodes() {
        func report(_ failure: String?) -> String {
            browserDiagnosticSummary(host: "jobs.example.com", status: nil, failureCode: failure,
                                     privateSession: true, trackerProtection: true)
        }
        for code in ["Network error -1001", "Web page error 102", "Web content process stopped"] {
            XCTAssertTrue(report(code).contains("Failure: " + code))
        }
        XCTAssertTrue(report(nil).contains("Failure: None recorded"))
        let privateAddress = "https://jobs.example.com/apply?draft=sample"
        let unknown = report("Network error -1001 " + privateAddress)
        XCTAssertTrue(unknown.contains("Failure: Unavailable"))
        XCTAssertFalse(unknown.contains(privateAddress))
        XCTAssertTrue(report("Unexpected diagnostic detail").contains("Failure: Unavailable"))
    }

    func testSummaryDistinguishesHTTPStatusFromOtherErrorNumbers() {
        for status in [100, 200, 403, 599] {
            let report = browserDiagnosticSummary(host: nil, status: status, failureCode: nil,
                                                  privateSession: false, trackerProtection: true)
            XCTAssertTrue(report.contains("HTTP status: \(status)"))
        }
        for status in [nil, -1001, 0, 99, 600] as [Int?] {
            let report = browserDiagnosticSummary(host: nil, status: status, failureCode: "Network error -1001",
                                                  privateSession: false, trackerProtection: true)
            XCTAssertTrue(report.contains("HTTP status: Unavailable"))
            XCTAssertTrue(report.contains("Failure: Network error -1001"))
        }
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
