import XCTest
import ScoutCore

final class PayPeriodRegressionTests: XCTestCase {
    func testSharedThousandsSuffix() {
        XCTAssertEqual(parsePay("$80–100k"), "$80,000–$100,000/yr")
        XCTAssertEqual(parsePay("$72.5 to $90K per year"), "$72,500–$90,000/yr")
        XCTAssertEqual(parsePay("$18–$21/hr"), "$18–$21/hr")
        XCTAssertEqual(parsePay("$95–80k"), "")
    }

    func testUpperLimitsDoNotGuaranteePay() {
        for prefix in ["Maximum of", "Max:", "As much as", "Up to"] {
            let pay = parsePay(prefix + " $28/hr")
            XCTAssertEqual(pay, "Up to $28/hr")
            XCTAssertEqual(payHourly(pay), 0)
        }
    }

    func testPayPeriods() {
        XCTAssertEqual(formatPeriodRange(2000, 2500, period: "bi-weekly"), "$52,000–$65,000/yr")
        XCTAssertEqual(formatPeriodRange(0, 2500, period: "semi_monthly"), "Up to $60,000/yr")
        XCTAssertEqual(formatPeriodRange(200, 0, period: "Daily"), "$52,000/yr")
        XCTAssertEqual(formatPeriodRange(20, 25, period: "hr"), "$20–$25/hr")
        XCTAssertEqual(formatPeriodRange(1000, 0, period: "weekly"), "$52,000/yr")
    }
}
