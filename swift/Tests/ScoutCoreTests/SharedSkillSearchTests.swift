import XCTest
@testable import ScoutCore

final class SharedSkillSearchTests: XCTestCase {
    func testSkillScopeSupportsAliasesAndAvoidsFullPostingNormalization() {
        var job = Job(id: "skill-example", title: "Compliance Associate", company: "Example")
        job.skills = ["Know your customer", "Call center", "Payment disputes", "Excel"]
        func search(_ term: String) -> Bool {
            JobQuery(term).matches(job) { XCTFail("Do not load full posting text"); return "" }
        }

        XCTAssertTrue(search("skill:kyc"))
        XCTAssertTrue(search("skill:contact-centre"))
        XCTAssertTrue(search("skill:\"card disputes\""))
        XCTAssertTrue(search("skill:\"Microsoft Excel\""))
        XCTAssertTrue(search("skill:kyc|chargebacks"))
        XCTAssertFalse(search("-skill:kyc"))
        XCTAssertFalse(search("skill:chargebacks"))
        XCTAssertFalse(search("skill:aml"))
        XCTAssertFalse(canRefineJobQuery("skill:kyc", from: "skill:ky"))
    }

    func testResumeAndListingUseTheSameVocabulary() {
        let profile = resumeProfile("Investigated payment disputes and followed know-your-customer procedures.")
        var job = Job(id: "skill-resume", title: "Compliance Associate", company: "Example")
        job.skills = ["KYC", "Card disputes", "Chargebacks"]
        let fit = matchJob(job, profile)

        XCTAssertTrue(fit.good.contains { $0.contains("2 of 3") })
        XCTAssertTrue(fit.gaps.contains { $0.contains("Chargebacks") })
        XCTAssertFalse(profile.skills.contains("Chargebacks"))
    }
}
