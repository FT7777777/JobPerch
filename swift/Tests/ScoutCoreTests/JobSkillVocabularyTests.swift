import XCTest
@testable import ScoutCore

final class JobSkillVocabularyTests: XCTestCase {
    func testSkillExtractionDoesNotConfuseClinicalAMLWithBankingAML() {
        let clinical = findSkills("AML clinical research and leukemia patient care")
        XCTAssertFalse(clinical.contains("Anti-money laundering"))
        let finance = findSkills("Performed AML and KYC checks, investigated fraud investigations and card disputes.")
        XCTAssertTrue(finance.contains("Anti-money laundering"))
        XCTAssertTrue(finance.contains("Know your customer"))
        XCTAssertTrue(finance.contains("Fraud investigations"))
        XCTAssertTrue(finance.contains("Payment disputes"))
        XCTAssertFalse(finance.contains("Chargebacks"))
    }

    func testAliasesNormalizeWithoutInferringAdjacentSkills() {
        for (a, b) in [("MS Office", "Office 365"), ("Ｍicrosoft Excel", "Excel"),
                       ("contact-centre", "Call Center"), ("ＫＹＣ", "Know your customer"),
                       ("anti money laundering", "AML"), ("FNOL", "First notice of loss"),
                       ("card disputes", "Payment disputes")] {
            XCTAssertEqual(JobSkillVocabulary.key(a), JobSkillVocabulary.key(b), a)
        }
        for (a, b) in [("CRM", "Salesforce"), ("Excel", "Google Sheets"),
                       ("KYC", "AML"), ("Payment disputes", "Chargebacks")] {
            XCTAssertNotEqual(JobSkillVocabulary.key(a), JobSkillVocabulary.key(b), a)
        }
    }
}
