import XCTest
import ScoutCore

final class EmployerSafetyTests: XCTestCase {
    func testBrandInWrongDestination() {
        for link in ["https://amazon.jobs.example.org/apply", "https://example.org/amazon/jobs",
                     "https://amazon.jobs@example.org/", "https://amazon-hiring.example.org/",
                     "https://jobs.lever.co/other/amazon", "https://jobs.lever.co/amazon-support/1"] {
            XCTAssertNotNil(impersonation(company: "Amazon", applyLink: link), link)
        }
        XCTAssertNil(impersonation(company: "Amazon", applyLink: "https://www.amazon.jobs/en/jobs/123"))
    }

    func testTenantPosition() {
        XCTAssertTrue(linkMatchesCompany("https://boards.greenhouse.io/acme/jobs/1", "Acme LLC"))
        XCTAssertFalse(linkMatchesCompany("https://boards.greenhouse.io/other/jobs/acme", "Acme LLC"))
        XCTAssertFalse(linkMatchesCompany("https://example.org/?company=acme", "Acme"))
        XCTAssertTrue(linkMatchesCompany("https://careers.acmehealth.com/job/1", "Acme Health"))
        XCTAssertEqual(checkJob(text: "Apply here", link: "https://jobs.lever.co/other/amazon", company: "Amazon").verdict, .danger)
    }

    func testHighRiskRequests() {
        for message in ["Send us your verification code", "Forward me the OTP",
                        "Pay a fee to withdraw your earnings", "Transfer $250 to unlock your balance",
                        "Send us your verifi\u{200B}cation code"] {
            XCTAssertEqual(checkJob(text: message).verdict, .danger, message)
            XCTAssertFalse(scamCheck(title: "Assistant", desc: message, company: "Acme", pay: "", category: "", level: "relaxed").isEmpty)
        }
    }

    func testSafetyAdvice() {
        let warning = "Never send us your verification code. Do not pay a fee to withdraw your earnings."
        let result = scamScore(title: "Assistant", desc: warning, company: "Acme", pay: "", category: "")
        XCTAssertFalse(result.why.contains { $0.contains("private login") || $0.contains("release earnings") })
    }
}
