import XCTest
@testable import ScoutCore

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

    func testVerificationRequiresKnownEmployerDestination() {
        var job = Job(id: "1", title: "Support Specialist", company: "Amazon")
        job.url = "https://www.amazon.jobs/en/jobs/123"
        XCTAssertNotNil(verification(job))
        job.company = "Acme"
        XCTAssertNil(verification(job), "An unrelated brand domain cannot verify a company")
        job.company = "Amazon"
        for url in ["https://jobs.lever.co/amazon/123",
                    "https://amazon.jobs.example.org/123",
                    "https://amazon.jobs@example.org/123",
                    "http://amazon.jobs/123",
                    "https://amazon.jobs:8443/123"] {
            job.followUrl = url
            XCTAssertNil(verification(job), url)
        }
        job.followUrl = ""
        job.scamPts = 5
        XCTAssertNil(verification(job), "A genuine link must not override scam warnings")
    }

    func testHiringPlatformAloneCannotVerifyEmployer() {
        var job = Job(id: "2", title: "Support", company: "Acme")
        job.source = "Greenhouse"
        job.url = "https://boards.greenhouse.io/acme/jobs/1"
        XCTAssertNil(verification(job))
        job.followUrl = job.url
        XCTAssertNil(verification(job))
        job.source = "Remotive"
        job.followUrl = "https://careers.acme.com/jobs/1"
        XCTAssertNil(verification(job), "A matching domain name does not prove ownership")
    }

    func testHiddenDestinationWarnings() {
        for url in ["https://bit.ly/example", "https://tinyurl.com/example"] {
            let result = checkJob(text: "Support Specialist", link: url)
            XCTAssertEqual(result.verdict, .danger, url)
            XCTAssertTrue(result.redFlags.contains { $0.contains("shortened link") }, url)
        }
        for url in ["https://careers.acme.com:8443/jobs/1",
                    "https://127.0.0.1/job", "https://careers.internal/job"] {
            let result = checkJob(text: "Support Specialist", link: url)
            XCTAssertEqual(result.verdict, .caution, url)
            XCTAssertFalse(result.redFlags.isEmpty)
        }
        let result = checkJob(text: "Support Specialist",
                              link: "https://bit.ly.example.org/job")
        XCTAssertFalse(result.redFlags.contains { $0.contains("shortened link") })
    }
}
