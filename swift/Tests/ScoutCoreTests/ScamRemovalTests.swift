import XCTest
@testable import ScoutCore

final class ScamRemovalTests: XCTestCase {
    func testCriticalRequestsBlockedFromTrustedAndDirectSources() {
        var settings = Settings()
        settings.requirePay = false
        settings.categories = Categories.all
        settings.trustCompanies = ["Acme"]
        settings.scamLevel = "relaxed"
        let context = ScanContext(settings: settings)
        var raw = Raw(id: "critical", title: "Customer Service Representative")
        raw.remote = true
        raw.workplace = "remote"
        raw.url = "https://example.com/jobs/1"
        for text in ["Send us your verification code", "Pay a fee to withdraw your earnings",
                     "Use your personal bank account to receive company payments",
                     "Send us the gift card redemption codes",
                     "Grant the recruiter remote access to your personal computer.",
                     "Send us your banking password", "Give the recruiter your current account login credentials",
                     "Please deposit our check and wire the difference back to us."] {
            raw.desc = text
            for board in [true, false] {
                let result = evaluate(raw, company: "Acme", saved: true, sc: context, settings: settings, isBoard: board)
                XCTAssertNil(result.0)
                XCTAssertTrue(result.1.hasPrefix("possible scam:"), result.1)
            }
        }
        raw.desc = "Answer customer questions from home."
        XCTAssertNotNil(evaluate(raw, company: "Acme", saved: true, sc: context, settings: settings, isBoard: false).0)
    }

    func testNormalEquipmentAndSafetyNoticesAreNotCriticalScams() {
        let title = "Customer Service Representative"
        for text in ["We will send you a laptop and headset.",
                     "Never use your personal bank account to receive company payments.",
                     "We will never ask you to send us the gift card redemption codes.",
                     "Never give us remote control of your personal computer.",
                     "Never send us your banking password.",
                     "We will never ask you to share your banking password.",
                     "You will provide remote access support to company devices."] {
            let result = scamScore(title: title, desc: text, company: "Acme", pay: "", category: Cat.service)
            XCTAssertNil(criticalScamWarning(result.why), text)
            XCTAssertFalse(result.why.contains("equipment payment setup"), text)
        }
        let bad = scamScore(title: title, desc: "We will send you a check.", company: "Acme", pay: "", category: Cat.service)
        XCTAssertTrue(bad.why.contains("equipment payment setup"))
    }

    func testPageCheckRefusesUnsafeURLs() {
        for link in ["http://example.com", "https://localhost/jobs", "https://127.0.0.1/jobs", "https://user:pass@example.com/jobs", "https://bit.ly/example"] {
            XCTAssertNil(checkedJobPageAddress(link), link)
        }
        XCTAssertEqual(checkedJobPageAddress("example.com/jobs")?.host, "example.com")
    }

    func testManualCheckFlagsCredentialRequests() {
        let result = checkJob(text: "During your interview, send us your personal account password.", link: "", company: "Acme")
        XCTAssertTrue(result.redFlags.contains { $0.caseInsensitiveCompare(accountCredentialWarning) == .orderedSame })
        XCTAssertEqual(result.verdict, .danger)
    }

    func testManualCheckFlagsRecruiterRemoteAccessRequest() {
        let result = checkJob(
            text: "For the interview, give the recruiter remote control of your laptop.",
            link: "", company: "Acme"
        )
        // The UI capitalizes display messages; keep this independent of presentation.
        XCTAssertTrue(result.redFlags.contains { $0.caseInsensitiveCompare(remoteAccessWarning) == .orderedSame })
        XCTAssertEqual(result.verdict, .danger)
    }

    func testRejectedOldResultCannotReturnAfterPartialSearch() {
        let old = Job(id: "old", title: "Support Agent", company: "Acme")
        let other = Job(id: "other", title: "Claims Processor", company: "Acme")
        let approved = Job(id: "approved", title: "Support Agent", company: "Acme")
        let rejected: Set<String> = [resultSafetyKey(company: " ACME ", title: "Support Agent")]
        XCTAssertEqual(mergePartialResults([], previous: [old, other], rejected: rejected).map(\.id), ["other"])
        XCTAssertEqual(mergePartialResults([approved], previous: [old, other], rejected: rejected).map(\.id), ["approved", "other"])
    }

    func testCachedScamsAndExpiredJobsAreRemoved() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var job = Job(id: "cached", title: "Support Agent", company: "Acme")
        job.url = "https://example.com/jobs/1"
        XCTAssertNil(cachedResultIssue(job, now: now))
        job.snippet = "Pay a fee to withdraw your earnings"
        XCTAssertTrue(cachedResultIssue(job, now: now)?.hasPrefix("possible scam:") == true)
        job.snippet = "Use your personal bank account to process company payments"
        XCTAssertTrue(cachedResultIssue(job, now: now)?.hasPrefix("possible scam:") == true)
        job.snippet = "Email us the gift card PINs"
        XCTAssertTrue(cachedResultIssue(job, now: now)?.hasPrefix("possible scam:") == true)
        job.snippet = "This position has been filled."
        XCTAssertTrue(cachedResultIssue(job, now: now)?.hasPrefix("closed:") == true)
        job.snippet = ""
        job.closes = now.addingTimeInterval(-60)
        XCTAssertTrue(cachedResultIssue(job, now: now)?.hasPrefix("closed:") == true)
        job.closes = now.addingTimeInterval(3600)
        XCTAssertNil(cachedResultIssue(job, now: now))
    }

    func testResolvedDestinationsCannotHideUnsafeLinks() {
        for link in ["https://company.example@evil.example/apply",
                     "http://example.com/job", "https://example.com:8443/job", "",
                     "https://bit.ly/job", "https://bit.ly./job", "https://127.0.0.1/job",
                     "https://[::1]/job", "https://careers.internal/job", "https://localhost/job",
                     "https://forms.gle/123", "https://docs.google.com/forms/d/123",
                     "https://wa.me/123", "https://linktr.ee/acme"] {
            XCTAssertNotNil(unsafeApplicationLink(link), link)
        }
        for link in ["https://example.com:443/jobs/1",
                     "https://bit.ly.example.org/job", "https://jobs.lever.co/acme/1",
                     "https://careers.example.org/job?source=forms.gle"] {
            XCTAssertNil(unsafeApplicationLink(link), link)
        }
        var job = Job(id: "resolved", title: "Support", company: "Acme")
        job.url = "https://example.com/jobs/1"
        job.followUrl = "https://example.com@evil.example/"
        XCTAssertNotNil(cachedResultIssue(job, now: Date()))
        job.followUrl = "https://forms.gle/123"
        XCTAssertNotNil(cachedResultIssue(job, now: Date()))
    }

    func testUnsafeHostsBlockedFromTrustedSources() {
        var settings = Settings()
        settings.requirePay = false
        settings.categories = Categories.all
        settings.trustCompanies = ["Acme"]
        let context = ScanContext(settings: settings)
        var raw = Raw(id: "host", title: "Customer Service Representative")
        raw.remote = true
        raw.workplace = "remote"
        raw.desc = "Answer customer questions from home."
        for link in ["https://bit.ly/123", "https://192.168.1.2/apply", "https://forms.gle/123"] {
            raw.url = link
            for board in [true, false] {
                let result = evaluate(raw, company: "Acme", saved: true, sc: context, settings: settings, isBoard: board)
                XCTAssertNil(result.0, link)
                XCTAssertTrue(result.1.hasPrefix("possible scam:"), result.1)
            }
        }
    }
}
