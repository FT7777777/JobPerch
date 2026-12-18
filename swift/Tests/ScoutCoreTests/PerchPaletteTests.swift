import SwiftUI
import XCTest
@testable import ScoutCore

final class PerchPaletteTests: XCTestCase {
    func testBrandColorPairsClearFourPointFiveToOne() {
        XCTAssertGreaterThanOrEqual(contrast(PerchBrand.lightInk, PerchBrand.lightChip), 4.5)
        XCTAssertGreaterThanOrEqual(contrast(PerchBrand.darkInk, PerchBrand.darkChip), 4.5)
        XCTAssertGreaterThanOrEqual(contrast(0xFFFFFF, PerchBrand.lightFill), 4.5)
        XCTAssertGreaterThanOrEqual(contrast(0xFFFFFF, PerchBrand.darkFill), 4.5)
    }

    func testAppearanceOverridesAndSavedAccentKeysArePreserved() {
        XCTAssertEqual(perchAppearanceScheme("light"), .light)
        XCTAssertEqual(perchAppearanceScheme("dark"), .dark)
        XCTAssertEqual(perchAppearanceScheme("light", forceDark: true), .dark)
        XCTAssertNil(perchAppearanceScheme("system"))
        XCTAssertEqual(perchAccentName("ocean"), "Evergreen")
        XCTAssertEqual(Set(perchAccentOptions), Set(["ocean", "blue", "teal", "green", "mint", "cyan", "indigo"]))
        XCTAssertEqual(appAccent("blue", scheme: .dark), .blue)
        XCTAssertEqual(appAccent("mint", scheme: .light), .mint)
    }

    private func contrast(_ first: UInt32, _ second: UInt32) -> Double {
        let one = luminance(first), two = luminance(second)
        return (max(one, two) + 0.05) / (min(one, two) + 0.05)
    }

    private func luminance(_ rgb: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let value = Double((rgb >> shift) & 255) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }
}
