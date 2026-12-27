import XCTest
@testable import AbfallCore

final class WasteTypeTests: XCTestCase {
    func testSundayAcrossYearBoundarySkipsEmptySectionsAndDuplicateTypes() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let sunday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 27)))
        func pickup(_ offset: Int, _ type: WasteType) throws -> WastePickup {
            let date = try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: sunday))
            return WastePickup(date: date, type: type, iconURL: nil)
        }
        let items = try [pickup(9, .papier), pickup(-1, .papier), pickup(1, .papier), pickup(8, .bioabfall)]
        let sections = PickupCalendar.sections(items, now: sunday)
        XCTAssertEqual(sections.map(\.title), ["Nächste Woche", "Später"])
        XCTAssertEqual(sections.flatMap(\.pickups), [items[2], items[3]])
        XCTAssertTrue(PickupCalendar.sections([], now: sunday).isEmpty)
    }

    func testCalendarDaysAcrossSpringTimeChange() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 23)))
        for (offset, text) in ["heute", "morgen", "übermorgen", "in 3 Tagen"].enumerated() {
            let day = try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: start))
            XCTAssertEqual(PickupCalendar.relative(day, now: start, calendar: calendar), text)
        }
    }

    func testResolveUsesNormalizedTitle() {
        let resolved = WasteType.resolve(title: "Biöabfall", iconURL: "")

        XCTAssertEqual(resolved, .bioabfall)
    }

    func testResolveFallsBackToIconName() {
        let resolved = WasteType.resolve(title: "", iconURL: "https://example.com/Icon_Papier.png")

        XCTAssertEqual(resolved, .papier)
    }

    func testResolveReturnsUnknownForUnrecognizedInput() {
        let resolved = WasteType.resolve(title: "Sperrmuell", iconURL: "https://example.com/custom.png")

        XCTAssertEqual(resolved, .unknown)
    }
}

extension WasteTypeTests {
    func testLockScreenSwitchesAtNoonAndKeepsSimultaneousPickups() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: today))
        let noon = try XCTUnwrap(calendar.date(bySettingHour: 12, minute: 0, second: 0, of: today))
        let bio = WastePickup(date: today, type: .bioabfall, iconURL: nil)
        let paper = WastePickup(date: tomorrow, type: .papier, iconURL: nil)
        let waste = WastePickup(date: tomorrow, type: .restabfall, iconURL: nil)
        let entries = [paper, bio, waste, paper]
        XCTAssertEqual(PickupCalendar.nextDay(entries, now: noon.addingTimeInterval(-1)), [bio])
        XCTAssertEqual(PickupCalendar.nextDay(entries, now: noon), [paper, waste])
        XCTAssertTrue(PickupCalendar.nextDay([bio], now: noon).isEmpty)
    }
}
