import XCTest
@testable import ScoutCore

final class JobSkillVocabularyTests: XCTestCase {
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
