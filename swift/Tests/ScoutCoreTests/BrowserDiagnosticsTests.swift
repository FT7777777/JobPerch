import XCTest
@testable import ScoutCore

final class BrowserDiagnosticsTests: XCTestCase {
    func testHTTPProblems() {
        for status in [200, 204, 302, 304] { XCTAssertNil(browserHTTPProblem(status)) }
        for status in [401, 403, 404, 410, 429, 500, 503] {
            XCTAssertTrue(browserHTTPProblem(status)?.contains(String(status)) == true)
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
