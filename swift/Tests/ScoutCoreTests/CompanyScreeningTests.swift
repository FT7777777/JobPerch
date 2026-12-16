import XCTest
@testable import ScoutCore

final class CompanyScreeningTests: XCTestCase {
    func testKnownEmployerAliasesAndLegalSuffixes() {
        XCTAssertNotNil(knownEmployer(named: " Concentrix, Inc. "))
        XCTAssertNotNil(knownEmployer(named: "CVS Health"))
        XCTAssertNotNil(knownEmployer(named: "UnitedHealth Group"))
        XCTAssertNil(knownEmployer(named: "Delta Dental"))
        XCTAssertNil(knownEmployer(named: "Target Marketing Solutions"))
        XCTAssertNotNil(impersonation(company: "Concentrix, Inc.", applyLink: "https://example.com/concentrix"))
        XCTAssertNil(impersonation(company: "Concentrix, Inc.", applyLink: "https://jobs.concentrix.com/job/1"))
        XCTAssertNil(impersonation(company: "TTEC", applyLink: "https://ttecjobs.com/jobs/1"))
    }

    func testKnownCompanyClaimBlockedInDirectFeed() {
        var settings = Settings()
        settings.requirePay = false
        settings.categories = Categories.all
        let context = ScanContext(settings: settings)
        var raw = Raw(id: "claim", title: "Customer Service Representative")
        raw.remote = true
        raw.desc = "Answer customer questions from home."
        raw.url = "https://example.com/concentrix"
        let result = evaluate(raw, company: "Concentrix", saved: true, sc: context, settings: settings, isBoard: false)
        XCTAssertNil(result.0)
        XCTAssertTrue(result.1.hasPrefix("possible scam:"))
        raw.url = "https://jobs.concentrix.com/jobs/1"
        XCTAssertNotNil(evaluate(raw, company: "Concentrix", saved: true, sc: context, settings: settings, isBoard: false).0)
    }

    func testAutomaticCompaniesPausedWithoutDeletingRecords() {
        var unsafe = Company(id: "auto", name: "Concentrix", group: "Found", url: "https://example.com/concentrix", origin: "auto")
        unsafe.atsUrl = unsafe.url
        let manual = Company(id: "manual", name: "Concentrix", group: "Mine", url: unsafe.url)
        let safe = Company(id: "safe", name: "TTEC", group: "Found", url: "https://ttecjobs.com", origin: "auto")
        var companies = [unsafe, manual, safe]
        XCTAssertEqual(quarantineAutomaticCompanies(&companies, now: Date()), 1)
        XCTAssertEqual(companies.count, 3)
        XCTAssertFalse(companies[0].enabled)
        XCTAssertTrue(companies[0].lastNote.hasPrefix("Paused for review:"))
        XCTAssertTrue(companies[1].enabled)
        XCTAssertTrue(companies[2].enabled)
        XCTAssertEqual(quarantineAutomaticCompanies(&companies, now: Date()), 0)
    }

    func testStoredImpersonationIsExcludedButUnresolvedBoardIsNotMisidentified() {
        var job = Job(id: "stored", title: "Support", company: "Concentrix")
        job.url = "https://example.com/board/1"
        XCTAssertNil(cachedResultIssue(job, now: Date()))
        job.followUrl = "https://example.com/concentrix"
        XCTAssertNotNil(cachedResultIssue(job, now: Date()))
        job.followUrl = "https://jobs.concentrix.com/job/1"
        XCTAssertNil(cachedResultIssue(job, now: Date()))
    }
}
