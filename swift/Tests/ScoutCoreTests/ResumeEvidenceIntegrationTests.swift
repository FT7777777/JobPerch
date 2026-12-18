import XCTest
@testable import ScoutCore

final class ResumeEvidenceIntegrationTests: XCTestCase {
    func testResumeProfileDoesNotCreditSkillsOnlyBeingLearned() {
        let profile = resumeProfile("Currently learning Salesforce; used Excel for reports\nNo prior experience with Zendesk")
        XCTAssertTrue(profile.skills.contains { $0.caseInsensitiveCompare("Excel") == .orderedSame })
        XCTAssertFalse(profile.skills.contains { $0.caseInsensitiveCompare("Salesforce") == .orderedSame })
        XCTAssertFalse(profile.skills.contains { $0.caseInsensitiveCompare("Zendesk") == .orderedSame })
    }

    func testOneMissingRequiredToolPreventsAnOtherwiseNearPerfectMatch() {
        var profile = ResumeProfile()
        profile.categories = [Cat.service]
        profile.titleWords = ["customer", "service"]
        profile.skills = ["Excel", "Zendesk", "Microsoft Office", "Word", "Outlook", "HubSpot", "PowerPoint", "Customer service"]
        var job = Job(id: "resume-must-have", title: "Customer Service Representative", company: "Example")
        job.category = Cat.service
        job.degree = "No degree required"
        job.skills = profile.skills + ["Salesforce"]
        job.asks = ["Salesforce is required"]
        let required = matchJob(job, profile)
        XCTAssertLessThanOrEqual(required.percent, 79)
        XCTAssertTrue(required.gaps.contains { $0.contains("Stated required skills") })
        job.asks = ["Salesforce is preferred"]
        XCTAssertGreaterThan(matchJob(job, profile).percent, required.percent)
    }
}
