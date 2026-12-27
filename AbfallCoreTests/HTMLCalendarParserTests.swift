import XCTest
@testable import AbfallCore

final class HTMLCalendarParserTests: XCTestCase {
    func testMultipleYearsAndRepeatedNextYearHeading() {
        let next = sample.replacingOccurrences(of: "2026", with: "2027")
        let html = sample + "Entsorgungskalender 2027 - Vorschau" + next + next
        let pickups = KSBHTMLParser().parseCalendar(from: html)
        XCTAssertEqual(pickups.map { Calendar(identifier: .gregorian).component(.year, from: $0.date) },
                       [2026, 2026, 2026, 2027, 2027, 2027])
    }

        private let sample = """
        <div id='kalender'>
          <h1 class = 'entsorgerfarbe_txt'>Entsorgungskalender 2026 - Musterstadt Musterweg 2</h1>
          <div id = 'monat'><h1>Januar</h1>
            <div id = 'tag' class = 'grayline '><div class = 'innerWrap'><div id = 'tag_nr'><p>2.</p></div><div id = 'tag_wochentag'><p>Fr</p></div><div id='tag_tonnen'><div><img src = 'https://boerde.hausmuell.info/pdf/images/Icon_gelbersack.png' title = 'Leichtverpackung' alt = 'Leichtverpackung'></div></div></div></div><!--### ende <div id = 'tag'> ###-->
            <div id = 'tag' class = 'grayline '><div class = 'innerWrap'><div id = 'tag_nr'><p>14.</p></div><div id = 'tag_wochentag'><p>Mi</p></div><div id='tag_tonnen'><div><img src = 'https://boerde.hausmuell.info/pdf/images/Problemmuell.png' title = '' alt = ''></div></div></div></div><!--### ende <div id = 'tag'> ###-->
          </div><!--### ende <div id = 'monat'> ###-->
          <div id = 'monat'><h1>Februar</h1>
            <div id = 'tag' class = 'grayline '><div class = 'innerWrap'><div id = 'tag_nr'><p>6.</p></div><div id = 'tag_wochentag'><p>Fr</p></div><div id='tag_tonnen'><div><img src = 'https://boerde.hausmuell.info/pdf/images/Icon_Bio.png' title = 'Bioabfall' alt = 'Bioabfall'></div></div></div></div><!--### ende <div id = 'tag'> ###-->
          </div><!--### ende <div id = 'monat'> ###-->
        </div>
        """

    func testParseCalendarExtractsPickupDatesAndTypes() {
        let html = sample
        let parser = KSBHTMLParser()
        let pickups = parser.parseCalendar(from: html)

        XCTAssertEqual(pickups.count, 3)

        let calendar = Calendar(identifier: .gregorian)
        XCTAssertEqual(calendar.component(.year, from: pickups[0].date), 2026)
        XCTAssertEqual(calendar.component(.month, from: pickups[0].date), 1)
        XCTAssertEqual(calendar.component(.day, from: pickups[0].date), 2)
        XCTAssertEqual(pickups[0].type, .leichtverpackung)

        XCTAssertEqual(calendar.component(.day, from: pickups[1].date), 14)
        XCTAssertEqual(pickups[1].type, .schadstoffmobil)

        XCTAssertEqual(calendar.component(.month, from: pickups[2].date), 2)
        XCTAssertEqual(pickups[2].type, .bioabfall)
    }
}
