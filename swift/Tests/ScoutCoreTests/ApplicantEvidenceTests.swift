import XCTest
@testable import ScoutCore

final class ApplicantEvidenceTests: XCTestCase {
    func testCheckAndSurplusTogetherAreRequired() {
        for text in [
            "Please deposit our check and wire the difference back to us.",
            "Cash the cashier's check, order the laptop and send us back the remaining money.",
            "We'll send you a check. Deposit the check, then transfer the extra funds to our vendor."
        ] {
            XCTAssertTrue(ApplicantEvidence.checkOverpaymentRequest(text), text)
        }
    }

    func testNormalHiringAndSafetyAdviceDoNotTriggerOverpaymentWarning() {
        for text in [
            "We'll send a laptop and reimburse you.",
            "Deposit the check to activate direct deposit.",
            "Handle refund requests and return the difference to customers.",
            "Never deposit a check and send the difference back to us.",
            "Deposit the check. Do not wire the extra money back."
        ] {
            XCTAssertFalse(ApplicantEvidence.checkOverpaymentRequest(text), text)
        }
    }

    func testLearningAndNegativeClausesAreNotPositiveResumeEvidence() {
        let text = """
        No prior experience with Salesforce or AWS
        Currently learning Python; use Excel for audits
        Not familiar with Workday, but use Zendesk
        """
        let actual = ApplicantEvidence.resumeSkillText(text)
        for term in ["Salesforce", "AWS", "Python", "Workday"] { XCTAssertFalse(actual.contains(term), term) }
        for term in ["Excel", "Zendesk"] { XCTAssertTrue(actual.contains(term), term) }
    }

    func testSeparatePositiveEvidenceStillCounts() {
        let text = """
        Not yet proficient with Salesforce.
        Used Salesforce to route support requests.
        """
        XCTAssertTrue(ApplicantEvidence.resumeSkillText(text).contains("Used Salesforce"))
        XCTAssertFalse(ApplicantEvidence.startsWithUnsupportedSkillClaim("Used Excel for billing"))
        XCTAssertTrue(ApplicantEvidence.startsWithUnsupportedSkillClaim("No experience in billing"))
    }

    func testRequiredSkillGapsLimitOnlyOtherwiseHighScores() {
        XCTAssertEqual(ApplicantEvidence.limitFit(95, missingRequired: true, relatedOnly: false), 79)
        XCTAssertEqual(ApplicantEvidence.limitFit(95, missingRequired: false, relatedOnly: true), 89)
        XCTAssertEqual(ApplicantEvidence.limitFit(65, missingRequired: true, relatedOnly: true), 65)
        XCTAssertEqual(ApplicantEvidence.limitFit(95, missingRequired: false, relatedOnly: false), 95)
    }
}
