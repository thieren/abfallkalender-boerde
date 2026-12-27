import XCTest
@testable import AbfallCore

@MainActor
final class HomeViewModelTests: XCTestCase {
    func testLocationSuggestionUsesOnlyProviderOptions() async {
        let now = Date(timeIntervalSince1970: 1_767_523_200) // 10.01.2026
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(
                city: "Musterstadt",
                cityID: 10004,
                street: "Musterweg",
                streetID: 10003,
                houseNumber: "2",
                houseNumberID: 10001,
                areaID: 10002
            ),
            schedule: [
                WastePickup(date: now.addingTimeInterval(-86_400), type: .restabfall, iconURL: nil),
                WastePickup(date: now.addingTimeInterval(86_400), type: .bioabfall, iconURL: nil)
            ],
            cities: [AddressOption(id: 10004, label: "Musterstadt", areaID: 0)],
            streets: [AddressOption(id: 10003, label: "Musterweg", areaID: 0)],
            houseNumbers: [AddressOption(id: 10001, label: "2", areaID: 10002)]
        )
        let store = InMemoryAddressStore()
        let viewModel = HomeViewModel(service: service, store: store, nowProvider: { now })
        await viewModel.prepareAddressSelection()
        _ = await viewModel.suggestAddress(city: "musterstadt", streetLine: "Musterweg 2")
        XCTAssertEqual(viewModel.selectedHouseNumberID, 10001)
        XCTAssertNil(store.savedAddress)
        _ = await viewModel.suggestAddress(city: "Musterstadt", streetLine: "Musterweg 20")
        XCTAssertNil(viewModel.selectedHouseNumberID)
        XCTAssertEqual(viewModel.selectedStreetID, 10003)
        _ = await viewModel.suggestAddress(city: "Musterstadt", streetLine: "")
        XCTAssertNil(viewModel.selectedStreetID)
        XCTAssertEqual(viewModel.selectedCityID, 10004)
    }

#if DEBUG
    func testHistoryPersistsLastTenAttempts() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = HomeViewModel.live()
        model.restoreHistory(from: defaults)
        for index in 0...10 { model.record(.manual, String(index)) }
        let restored = HomeViewModel.live()
        restored.restoreHistory(from: defaults)
        XCTAssertEqual(restored.history.count, 10)
        XCTAssertEqual(restored.history.first?.result, "10")
        XCTAssertEqual(restored.history.last?.result, "1")
    }
#endif

    func testSaveAndRefreshStoresAddressAndFiltersPastEntries() async {
        let now = Date(timeIntervalSince1970: 1_767_523_200) // 10.01.2026
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(
                city: "Musterstadt",
                cityID: 10004,
                street: "Musterweg",
                streetID: 10003,
                houseNumber: "2",
                houseNumberID: 10001,
                areaID: 10002
            ),
            schedule: [
                WastePickup(date: now.addingTimeInterval(-86_400), type: .restabfall, iconURL: nil),
                WastePickup(date: now.addingTimeInterval(86_400), type: .bioabfall, iconURL: nil)
            ],
            cities: [AddressOption(id: 10004, label: "Musterstadt", areaID: 0)],
            streets: [AddressOption(id: 10003, label: "Musterweg", areaID: 0)],
            houseNumbers: [AddressOption(id: 10001, label: "2", areaID: 10002)]
        )
        let store = InMemoryAddressStore()
        let viewModel = HomeViewModel(service: service, store: store, nowProvider: { now })

        viewModel.city = " Musterstadt "
        viewModel.street = " Musterweg "
        viewModel.houseNumber = " 2 "

        await viewModel.saveAndRefresh()

#if DEBUG
        XCTAssertEqual(viewModel.history.first?.source, .address)
        XCTAssertTrue(viewModel.history.first?.result.hasPrefix("Erfolgreich") == true)
#endif
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertEqual(viewModel.pickups.count, 1)
        XCTAssertEqual(viewModel.pickups.first?.type, .bioabfall)
        XCTAssertEqual(store.savedAddress, AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))
        XCTAssertNotNil(viewModel.lastUpdated)
        XCTAssertTrue(viewModel.hasSavedAddress)
    }

    func testRefreshWithMissingAddressShowsValidationError() async {
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [],
            streets: [],
            houseNumbers: []
        )
        let store = InMemoryAddressStore()
        let viewModel = HomeViewModel(service: service, store: store)

        await viewModel.refreshSchedule()

        XCTAssertEqual(viewModel.errorMessage, WasteServiceError.invalidAddress.localizedDescription)
        XCTAssertTrue(viewModel.pickups.isEmpty)
    }

    func testPrepareAddressSelectionRestoresSavedAddressIntoSelectors() async {
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [AddressOption(id: 10004, label: "Musterstadt", areaID: 0)],
            streets: [AddressOption(id: 10003, label: "Musterweg", areaID: 0)],
            houseNumbers: [AddressOption(id: 10001, label: "2", areaID: 10002)]
        )
        let store = InMemoryAddressStore(initial: AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))
        let viewModel = HomeViewModel(service: service, store: store)

        await viewModel.prepareAddressSelection()

        XCTAssertEqual(viewModel.selectedCityID, 10004)
        XCTAssertEqual(viewModel.selectedStreetID, 10003)
        XCTAssertEqual(viewModel.selectedHouseNumberID, 10001)
    }

    func testRefreshIgnoresURLErrorCancelled() async {
        let service = ThrowingWasteScheduleService(error: URLError(.cancelled))
        let store = InMemoryAddressStore(initial: AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))
        let viewModel = HomeViewModel(service: service, store: store)

        await viewModel.refreshSchedule()

        XCTAssertNil(viewModel.errorMessage)
        XCTAssertTrue(viewModel.pickups.isEmpty)
    }

    func testRefreshIgnoresNSErrorCancelled() async {
        let cancelledError = NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)
        let service = ThrowingWasteScheduleService(error: cancelledError)
        let store = InMemoryAddressStore(initial: AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))
        let viewModel = HomeViewModel(service: service, store: store)

        await viewModel.refreshSchedule()

        XCTAssertNil(viewModel.errorMessage)
        XCTAssertTrue(viewModel.pickups.isEmpty)
    }

    func testFilteredPickupsReflectVisibleWasteTypes() async {
        let now = Date(timeIntervalSince1970: 1_767_523_200)
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(
                city: "Musterstadt",
                cityID: 10004,
                street: "Musterweg",
                streetID: 10003,
                houseNumber: "2",
                houseNumberID: 10001,
                areaID: 10002
            ),
            schedule: [
                WastePickup(date: now.addingTimeInterval(86_400), type: .bioabfall, iconURL: nil),
                WastePickup(date: now.addingTimeInterval(172_800), type: .restabfall, iconURL: nil)
            ],
            cities: [AddressOption(id: 10004, label: "Musterstadt", areaID: 0)],
            streets: [AddressOption(id: 10003, label: "Musterweg", areaID: 0)],
            houseNumbers: [AddressOption(id: 10001, label: "2", areaID: 10002)]
        )

        let addressStore = InMemoryAddressStore(initial: AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))
        let viewModel = HomeViewModel(service: service, store: addressStore, nowProvider: { now })

        await viewModel.refreshSchedule()
        viewModel.setWasteTypeVisibility(.bioabfall, isVisible: false)

        XCTAssertEqual(viewModel.filteredPickups.count, 1)
        XCTAssertEqual(viewModel.filteredPickups.first?.type, .restabfall)
    }

    func testVisibleWasteTypesLoadedAndPersisted() {
        let preferencesStore = InMemoryDisplayPreferencesStore(initial: [.restabfall])
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [],
            streets: [],
            houseNumbers: []
        )
        let addressStore = InMemoryAddressStore()
        let viewModel = HomeViewModel(
            service: service,
            store: addressStore,
            displayPreferencesStore: preferencesStore
        )

        XCTAssertEqual(viewModel.visibleWasteTypes, [.restabfall])

        viewModel.setWasteTypeVisibility(.bioabfall, isVisible: true)
        XCTAssertTrue(preferencesStore.savedVisibleTypes.contains(.bioabfall))
    }

    func testClearSavedAddressResetsAddressAndLoadedSchedule() async {
        let now = Date(timeIntervalSince1970: 1_767_523_200)
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(
                city: "Musterstadt",
                cityID: 10004,
                street: "Musterweg",
                streetID: 10003,
                houseNumber: "2",
                houseNumberID: 10001,
                areaID: 10002
            ),
            schedule: [WastePickup(date: now.addingTimeInterval(86_400), type: .bioabfall, iconURL: nil)],
            cities: [AddressOption(id: 10004, label: "Musterstadt", areaID: 0)],
            streets: [AddressOption(id: 10003, label: "Musterweg", areaID: 0)],
            houseNumbers: [AddressOption(id: 10001, label: "2", areaID: 10002)]
        )
        let store = InMemoryAddressStore(initial: AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))
        let viewModel = HomeViewModel(service: service, store: store, nowProvider: { now })

        await viewModel.refreshSchedule()
        XCTAssertFalse(viewModel.pickups.isEmpty)

        viewModel.clearSavedAddress()

        XCTAssertFalse(viewModel.hasSavedAddress)
        XCTAssertEqual(viewModel.city, "")
        XCTAssertEqual(viewModel.street, "")
        XCTAssertEqual(viewModel.houseNumber, "")
        XCTAssertTrue(viewModel.pickups.isEmpty)
        XCTAssertNil(viewModel.lastUpdated)
        XCTAssertNil(store.load())
    }

    func testSaveSelectedAddressAndRefreshRequiresCompleteSelection() async {
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [AddressOption(id: 10004, label: "Musterstadt", areaID: 0)],
            streets: [AddressOption(id: 10003, label: "Musterweg", areaID: 0)],
            houseNumbers: [AddressOption(id: 10001, label: "2", areaID: 10002)]
        )
        let viewModel = HomeViewModel(service: service, store: InMemoryAddressStore())

        await viewModel.saveSelectedAddressAndRefresh()

        XCTAssertEqual(viewModel.addressSelectionError, "Bitte Ort, Straße und Hausnummer vollständig auswählen.")
        XCTAssertFalse(viewModel.hasSavedAddress)
    }

    func testPrepareAddressSelectionClearsDependentSelectionsWhenCityMissing() async {
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [AddressOption(id: 9999, label: "Barleben", areaID: 0)],
            streets: [AddressOption(id: 10003, label: "Musterweg", areaID: 0)],
            houseNumbers: [AddressOption(id: 10001, label: "2", areaID: 10002)]
        )
        let store = InMemoryAddressStore(initial: AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))
        let viewModel = HomeViewModel(service: service, store: store)

        await viewModel.prepareAddressSelection()

        XCTAssertNil(viewModel.selectedCityID)
        XCTAssertNil(viewModel.selectedStreetID)
        XCTAssertNil(viewModel.selectedHouseNumberID)
        XCTAssertTrue(viewModel.streetOptions.isEmpty)
        XCTAssertTrue(viewModel.houseNumberOptions.isEmpty)
    }

    func testHideAllAndShowAllWasteTypesUpdateVisibility() {
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [],
            streets: [],
            houseNumbers: []
        )
        let preferencesStore = InMemoryDisplayPreferencesStore()
        let viewModel = HomeViewModel(
            service: service,
            store: InMemoryAddressStore(),
            displayPreferencesStore: preferencesStore
        )

        viewModel.hideAllWasteTypes()
        XCTAssertTrue(viewModel.visibleWasteTypes.isEmpty)
        XCTAssertTrue(preferencesStore.savedVisibleTypes.isEmpty)

        viewModel.showAllWasteTypes()
        XCTAssertEqual(viewModel.visibleWasteTypes, Set(WasteType.allCases))
        XCTAssertEqual(preferencesStore.savedVisibleTypes, Set(WasteType.allCases))
    }

    func testVisibleWasteTypesFallbackToAllWhenStoreContainsEmptySet() {
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [],
            streets: [],
            houseNumbers: []
        )
        let viewModel = HomeViewModel(
            service: service,
            store: InMemoryAddressStore(),
            displayPreferencesStore: InMemoryDisplayPreferencesStore(initial: [])
        )

        XCTAssertEqual(viewModel.visibleWasteTypes, Set(WasteType.allCases))
    }

    func testRefreshFromPullToRefreshCoalescesConcurrentCalls() async {
        let now = Date(timeIntervalSince1970: 1_767_523_200)
        let service = CountingWasteScheduleService(
            resolved: ResolvedAddress(
                city: "Musterstadt",
                cityID: 10004,
                street: "Musterweg",
                streetID: 10003,
                houseNumber: "2",
                houseNumberID: 10001,
                areaID: 10002
            ),
            schedule: [WastePickup(date: now.addingTimeInterval(86_400), type: .bioabfall, iconURL: nil)],
            delayNanoseconds: 50_000_000
        )
        let viewModel = HomeViewModel(
            service: service,
            store: InMemoryAddressStore(initial: AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2")),
            nowProvider: { now }
        )

        async let first: Void = viewModel.refreshScheduleFromPullToRefresh()
        async let second: Void = viewModel.refreshScheduleFromPullToRefresh()
        _ = await (first, second)

        let callCount = await service.refreshCallCount
        XCTAssertEqual(callCount, 1)
        XCTAssertEqual(viewModel.pickups.count, 1)
    }

    func testDefaultDisplayModeLoadedAndPersisted() {
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [],
            streets: [],
            houseNumbers: []
        )
        let preferencesStore = InMemoryDisplayPreferencesStore(initialDefaultDisplayMode: "month")
        let viewModel = HomeViewModel(
            service: service,
            store: InMemoryAddressStore(),
            displayPreferencesStore: preferencesStore
        )

        XCTAssertEqual(viewModel.defaultDisplayModeRawValue, "month")

        viewModel.setDefaultDisplayModeRawValue("week")
        XCTAssertEqual(preferencesStore.savedDefaultDisplayModeRawValue, "week")
    }

    func testLegendVisibilityLoadedAndPersisted() {
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [],
            streets: [],
            houseNumbers: []
        )
        let preferencesStore = InMemoryDisplayPreferencesStore(initialShowsLegend: false)
        let viewModel = HomeViewModel(
            service: service,
            store: InMemoryAddressStore(),
            displayPreferencesStore: preferencesStore
        )

        XCTAssertFalse(viewModel.showsLegendInSchedule)

        viewModel.setShowsLegendInSchedule(true)
        XCTAssertEqual(preferencesStore.savedShowsLegend, true)
    }

    func testReminderSettingsLoadedAndPersisted() {
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(city: "", cityID: 0, street: "", streetID: 0, houseNumber: "", houseNumberID: 0, areaID: 0),
            schedule: [],
            cities: [],
            streets: [],
            houseNumbers: []
        )
        let preferencesStore = InMemoryDisplayPreferencesStore(
            initialRemindersEnabled: true,
            initialReminderRules: [PickupReminderRule(dayOffset: 1, hour: 20, minute: 15)]
        )
        let viewModel = HomeViewModel(
            service: service,
            store: InMemoryAddressStore(),
            displayPreferencesStore: preferencesStore
        )

        XCTAssertTrue(viewModel.remindersEnabled)
        XCTAssertEqual(viewModel.reminderRules.count, 1)
        XCTAssertEqual(viewModel.reminderRules.first?.dayOffset, 1)
        XCTAssertEqual(viewModel.reminderRules.first?.hour, 20)
        XCTAssertEqual(viewModel.reminderRules.first?.minute, 15)

        viewModel.setRemindersEnabled(false)
        guard let firstID = viewModel.reminderRules.first?.id else {
            XCTFail("Missing initial reminder rule.")
            return
        }
        viewModel.setReminderRuleTime(ruleID: firstID, hour: 6, minute: 30)
        viewModel.addReminderRule()

        XCTAssertEqual(preferencesStore.savedRemindersEnabled, false)
        XCTAssertEqual(preferencesStore.savedReminderRules.count, 2)
        let savedTuples = preferencesStore.savedReminderRules.map { ($0.dayOffset, $0.hour, $0.minute) }
        XCTAssertTrue(savedTuples.contains(where: { $0 == (1, 6, 30) }))
        XCTAssertTrue(savedTuples.contains(where: { $0 == (0, 7, 0) }))
    }

    func testRefreshScheduleUpdatesReminderSchedulerWhenEnabled() async {
        let now = Date(timeIntervalSince1970: 1_767_523_200)
        let service = MockWasteScheduleService(
            resolved: ResolvedAddress(
                city: "Musterstadt",
                cityID: 10004,
                street: "Musterweg",
                streetID: 10003,
                houseNumber: "2",
                houseNumberID: 10001,
                areaID: 10002
            ),
            schedule: [
                WastePickup(date: now.addingTimeInterval(86_400), type: .bioabfall, iconURL: nil)
            ],
            cities: [AddressOption(id: 10004, label: "Musterstadt", areaID: 0)],
            streets: [AddressOption(id: 10003, label: "Musterweg", areaID: 0)],
            houseNumbers: [AddressOption(id: 10001, label: "2", areaID: 10002)]
        )
        let preferencesStore = InMemoryDisplayPreferencesStore(
            initialRemindersEnabled: true,
            initialReminderRules: [PickupReminderRule(dayOffset: 1, hour: 19, minute: 0)]
        )
        let scheduler = ReminderSchedulerSpy()
        let viewModel = HomeViewModel(
            service: service,
            store: InMemoryAddressStore(initial: AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2")),
            displayPreferencesStore: preferencesStore,
            reminderScheduler: scheduler,
            nowProvider: { now }
        )

        await viewModel.refreshSchedule()
        await waitForReminderUpdates(scheduler, expectedCount: 1)

        let lastUpdate = await scheduler.lastUpdate()
        XCTAssertEqual(lastUpdate?.address, AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2"))
        XCTAssertEqual(lastUpdate?.pickups.count, 1)
        XCTAssertEqual(lastUpdate?.isEnabled, true)
        XCTAssertEqual(lastUpdate?.rules.count, 1)
        XCTAssertEqual(lastUpdate?.rules.first?.dayOffset, 1)
        XCTAssertEqual(lastUpdate?.rules.first?.hour, 19)
        XCTAssertEqual(lastUpdate?.rules.first?.minute, 0)
    }

    private func waitForReminderUpdates(_ scheduler: ReminderSchedulerSpy, expectedCount: Int) async {
        for _ in 0..<100 {
            if await scheduler.updateCount >= expectedCount {
                return
            }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("Timed out waiting for reminder scheduler updates.")
    }
}

private final class MockWasteScheduleService: WasteScheduleService, @unchecked Sendable {
    private let resolved: ResolvedAddress
    private let schedule: [WastePickup]
    private let cities: [AddressOption]
    private let streets: [AddressOption]
    private let houseNumbers: [AddressOption]

    init(
        resolved: ResolvedAddress,
        schedule: [WastePickup],
        cities: [AddressOption],
        streets: [AddressOption],
        houseNumbers: [AddressOption]
    ) {
        self.resolved = resolved
        self.schedule = schedule
        self.cities = cities
        self.streets = streets
        self.houseNumbers = houseNumbers
    }

    func loadCities() async throws -> [AddressOption] {
        cities
    }

    func loadStreets(cityID: Int) async throws -> [AddressOption] {
        streets
    }

    func loadHouseNumbers(cityID: Int, streetID: Int) async throws -> [AddressOption] {
        houseNumbers
    }

    func resolveAddress(_ address: AddressInput) async throws -> ResolvedAddress {
        resolved
    }

    func fetchSchedule(for address: ResolvedAddress) async throws -> [WastePickup] {
        schedule
    }
}

private final class InMemoryAddressStore: AddressStoring, @unchecked Sendable {
    private(set) var savedAddress: AddressInput?

    init(initial: AddressInput? = nil) {
        self.savedAddress = initial
    }

    func save(_ address: AddressInput) {
        savedAddress = address
    }

    func load() -> AddressInput? {
        savedAddress
    }

    func clear() {
        savedAddress = nil
    }
}

private actor ThrowingWasteScheduleService: WasteScheduleService {
    private let error: Error

    init(error: Error) {
        self.error = error
    }

    func loadCities() async throws -> [AddressOption] {
        []
    }

    func loadStreets(cityID: Int) async throws -> [AddressOption] {
        []
    }

    func loadHouseNumbers(cityID: Int, streetID: Int) async throws -> [AddressOption] {
        []
    }

    func resolveAddress(_ address: AddressInput) async throws -> ResolvedAddress {
        throw error
    }

    func fetchSchedule(for address: ResolvedAddress) async throws -> [WastePickup] {
        throw error
    }
}

private final class InMemoryDisplayPreferencesStore: DisplayPreferencesStoring, @unchecked Sendable {
    private let initialVisibleTypes: Set<WasteType>?
    private let initialDefaultDisplayModeRawValue: String?
    private let initialShowsLegend: Bool?
    private let initialRemindersEnabled: Bool?
    private let initialReminderRules: [PickupReminderRule]?
    private(set) var savedVisibleTypes: Set<WasteType>
    private(set) var savedDefaultDisplayModeRawValue: String?
    private(set) var savedShowsLegend: Bool?
    private(set) var savedRemindersEnabled: Bool?
    private(set) var savedReminderRules: [PickupReminderRule] = []

    init(
        initial: Set<WasteType>? = nil,
        initialDefaultDisplayMode: String? = nil,
        initialShowsLegend: Bool? = nil,
        initialRemindersEnabled: Bool? = nil,
        initialReminderRules: [PickupReminderRule]? = nil
    ) {
        self.initialVisibleTypes = initial
        self.initialDefaultDisplayModeRawValue = initialDefaultDisplayMode
        self.initialShowsLegend = initialShowsLegend
        self.initialRemindersEnabled = initialRemindersEnabled
        self.initialReminderRules = initialReminderRules
        self.savedVisibleTypes = initial ?? []
        self.savedDefaultDisplayModeRawValue = initialDefaultDisplayMode
        self.savedShowsLegend = initialShowsLegend
        self.savedRemindersEnabled = initialRemindersEnabled
        self.savedReminderRules = initialReminderRules ?? []
    }

    func saveVisibleWasteTypes(_ types: Set<WasteType>) {
        savedVisibleTypes = types
    }

    func loadVisibleWasteTypes() -> Set<WasteType>? {
        initialVisibleTypes
    }

    func saveDefaultDisplayMode(_ modeRawValue: String) {
        savedDefaultDisplayModeRawValue = modeRawValue
    }

    func loadDefaultDisplayMode() -> String? {
        initialDefaultDisplayModeRawValue
    }

    func saveShowsLegend(_ showsLegend: Bool) {
        savedShowsLegend = showsLegend
    }

    func loadShowsLegend() -> Bool? {
        initialShowsLegend
    }

    func saveRemindersEnabled(_ isEnabled: Bool) {
        savedRemindersEnabled = isEnabled
    }

    func loadRemindersEnabled() -> Bool? {
        initialRemindersEnabled
    }

    func saveReminderRules(_ rules: [PickupReminderRule]) {
        savedReminderRules = rules
    }

    func loadReminderRules() -> [PickupReminderRule]? {
        initialReminderRules
    }
}

private actor CountingWasteScheduleService: WasteScheduleService {
    private let resolved: ResolvedAddress
    private let schedule: [WastePickup]
    private let delayNanoseconds: UInt64
    private(set) var refreshCallCount = 0

    init(resolved: ResolvedAddress, schedule: [WastePickup], delayNanoseconds: UInt64) {
        self.resolved = resolved
        self.schedule = schedule
        self.delayNanoseconds = delayNanoseconds
    }

    func loadCities() async throws -> [AddressOption] { [] }
    func loadStreets(cityID: Int) async throws -> [AddressOption] { [] }
    func loadHouseNumbers(cityID: Int, streetID: Int) async throws -> [AddressOption] { [] }
    func resolveAddress(_ address: AddressInput) async throws -> ResolvedAddress {
        refreshCallCount += 1
        try await Task.sleep(nanoseconds: delayNanoseconds)
        return resolved
    }

    func fetchSchedule(for address: ResolvedAddress) async throws -> [WastePickup] {
        try await Task.sleep(nanoseconds: delayNanoseconds)
        return schedule
    }
}

private actor ReminderSchedulerSpy: PickupReminderScheduling {
    struct Update: Equatable {
        let address: AddressInput?
        let pickups: [WastePickup]
        let isEnabled: Bool
        let rules: [PickupReminderRule]
    }

    private(set) var updates: [Update] = []

    func updateSchedule(
        address: AddressInput?,
        pickups: [WastePickup],
        isEnabled: Bool,
        reminderRules: [PickupReminderRule]
    ) async {
        updates.append(
            Update(
                address: address,
                pickups: pickups,
                isEnabled: isEnabled,
                rules: reminderRules
            )
        )
    }

    var updateCount: Int {
        updates.count
    }

    func lastUpdate() -> Update? {
        updates.last
    }
}
