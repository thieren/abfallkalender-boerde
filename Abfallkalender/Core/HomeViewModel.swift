import Combine
import Foundation
import OSLog
#if canImport(WidgetKit)
import WidgetKit
#endif

public enum RefreshSource: String, Codable {
    case start = "App-Start"
    case manual = "Manuell"
    case address = "Adresse gespeichert"
    case background = "Hintergrund"
}

#if DEBUG
struct RefreshRecord: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let source: RefreshSource
    var result: String
}
#endif

@MainActor

public final class HomeViewModel: ObservableObject {
#if DEBUG
    @Published private(set) var history: [RefreshRecord] = []
    private var historyDefaults: UserDefaults?
    private static let historyKey = "debug.refresh.history"

    func restoreHistory(from defaults: UserDefaults) {
        historyDefaults = defaults
        if let data = defaults.data(forKey: Self.historyKey) {
            history = (try? JSONDecoder().decode([RefreshRecord].self, from: data)) ?? []
        }
    }

    @discardableResult
    func record(_ source: RefreshSource, _ result: String) -> UUID {
        let entry = RefreshRecord(date: Date(), source: source, result: result)
        history = [entry] + history.prefix(9)
        persistHistory()
        return entry.id
    }

    private func persistHistory() {
        historyDefaults?.set(try? JSONEncoder().encode(history), forKey: Self.historyKey)
    }
#endif
    @Published public var city: String = ""
    @Published public var street: String = ""
    @Published public var houseNumber: String = ""

    @Published public private(set) var savedAddress: AddressInput?

    @Published public private(set) var cityOptions: [AddressOption] = []
    @Published public private(set) var streetOptions: [AddressOption] = []
    @Published public private(set) var houseNumberOptions: [AddressOption] = []

    @Published public var selectedCityID: Int?
    @Published public var selectedStreetID: Int?
    @Published public var selectedHouseNumberID: Int?

    @Published public private(set) var isLoadingCities = false
    @Published public private(set) var isLoadingStreets = false
    @Published public private(set) var isLoadingHouseNumbers = false

    @Published public private(set) var pickups: [WastePickup] = []
    @Published public private(set) var visibleWasteTypes: Set<WasteType> = Set(WasteType.allCases)
    @Published public private(set) var defaultDisplayModeRawValue: String = "list"
    @Published public private(set) var showsLegendInSchedule = true
    @Published public private(set) var remindersEnabled = false
    @Published public private(set) var reminderRules: [PickupReminderRule] = [.defaultRule]
    @Published public private(set) var isLoading = false
    @Published public private(set) var lastUpdated: Date?
    @Published public var errorMessage: String?
    @Published public var addressSelectionError: String?

    private let service: WasteScheduleService
    private let store: AddressStoring
    private let displayPreferencesStore: DisplayPreferencesStoring
    private let reminderScheduler: any PickupReminderScheduling
    private let nowProvider: () -> Date
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.Abfallkalender", category: "HomeViewModel")
    private var isRestoringSelection = false
    private var pullToRefreshTask: Task<Void, Never>?
    private var reminderUpdateTask: Task<Void, Never>?

    public convenience init(
        service: WasteScheduleService,
        store: AddressStoring,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.init(
            service: service,
            store: store,
            displayPreferencesStore: DefaultDisplayPreferencesStore(),
            reminderScheduler: NoopPickupReminderScheduler(),
            nowProvider: nowProvider
        )
    }

    public convenience init(
        service: WasteScheduleService,
        store: AddressStoring,
        reminderScheduler: any PickupReminderScheduling,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.init(
            service: service,
            store: store,
            displayPreferencesStore: DefaultDisplayPreferencesStore(),
            reminderScheduler: reminderScheduler,
            nowProvider: nowProvider
        )
    }

    public init(
        service: WasteScheduleService,
        store: AddressStoring,
        displayPreferencesStore: DisplayPreferencesStoring,
        reminderScheduler: any PickupReminderScheduling,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.service = service
        self.store = store
        self.displayPreferencesStore = displayPreferencesStore
        self.reminderScheduler = reminderScheduler
        self.nowProvider = nowProvider
        loadVisibleWasteTypes()
        loadDefaultDisplayMode()
        loadLegendVisibility()
        loadReminderSettings()
        loadSavedAddress()
    }

    public convenience init(
        service: WasteScheduleService,
        store: AddressStoring,
        displayPreferencesStore: DisplayPreferencesStoring,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.init(
            service: service,
            store: store,
            displayPreferencesStore: displayPreferencesStore,
            reminderScheduler: NoopPickupReminderScheduler(),
            nowProvider: nowProvider
        )
    }

    public var hasAddress: Bool {
        currentAddress.isComplete
    }

    public var hasSavedAddress: Bool {
        savedAddress != nil
    }

    public var savedAddressDisplayText: String {
        guard let savedAddress else { return "Keine Adresse gespeichert" }
        return "\(savedAddress.city), \(savedAddress.street) \(savedAddress.houseNumber)"
    }

    public var canSaveSelectedAddress: Bool {
        selectedAddressInput != nil
    }

    public var availableWasteTypes: [WasteType] {
        WasteType.allCases
    }

    public var filteredPickups: [WastePickup] {
        pickups.filter { visibleWasteTypes.contains($0.type) }
    }

    public func isWasteTypeVisible(_ type: WasteType) -> Bool {
        visibleWasteTypes.contains(type)
    }

    public func setWasteTypeVisibility(_ type: WasteType, isVisible: Bool) {
        var updated = visibleWasteTypes

        if isVisible {
            updated.insert(type)
        } else {
            updated.remove(type)
        }

        visibleWasteTypes = updated
        persistVisibleWasteTypes()
    }

    public func showAllWasteTypes() {
        visibleWasteTypes = Set(WasteType.allCases)
        persistVisibleWasteTypes()
    }

    public func hideAllWasteTypes() {
        visibleWasteTypes = []
        persistVisibleWasteTypes()
    }

    public func setDefaultDisplayModeRawValue(_ modeRawValue: String) {
        defaultDisplayModeRawValue = modeRawValue
        displayPreferencesStore.saveDefaultDisplayMode(modeRawValue)
    }

    public func setShowsLegendInSchedule(_ showsLegend: Bool) {
        showsLegendInSchedule = showsLegend
        displayPreferencesStore.saveShowsLegend(showsLegend)
    }

    public func setRemindersEnabled(_ isEnabled: Bool) {
        remindersEnabled = isEnabled
        displayPreferencesStore.saveRemindersEnabled(isEnabled)
        updateReminderSchedule()
    }

    public func addReminderRule() {
        var updated = reminderRules
        if !updated.contains(where: { $0.dayOffset == 0 }) {
            updated.append(.sameDayMorningRule)
        } else {
            updated.append(.defaultRule)
        }
        reminderRules = normalizeReminderRules(updated)
        persistReminderRules()
        updateReminderSchedule()
    }

    public func removeReminderRule(ruleID: UUID) {
        guard reminderRules.count > 1 else { return }
        reminderRules.removeAll { $0.id == ruleID }
        reminderRules = normalizeReminderRules(reminderRules)
        persistReminderRules()
        updateReminderSchedule()
    }

    public func setReminderRuleDayOffset(ruleID: UUID, dayOffset: Int) {
        guard let index = reminderRules.firstIndex(where: { $0.id == ruleID }) else { return }
        let existing = reminderRules[index]
        reminderRules[index] = PickupReminderRule(
            id: existing.id,
            dayOffset: dayOffset,
            hour: existing.hour,
            minute: existing.minute
        )
        reminderRules = normalizeReminderRules(reminderRules)
        persistReminderRules()
        updateReminderSchedule()
    }

    public func setReminderRuleTime(ruleID: UUID, hour: Int, minute: Int) {
        guard let index = reminderRules.firstIndex(where: { $0.id == ruleID }) else { return }
        let existing = reminderRules[index]
        reminderRules[index] = PickupReminderRule(
            id: existing.id,
            dayOffset: existing.dayOffset,
            hour: hour,
            minute: minute
        )
        reminderRules = normalizeReminderRules(reminderRules)
        persistReminderRules()
        updateReminderSchedule()
    }

    public func loadSavedAddress() {
        guard let address = store.load() else {
            savedAddress = nil
            city = ""
            street = ""
            houseNumber = ""
            return
        }

        savedAddress = address
        city = address.city
        street = address.street
        houseNumber = address.houseNumber
    }

    public func clearSavedAddress() {
        store.clear()
        savedAddress = nil
        city = ""
        street = ""
        houseNumber = ""
        selectedCityID = nil
        selectedStreetID = nil
        selectedHouseNumberID = nil
        cityOptions = []
        streetOptions = []
        houseNumberOptions = []
        pickups = []
        lastUpdated = nil
        errorMessage = nil
        addressSelectionError = nil
        WidgetScheduleSnapshotStore.clear()
        updateReminderSchedule()
#if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
#endif
    }

    // Only commit an unambiguous prefix of the provider's address hierarchy.
    func suggestAddress(city: String, streetLine: String) async -> String {
        func key(_ value: String) -> String {
            value.lowercased().replacingOccurrences(of: "ß", with: "ss")
                .replacingOccurrences(of: "str.", with: "strasse")
                .filter { !$0.isWhitespace }
        }
        let cities = cityOptions.filter { key($0.label) == key(city) }
        guard cities.count == 1, let town = cities.first else {
            return "Kein eindeutiger Ort gefunden. Bitte manuell auswählen."
        }
        do {
            let streets = try await service.loadStreets(cityID: town.id)
            let line = key(streetLine)
            let matches = streets.filter {
                let name = key($0.label)
                let suffix = line.dropFirst(name.count)
                return !name.isEmpty && line.hasPrefix(name) && (suffix.isEmpty || suffix.first?.isNumber == true)
            }
            let street = matches.count == 1 ? matches.first : nil
            var numbers: [AddressOption] = []
            if let street {
                numbers = try await service.loadHouseNumbers(cityID: town.id, streetID: street.id)
            }
            try Task.checkCancellation()
            let houses = numbers.filter { key((street?.label ?? "") + $0.label) == line }
            selectedCityID = town.id
            streetOptions = streets
            selectedStreetID = street?.id
            houseNumberOptions = numbers
            selectedHouseNumberID = houses.count == 1 ? houses.first?.id : nil
            addressSelectionError = nil
            if street == nil { return "Ort gefunden. Bitte Straße auswählen." }
            if selectedHouseNumberID == nil { return "Straße gefunden. Bitte Hausnummer auswählen." }
            return "Bitte prüfe die vorgeschlagene Adresse vor dem Speichern."
        } catch {
            return "Adressdaten nicht verfügbar. Bitte manuell auswählen."
        }
    }

    public func prepareAddressSelection() async {
        addressSelectionError = nil
        isRestoringSelection = true
        defer { isRestoringSelection = false }

        await loadCities()

        guard let savedAddress else {
            selectedCityID = nil
            selectedStreetID = nil
            selectedHouseNumberID = nil
            streetOptions = []
            houseNumberOptions = []
            return
        }

        selectedCityID = cityOptions.first(where: { labelsEqual($0.label, savedAddress.city) })?.id

        guard let selectedCityID else {
            selectedStreetID = nil
            selectedHouseNumberID = nil
            streetOptions = []
            houseNumberOptions = []
            return
        }

        await loadStreets(for: selectedCityID)
        selectedStreetID = streetOptions.first(where: { labelsEqual($0.label, savedAddress.street) })?.id

        guard let selectedStreetID else {
            selectedHouseNumberID = nil
            houseNumberOptions = []
            return
        }

        await loadHouseNumbers(for: selectedCityID, streetID: selectedStreetID)
        selectedHouseNumberID = houseNumberOptions.first(where: { labelsEqual($0.label, savedAddress.houseNumber) })?.id
    }

    public func handleCitySelectionChange(to cityID: Int?) async {
        guard !isRestoringSelection else { return }

        selectedStreetID = nil
        selectedHouseNumberID = nil
        streetOptions = []
        houseNumberOptions = []
        addressSelectionError = nil

        guard let cityID else { return }
        await loadStreets(for: cityID)
    }

    public func handleStreetSelectionChange(to streetID: Int?) async {
        guard !isRestoringSelection else { return }

        selectedHouseNumberID = nil
        houseNumberOptions = []
        addressSelectionError = nil

        guard let cityID = selectedCityID, let streetID else { return }
        await loadHouseNumbers(for: cityID, streetID: streetID)
    }

    public func saveSelectedAddressAndRefresh() async {
        addressSelectionError = nil
        guard let selectedAddressInput else {
            addressSelectionError = "Bitte Ort, Straße und Hausnummer vollständig auswählen."
            return
        }

        city = selectedAddressInput.city
        street = selectedAddressInput.street
        houseNumber = selectedAddressInput.houseNumber
        saveAddress()

        guard errorMessage == nil else { return }
        await refreshSchedule(source: .address)
    }

    public func saveAddress() {
        let trimmed = currentAddress.trimmed
        guard trimmed.isComplete else {
            errorMessage = WasteServiceError.invalidAddress.localizedDescription
            return
        }

        // Never publish the previous address's calendar during a new lookup.
        if savedAddress != trimmed {
            pickups = []
            lastUpdated = nil
            WidgetScheduleSnapshotStore.clear()
#if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
#endif
            if savedAddress != nil { updateReminderSchedule() }
        }
        store.save(trimmed)
        savedAddress = trimmed
        errorMessage = nil
    }

    public func saveAndRefresh() async {
        saveAddress()
        guard errorMessage == nil else { return }
        await refreshSchedule(source: .address)
    }

    public func refreshScheduleFromPullToRefresh() async {
        // Coalesce concurrent pull gestures into one in-flight refresh.
        if let activeTask = pullToRefreshTask {
            await activeTask.value
            return
        }

        let task = Task { [weak self] in
            guard let self else { return }
            await self.refreshSchedule(source: .manual)
        }

        pullToRefreshTask = task
        await task.value
        pullToRefreshTask = nil
    }

    func waitForReminders() async {
        await reminderUpdateTask?.value
    }

    public func refreshSchedule(source: RefreshSource = .start) async {
#if DEBUG
        let id = record(source, "Gestartet")
        var result = "Übersprungen"
        defer {
            if let index = history.firstIndex(where: { $0.id == id }) {
                history[index].result = result
                persistHistory()
            }
        }
#endif

        let addressSource = (savedAddress ?? currentAddress).trimmed
        guard addressSource.isComplete else {
            logger.warning("Refresh skipped: address is incomplete.")
            errorMessage = WasteServiceError.invalidAddress.localizedDescription
            return
        }

        logger.info("Refresh started.")
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let resolved = try await service.resolveAddress(addressSource)
            let allPickups = try await service.fetchSchedule(for: resolved)
            try Task.checkCancellation()
            guard addressSource == (savedAddress ?? currentAddress).trimmed else { return }
            let startOfToday = Calendar.current.startOfDay(for: nowProvider())
            pickups = allPickups
                .filter { $0.date >= startOfToday }
                .sorted(by: { $0.date < $1.date })
#if DEBUG
            result = "Erfolgreich · \(pickups.count) Termine"
#endif
            let updatedAt = Date()

            lastUpdated = updatedAt
            store.save(addressSource)
            savedAddress = addressSource
            WidgetScheduleSnapshotStore.save(pickups: self.pickups, lastUpdated: updatedAt)
            updateReminderSchedule()
#if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
#endif
            logger.info(
                "Refresh succeeded: \(allPickups.count, privacy: .public) total pickups, \(self.pickups.count, privacy: .public) upcoming, lastUpdated=\(updatedAt.ISO8601Format(), privacy: .public)"
            )
            print("[Refresh] success total=\(allPickups.count) upcoming=\(self.pickups.count) updated=\(updatedAt.ISO8601Format())")
        } catch {
#if DEBUG
            result = isCancelledError(error) ? "Abgebrochen" : "Fehlgeschlagen"
#endif
            if isCancelledError(error) {
                // Ignore cancellation (e.g. refresh interrupted by UI lifecycle).
                logger.info("Refresh cancelled.")
                print("[Refresh] cancelled")
                return
            }
            logger.error("Refresh failed: \(error.localizedDescription, privacy: .public)")
            print("[Refresh] failed \(error.localizedDescription)")
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private var currentAddress: AddressInput {
        AddressInput(city: city, street: street, houseNumber: houseNumber)
    }

    private var selectedAddressInput: AddressInput? {
        // Persist labels (not ids) because ids are implementation details of the remote form.
        guard let selectedCityID,
              let selectedStreetID,
              let selectedHouseNumberID,
              let city = cityOptions.first(where: { $0.id == selectedCityID }),
              let street = streetOptions.first(where: { $0.id == selectedStreetID }),
              let houseNumber = houseNumberOptions.first(where: { $0.id == selectedHouseNumberID }) else {
            return nil
        }

        return AddressInput(city: city.label, street: street.label, houseNumber: houseNumber.label)
    }

    private func loadCities() async {
        isLoadingCities = true
        defer { isLoadingCities = false }

        do {
            cityOptions = try await service.loadCities()
        } catch {
            if isCancelledError(error) {
                return
            }
            addressSelectionError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func loadStreets(for cityID: Int) async {
        isLoadingStreets = true
        defer { isLoadingStreets = false }

        do {
            streetOptions = try await service.loadStreets(cityID: cityID)
        } catch {
            if isCancelledError(error) {
                return
            }
            addressSelectionError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func loadHouseNumbers(for cityID: Int, streetID: Int) async {
        isLoadingHouseNumbers = true
        defer { isLoadingHouseNumbers = false }

        do {
            houseNumberOptions = try await service.loadHouseNumbers(cityID: cityID, streetID: streetID)
        } catch {
            if isCancelledError(error) {
                return
            }
            addressSelectionError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func isCancelledError(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }

        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }

        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }

    private func labelsEqual(_ lhs: String, _ rhs: String) -> Bool {
        lhs
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
            == rhs
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
    }

    private func loadVisibleWasteTypes() {
        guard let loadedTypes = displayPreferencesStore.loadVisibleWasteTypes(), !loadedTypes.isEmpty else {
            visibleWasteTypes = Set(WasteType.allCases)
            return
        }
        visibleWasteTypes = loadedTypes
    }

    private func persistVisibleWasteTypes() {
        displayPreferencesStore.saveVisibleWasteTypes(visibleWasteTypes)
    }

    private func loadDefaultDisplayMode() {
        guard let rawValue = displayPreferencesStore.loadDefaultDisplayMode(),
              !rawValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            defaultDisplayModeRawValue = "list"
            return
        }
        defaultDisplayModeRawValue = rawValue
    }

    private func loadLegendVisibility() {
        guard let showsLegend = displayPreferencesStore.loadShowsLegend() else {
            showsLegendInSchedule = true
            return
        }
        showsLegendInSchedule = showsLegend
    }

    private func loadReminderSettings() {
        remindersEnabled = displayPreferencesStore.loadRemindersEnabled() ?? false

        guard let storedRules = displayPreferencesStore.loadReminderRules(),
              !storedRules.isEmpty else {
            reminderRules = [.defaultRule]
            return
        }
        reminderRules = normalizeReminderRules(storedRules)
    }

    private func updateReminderSchedule() {
        let candidateAddress = (savedAddress ?? currentAddress).trimmed
        let address = candidateAddress.isComplete ? candidateAddress : nil
        let pickupsToSchedule = self.pickups
        let isEnabled = remindersEnabled
        let reminderRulesValue = reminderRules

        reminderUpdateTask?.cancel()
        logger.info(
            "Reminder schedule requested: enabled=\(isEnabled, privacy: .public), pickups=\(pickupsToSchedule.count, privacy: .public), hasAddress=\((address != nil), privacy: .public), rules=\(reminderRulesValue.count, privacy: .public)"
        )
        let rulesDebug = reminderRulesValue
            .map { "d\($0.dayOffset)@\($0.hour):\(String(format: "%02d", $0.minute))" }
            .joined(separator: ",")
        print(
            "[Reminders] schedule requested enabled=\(isEnabled) pickups=\(pickupsToSchedule.count) hasAddress=\(address != nil) rules=\(reminderRulesValue.count) [\(rulesDebug)]"
        )

        reminderUpdateTask = Task {
            await reminderScheduler.updateSchedule(
                address: address,
                pickups: pickupsToSchedule,
                isEnabled: isEnabled,
                reminderRules: reminderRulesValue
            )
        }
    }

    private func persistReminderRules() {
        displayPreferencesStore.saveReminderRules(reminderRules)
    }

    private func normalizeReminderRules(_ rules: [PickupReminderRule]) -> [PickupReminderRule] {
        var seen = Set<String>()
        let normalized = rules
            .map(\.normalized)
            .filter { seen.insert($0.signature).inserted }
            .sorted { lhs, rhs in
                if lhs.dayOffset == rhs.dayOffset {
                    if lhs.hour == rhs.hour {
                        return lhs.minute < rhs.minute
                    }
                    return lhs.hour < rhs.hour
                }
                return lhs.dayOffset < rhs.dayOffset
            }

        return normalized.isEmpty ? [.defaultRule] : normalized
    }

    deinit {
        pullToRefreshTask?.cancel()
        reminderUpdateTask?.cancel()
    }
}

public extension HomeViewModel {
    static func live() -> HomeViewModel {
        live(reminderScheduler: NoopPickupReminderScheduler())
    }

    static func live(reminderScheduler: any PickupReminderScheduling) -> HomeViewModel {
        let model = HomeViewModel(
            service: KSBWasteScheduleService(),
            store: UserDefaultsAddressStore(defaults: SharedDefaults.defaults, legacyDefaults: .standard),
            displayPreferencesStore: UserDefaultsDisplayPreferencesStore(defaults: SharedDefaults.defaults, legacyDefaults: .standard),
            reminderScheduler: reminderScheduler
        )
        if model.hasSavedAddress, let snapshot = WidgetScheduleSnapshotStore.load() {
            let today = Calendar.current.startOfDay(for: Date())
            model.pickups = snapshot.pickups.filter { $0.date >= today }.map(\.pickup)
            model.lastUpdated = snapshot.lastUpdated
        }
#if DEBUG
        model.restoreHistory(from: .standard)
#endif
        return model
    }
}
