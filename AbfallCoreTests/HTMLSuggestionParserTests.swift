import XCTest
@testable import AbfallCore

final class HTMLSuggestionParserTests: XCTestCase {
    func testParseSuggestionsExtractsEntries() {
        let html = """
        <ul>
          <li id = 'ort_10004' onClick='get_value("ort",10004,0)'>
            <span style='display:none;'>10004</span>
            <span style='display:none;'>0</span>
            <span>Musterstadt</span>
          </li>
          <li id = 'ort_1234' onClick='get_value("ort",1234,9)'>
            <span style='display:none;'>1234</span>
            <span style='display:none;'>9</span>
            <span>Barleben</span>
          </li>
        </ul>
        """

        let parser = KSBHTMLParser()
        let suggestions = parser.parseSuggestions(from: html)

        XCTAssertEqual(suggestions.count, 2)
        XCTAssertEqual(suggestions[0], SearchSuggestion(id: 10004, areaID: 0, label: "Musterstadt"))
        XCTAssertEqual(suggestions[1], SearchSuggestion(id: 1234, areaID: 9, label: "Barleben"))
    }
}
