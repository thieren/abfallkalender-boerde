import XCTest
@testable import AbfallCore

final class AddressInputTests: XCTestCase {
    func testTrimmedRemovesLeadingAndTrailingWhitespace() {
        let input = AddressInput(city: " Musterstadt ", street: " Musterweg ", houseNumber: " 2 ")

        XCTAssertEqual(input.trimmed, AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))
    }

    func testIsCompleteReturnsFalseForWhitespaceOnlyFields() {
        let input = AddressInput(city: "  ", street: "Musterweg", houseNumber: "2")

        XCTAssertFalse(input.isComplete)
    }

    func testIsCompleteReturnsTrueForFilledFields() {
        let input = AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2")

        XCTAssertTrue(input.isComplete)
    }
}
