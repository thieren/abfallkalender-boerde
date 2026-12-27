import XCTest
@testable import AbfallCore

final class AddressStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var legacySuiteName: String!
    private var legacyDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "AddressStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        legacySuiteName = "AddressStoreLegacyTests-\(UUID().uuidString)"
        legacyDefaults = UserDefaults(suiteName: legacySuiteName)
    }

    override func tearDown() {
        if let suiteName {
            defaults.removePersistentDomain(forName: suiteName)
        }
        if let legacySuiteName {
            legacyDefaults.removePersistentDomain(forName: legacySuiteName)
        }
        defaults = nil
        suiteName = nil
        legacyDefaults = nil
        legacySuiteName = nil
        super.tearDown()
    }

    func testUserDefaultsAddressStoreSaveLoadAndClear() {
        let store = UserDefaultsAddressStore(defaults: defaults)
        let expected = AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2")

        store.save(expected)
        XCTAssertEqual(store.load(), expected)

        store.clear()
        XCTAssertNil(store.load())
    }

    func testUserDefaultsDisplayPreferencesStoreSaveAndLoad() {
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults)
        let visible: Set<WasteType> = [.bioabfall, .papier]

        store.saveVisibleWasteTypes(visible)

        XCTAssertEqual(store.loadVisibleWasteTypes(), visible)
    }

    func testUserDefaultsDisplayPreferencesStoreIgnoresUnknownRawValues() {
        defaults.set(["bioabfall", "not-a-real-type"], forKey: SharedDefaults.visibleWasteTypesKey)
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults)

        XCTAssertEqual(store.loadVisibleWasteTypes(), [.bioabfall])
    }

    func testUserDefaultsDisplayPreferencesStoreDefaultDisplayModeRoundtrip() {
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults)

        store.saveDefaultDisplayMode("week")

        XCTAssertEqual(store.loadDefaultDisplayMode(), "week")
    }

    func testUserDefaultsDisplayPreferencesStoreShowsLegendRoundtrip() {
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults)

        store.saveShowsLegend(false)

        XCTAssertEqual(store.loadShowsLegend(), false)
    }

    func testUserDefaultsDisplayPreferencesStoreRemindersEnabledRoundtrip() {
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults)

        store.saveRemindersEnabled(true)

        XCTAssertEqual(store.loadRemindersEnabled(), true)
    }

    func testUserDefaultsDisplayPreferencesStoreReminderRulesRoundtrip() {
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults)
        let rules = [
            PickupReminderRule(dayOffset: 1, hour: 19, minute: 45),
            PickupReminderRule(dayOffset: 0, hour: 7, minute: 0)
        ]

        store.saveReminderRules(rules)

        XCTAssertEqual(store.loadReminderRules(), rules)
    }

    func testUserDefaultsAddressStoreMigratesFromLegacyDefaults() throws {
        let expected = AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2")
        let legacyData = try XCTUnwrap(try? JSONEncoder().encode(expected))
        legacyDefaults.set(legacyData, forKey: SharedDefaults.savedAddressKey)
        let store = UserDefaultsAddressStore(defaults: defaults, legacyDefaults: legacyDefaults)

        let loaded = store.load()

        XCTAssertEqual(loaded, expected)
        XCTAssertNotNil(defaults.data(forKey: SharedDefaults.savedAddressKey))
        XCTAssertNil(legacyDefaults.data(forKey: SharedDefaults.savedAddressKey))
    }

    func testUserDefaultsDisplayPreferencesStoreMigratesDefaultDisplayModeFromLegacyDefaults() {
        legacyDefaults.set("month", forKey: SharedDefaults.defaultDisplayModeKey)
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults, legacyDefaults: legacyDefaults)

        let loaded = store.loadDefaultDisplayMode()

        XCTAssertEqual(loaded, "month")
        XCTAssertEqual(defaults.string(forKey: SharedDefaults.defaultDisplayModeKey), "month")
        XCTAssertNil(legacyDefaults.string(forKey: SharedDefaults.defaultDisplayModeKey))
    }

    func testUserDefaultsDisplayPreferencesStoreMigratesShowsLegendFromLegacyDefaults() {
        legacyDefaults.set(false, forKey: SharedDefaults.showLegendKey)
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults, legacyDefaults: legacyDefaults)

        let loaded = store.loadShowsLegend()

        XCTAssertEqual(loaded, false)
        XCTAssertEqual(defaults.object(forKey: SharedDefaults.showLegendKey) as? Bool, false)
        XCTAssertNil(legacyDefaults.object(forKey: SharedDefaults.showLegendKey))
    }

    func testUserDefaultsDisplayPreferencesStoreMigratesRemindersEnabledFromLegacyDefaults() {
        legacyDefaults.set(true, forKey: SharedDefaults.remindersEnabledKey)
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults, legacyDefaults: legacyDefaults)

        let loaded = store.loadRemindersEnabled()

        XCTAssertEqual(loaded, true)
        XCTAssertEqual(defaults.object(forKey: SharedDefaults.remindersEnabledKey) as? Bool, true)
        XCTAssertNil(legacyDefaults.object(forKey: SharedDefaults.remindersEnabledKey))
    }

    func testUserDefaultsDisplayPreferencesStoreMigratesReminderTimeFromLegacyDefaults() {
        legacyDefaults.set(17, forKey: SharedDefaults.reminderHourKey)
        legacyDefaults.set(30, forKey: SharedDefaults.reminderMinuteKey)
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults, legacyDefaults: legacyDefaults)

        let loaded = store.loadReminderRules()

        XCTAssertEqual(loaded?.count, 1)
        XCTAssertEqual(loaded?.first?.dayOffset, 1)
        XCTAssertEqual(loaded?.first?.hour, 17)
        XCTAssertEqual(loaded?.first?.minute, 30)
        XCTAssertNotNil(defaults.data(forKey: SharedDefaults.reminderRulesKey))
        XCTAssertNil(defaults.object(forKey: SharedDefaults.reminderHourKey))
        XCTAssertNil(defaults.object(forKey: SharedDefaults.reminderMinuteKey))
        XCTAssertNil(legacyDefaults.object(forKey: SharedDefaults.reminderHourKey))
        XCTAssertNil(legacyDefaults.object(forKey: SharedDefaults.reminderMinuteKey))
    }

    func testUserDefaultsDisplayPreferencesStoreMigratesReminderRulesDataFromLegacyDefaults() throws {
        let legacyRules = [
            PickupReminderRule(dayOffset: 1, hour: 18, minute: 0),
            PickupReminderRule(dayOffset: 0, hour: 7, minute: 0)
        ]
        let legacyData = try XCTUnwrap(try? JSONEncoder().encode(legacyRules))
        legacyDefaults.set(legacyData, forKey: SharedDefaults.reminderRulesKey)
        let store = UserDefaultsDisplayPreferencesStore(defaults: defaults, legacyDefaults: legacyDefaults)

        let loaded = store.loadReminderRules()

        XCTAssertEqual(loaded, legacyRules)
        XCTAssertNotNil(defaults.data(forKey: SharedDefaults.reminderRulesKey))
        XCTAssertNil(legacyDefaults.data(forKey: SharedDefaults.reminderRulesKey))
    }
}
