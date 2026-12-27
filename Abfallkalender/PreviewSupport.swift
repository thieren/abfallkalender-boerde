import Foundation

@MainActor
enum PreviewFactory {
    static let sampleAddress = AddressInput(city: "Musterstadt", street: "Musterweg", houseNumber: "2")

    static func makeHomeViewModel(savedAddress: AddressInput?) -> HomeViewModel {
        HomeViewModel(
            service: PreviewService(),
            store: PreviewAddressStore(initial: savedAddress),
            displayPreferencesStore: PreviewDisplayPreferencesStore(),
            nowProvider: Date.init
        )
    }

    static func makeHomeViewModel() -> HomeViewModel {
        makeHomeViewModel(savedAddress: sampleAddress)
    }
}

struct PreviewService: WasteScheduleService {
    // Deterministic mock data for SwiftUI previews.
    func loadCities() async throws -> [AddressOption] {
        [AddressOption(id: 10004, label: "Musterstadt", areaID: 0)]
    }

    func loadStreets(cityID: Int) async throws -> [AddressOption] {
        [AddressOption(id: 10003, label: "Musterweg", areaID: 0)]
    }

    func loadHouseNumbers(cityID: Int, streetID: Int) async throws -> [AddressOption] {
        [AddressOption(id: 10001, label: "2", areaID: 10002)]
    }

    func resolveAddress(_ address: AddressInput) async throws -> ResolvedAddress {
        ResolvedAddress(
            city: "Musterstadt",
            cityID: 10004,
            street: "Musterweg",
            streetID: 10003,
            houseNumber: "2",
            houseNumberID: 10001,
            areaID: 10002
        )
    }

    func fetchSchedule(for address: ResolvedAddress) async throws -> [WastePickup] {
        let now = Date()
        let day: TimeInterval = 86_400

        return [
            WastePickup(date: now.addingTimeInterval(day), type: .bioabfall, iconURL: nil),
            WastePickup(date: now.addingTimeInterval(day * 2), type: .papier, iconURL: nil),
            WastePickup(date: now.addingTimeInterval(day * 3), type: .restabfall, iconURL: nil),
            WastePickup(date: now.addingTimeInterval(day * 6), type: .leichtverpackung, iconURL: nil),
            WastePickup(date: now.addingTimeInterval(day * 10), type: .schadstoffmobil, iconURL: nil),
            WastePickup(date: now.addingTimeInterval(day * 16), type: .weihnachtsbaum, iconURL: nil)
        ]
    }
}

final class PreviewAddressStore: AddressStoring, @unchecked Sendable {
    private var address: AddressInput?

    init(initial: AddressInput?) {
        self.address = initial
    }

    func save(_ address: AddressInput) {
        self.address = address
    }

    func load() -> AddressInput? {
        address
    }

    func clear() {
        address = nil
    }
}

final class PreviewDisplayPreferencesStore: DisplayPreferencesStoring, @unchecked Sendable {
    private var types: Set<WasteType> = Set(WasteType.allCases)
    private var defaultDisplayModeRawValue = "list"
    private var showsLegend = true
    private var remindersEnabled = false
    private var reminderRules: [PickupReminderRule] = [.defaultRule]

    func saveVisibleWasteTypes(_ types: Set<WasteType>) {
        self.types = types
    }

    func loadVisibleWasteTypes() -> Set<WasteType>? {
        types
    }

    func saveDefaultDisplayMode(_ modeRawValue: String) {
        defaultDisplayModeRawValue = modeRawValue
    }

    func loadDefaultDisplayMode() -> String? {
        defaultDisplayModeRawValue
    }

    func saveShowsLegend(_ showsLegend: Bool) {
        self.showsLegend = showsLegend
    }

    func loadShowsLegend() -> Bool? {
        showsLegend
    }

    func saveRemindersEnabled(_ isEnabled: Bool) {
        remindersEnabled = isEnabled
    }

    func loadRemindersEnabled() -> Bool? {
        remindersEnabled
    }

    func saveReminderRules(_ rules: [PickupReminderRule]) {
        reminderRules = rules
    }

    func loadReminderRules() -> [PickupReminderRule]? {
        reminderRules
    }
}
