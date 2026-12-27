import XCTest
@testable import AbfallCore

final class WidgetSnapshotStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "WidgetSnapshotStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        if let suiteName {
            defaults.removePersistentDomain(forName: suiteName)
        }
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testSaveAndLoadSnapshot() {
        let pickups = [
            WastePickup(date: Date(timeIntervalSince1970: 1_767_523_200), type: .bioabfall, iconURL: URL(string: "https://example.com/bio.png")),
            WastePickup(date: Date(timeIntervalSince1970: 1_767_609_600), type: .papier, iconURL: nil)
        ]
        let updatedAt = Date(timeIntervalSince1970: 1_767_500_000)

        WidgetScheduleSnapshotStore.save(pickups: pickups, lastUpdated: updatedAt, defaults: defaults)
        let loaded = WidgetScheduleSnapshotStore.load(defaults: defaults)

        XCTAssertEqual(loaded?.lastUpdated, updatedAt)
        XCTAssertEqual(loaded?.pickups.count, 2)
        XCTAssertEqual(loaded?.pickups.first?.typeRawValue, WasteType.bioabfall.rawValue)
        XCTAssertEqual(loaded?.pickups.first?.iconURLString, "https://example.com/bio.png")
    }

    func testClearSnapshotRemovesStoredData() {
        WidgetScheduleSnapshotStore.save(
            pickups: [WastePickup(date: Date(), type: .restabfall, iconURL: nil)],
            lastUpdated: Date(),
            defaults: defaults
        )

        WidgetScheduleSnapshotStore.clear(defaults: defaults)

        XCTAssertNil(WidgetScheduleSnapshotStore.load(defaults: defaults))
    }
}
