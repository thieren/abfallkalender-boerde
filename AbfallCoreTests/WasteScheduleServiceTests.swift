import XCTest
@testable import AbfallCore

final class WasteScheduleServiceTests: XCTestCase {
    func testHouseNumberPrefixDoesNotSelectAnotherAddress() async {
        let client = MockFormPostingClient { fields in
            let label = fields["url"] == "3" ? "20" : fields["input"] ?? ""
            return "<ul><li><span>1</span><span>1</span><span>\(label)</span></li></ul>"
        }
        do {
            _ = try await KSBWasteScheduleService(client: client)
                .resolveAddress(AddressInput(city: "Ort", street: "Weg", houseNumber: "2"))
            XCTFail("Unexpected match")
        } catch {
            XCTAssertEqual(error as? WasteServiceError, .addressNotFound(field: "Hausnummer"))
        }
    }

    func testResolveAndFetchScheduleWithLiveFormatResponses() async throws {
        let client = MockFormPostingClient { fields in
            switch fields["url"] {
            case "0":
                return "<ul><li><span>10004</span><span>0</span><span>Musterstadt</span></li></ul>"
            case "2":
                return "<ul><li><span>10003</span><span>0</span><span>Musterweg</span></li></ul>"
            case "3":
                return "<ul><li><span>10001</span><span>10002</span><span>2</span></li></ul>"
            case "4":
                return """
                <div id='kalender'>
                    <h1 class = 'entsorgerfarbe_txt'>Entsorgungskalender 2026 - Musterstadt Musterweg 2</h1>
                    <div id = 'monat'><h1>Januar</h1>
                        <div id = 'tag' class = 'grayline '><div class = 'innerWrap'><div id = 'tag_nr'><p>15.</p></div><div id = 'tag_wochentag'><p>Do</p></div><div id='tag_tonnen'><div><img src = 'https://boerde.hausmuell.info/pdf/images/Icon_Hausmuell.png' title = 'Restabfall' alt = 'Restabfall'></div></div></div></div><!--### ende <div id = 'tag'> ###-->
                    </div><!--### ende <div id = 'monat'> ###-->
                </div>
                """
            default:
                XCTFail("Unexpected call with fields: \(fields)")
                return ""
            }
        }

        let service = KSBWasteScheduleService(client: client)
        let resolved = try await service.resolveAddress(AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))

        XCTAssertEqual(resolved.cityID, 10004)
        XCTAssertEqual(resolved.streetID, 10003)
        XCTAssertEqual(resolved.houseNumberID, 10001)
        XCTAssertEqual(resolved.areaID, 10002)

        let schedule = try await service.fetchSchedule(for: resolved)
        XCTAssertEqual(schedule.count, 1)
        XCTAssertEqual(schedule[0].type, .restabfall)
    }

    func testResolveAddressThrowsWhenCityNotFound() async {
        let client = MockFormPostingClient { _ in "<ul></ul>" }
        let service = KSBWasteScheduleService(client: client)

        do {
            _ = try await service.resolveAddress(AddressInput(city: "Unbekannt", street: "X", houseNumber: "1"))
            XCTFail("Expected to throw")
        } catch let error as WasteServiceError {
            XCTAssertEqual(error, .addressNotFound(field: "Ort"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}

private actor MockFormPostingClient: FormPostingClient {
    private let responder: @Sendable ([String: String]) -> String

    init(responder: @escaping @Sendable ([String: String]) -> String) {
        self.responder = responder
    }

    func postForm(to url: URL, fields: [String: String]) async throws -> String {
        responder(fields)
    }
}
