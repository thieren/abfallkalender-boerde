import Foundation

public protocol AddressStoring: Sendable {
    func save(_ address: AddressInput)
    func load() -> AddressInput?
    func clear()
}

public final class UserDefaultsAddressStore: AddressStoring, @unchecked Sendable {
    private let key = SharedDefaults.savedAddressKey
    private let defaults: UserDefaults
    private let legacyDefaults: UserDefaults?

    public init(defaults: UserDefaults = SharedDefaults.defaults, legacyDefaults: UserDefaults? = nil) {
        self.defaults = defaults
        self.legacyDefaults = legacyDefaults
    }

    public func save(_ address: AddressInput) {
        guard let data = try? JSONEncoder().encode(address) else { return }
        defaults.set(data, forKey: key)
    }

    public func load() -> AddressInput? {
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode(AddressInput.self, from: data) {
            return decoded
        }

        guard let legacyDefaults,
              let legacyData = legacyDefaults.data(forKey: key),
              let decodedLegacy = try? JSONDecoder().decode(AddressInput.self, from: legacyData) else {
            return nil
        }

        // One-time migration from old standard defaults into the shared defaults suite.
        defaults.set(legacyData, forKey: key)
        legacyDefaults.removeObject(forKey: key)
        return decodedLegacy
    }

    public func clear() {
        defaults.removeObject(forKey: key)
        legacyDefaults?.removeObject(forKey: key)
    }
}

public protocol DisplayPreferencesStoring: Sendable {
    func saveVisibleWasteTypes(_ types: Set<WasteType>)
    func loadVisibleWasteTypes() -> Set<WasteType>?
    func saveDefaultDisplayMode(_ modeRawValue: String)
    func loadDefaultDisplayMode() -> String?
    func saveShowsLegend(_ showsLegend: Bool)
    func loadShowsLegend() -> Bool?
    func saveRemindersEnabled(_ isEnabled: Bool)
    func loadRemindersEnabled() -> Bool?
    func saveReminderRules(_ rules: [PickupReminderRule])
    func loadReminderRules() -> [PickupReminderRule]?
}

public final class UserDefaultsDisplayPreferencesStore: DisplayPreferencesStoring, @unchecked Sendable {
    private let key = SharedDefaults.visibleWasteTypesKey
    private let defaultDisplayModeKey = SharedDefaults.defaultDisplayModeKey
    private let showLegendKey = SharedDefaults.showLegendKey
    private let remindersEnabledKey = SharedDefaults.remindersEnabledKey
    private let reminderRulesKey = SharedDefaults.reminderRulesKey
    private let reminderHourKey = SharedDefaults.reminderHourKey
    private let reminderMinuteKey = SharedDefaults.reminderMinuteKey
    private let defaults: UserDefaults
    private let legacyDefaults: UserDefaults?

    public init(defaults: UserDefaults = SharedDefaults.defaults, legacyDefaults: UserDefaults? = nil) {
        self.defaults = defaults
        self.legacyDefaults = legacyDefaults
    }

    public func saveVisibleWasteTypes(_ types: Set<WasteType>) {
        let rawValues = types.map(\.rawValue).sorted()
        defaults.set(rawValues, forKey: key)
    }

    public func loadVisibleWasteTypes() -> Set<WasteType>? {
        if let rawValues = defaults.array(forKey: key) as? [String] {
            let types = rawValues.compactMap(WasteType.init(rawValue:))
            return Set(types)
        }

        guard let legacyDefaults,
              let legacyRawValues = legacyDefaults.array(forKey: key) as? [String] else {
            return nil
        }

        defaults.set(legacyRawValues, forKey: key)
        legacyDefaults.removeObject(forKey: key)
        let types = legacyRawValues.compactMap(WasteType.init(rawValue:))
        return Set(types)
    }

    public func saveDefaultDisplayMode(_ modeRawValue: String) {
        defaults.set(modeRawValue, forKey: defaultDisplayModeKey)
    }

    public func loadDefaultDisplayMode() -> String? {
        if let rawValue = defaults.string(forKey: defaultDisplayModeKey) {
            return rawValue
        }

        guard let legacyDefaults,
              let legacyRawValue = legacyDefaults.string(forKey: defaultDisplayModeKey) else {
            return nil
        }

        defaults.set(legacyRawValue, forKey: defaultDisplayModeKey)
        legacyDefaults.removeObject(forKey: defaultDisplayModeKey)
        return legacyRawValue
    }

    public func saveShowsLegend(_ showsLegend: Bool) {
        defaults.set(showsLegend, forKey: showLegendKey)
    }

    public func loadShowsLegend() -> Bool? {
        if defaults.object(forKey: showLegendKey) != nil {
            return defaults.bool(forKey: showLegendKey)
        }

        guard let legacyDefaults,
              legacyDefaults.object(forKey: showLegendKey) != nil else {
            return nil
        }

        let legacyValue = legacyDefaults.bool(forKey: showLegendKey)
        defaults.set(legacyValue, forKey: showLegendKey)
        legacyDefaults.removeObject(forKey: showLegendKey)
        return legacyValue
    }

    public func saveRemindersEnabled(_ isEnabled: Bool) {
        defaults.set(isEnabled, forKey: remindersEnabledKey)
    }

    public func loadRemindersEnabled() -> Bool? {
        if defaults.object(forKey: remindersEnabledKey) != nil {
            return defaults.bool(forKey: remindersEnabledKey)
        }

        guard let legacyDefaults,
              legacyDefaults.object(forKey: remindersEnabledKey) != nil else {
            return nil
        }

        let legacyValue = legacyDefaults.bool(forKey: remindersEnabledKey)
        defaults.set(legacyValue, forKey: remindersEnabledKey)
        legacyDefaults.removeObject(forKey: remindersEnabledKey)
        return legacyValue
    }

    public func saveReminderRules(_ rules: [PickupReminderRule]) {
        let normalized = normalizeReminderRules(rules)
        guard let encoded = try? JSONEncoder().encode(normalized) else { return }
        defaults.set(encoded, forKey: reminderRulesKey)
    }

    public func loadReminderRules() -> [PickupReminderRule]? {
        if let data = defaults.data(forKey: reminderRulesKey),
           let decoded = decodeReminderRules(from: data) {
            return decoded
        }

        if let legacyDefaults,
           let legacyData = legacyDefaults.data(forKey: reminderRulesKey),
           let decodedLegacy = decodeReminderRules(from: legacyData) {
            defaults.set(legacyData, forKey: reminderRulesKey)
            legacyDefaults.removeObject(forKey: reminderRulesKey)
            return decodedLegacy
        }

        if let migratedLegacyRule = loadLegacySingleReminder(from: defaults) {
            let migrated = [migratedLegacyRule]
            saveReminderRules(migrated)
            defaults.removeObject(forKey: reminderHourKey)
            defaults.removeObject(forKey: reminderMinuteKey)
            return migrated
        }

        if let legacyDefaults,
           let migratedLegacyRule = loadLegacySingleReminder(from: legacyDefaults) {
            let migrated = [migratedLegacyRule]
            saveReminderRules(migrated)
            legacyDefaults.removeObject(forKey: reminderHourKey)
            legacyDefaults.removeObject(forKey: reminderMinuteKey)
            return migrated
        }

        return nil
    }

    private func decodeReminderRules(from data: Data) -> [PickupReminderRule]? {
        guard let decoded = try? JSONDecoder().decode([PickupReminderRule].self, from: data) else {
            return nil
        }

        let normalized = normalizeReminderRules(decoded)
        return normalized.isEmpty ? nil : normalized
    }

    private func normalizeReminderRules(_ rules: [PickupReminderRule]) -> [PickupReminderRule] {
        var seenSignatures = Set<String>()
        var normalized: [PickupReminderRule] = []

        for rule in rules {
            let clamped = rule.normalized
            guard seenSignatures.insert(clamped.signature).inserted else {
                continue
            }
            normalized.append(clamped)
        }

        return normalized
    }

    private func loadLegacySingleReminder(from defaults: UserDefaults) -> PickupReminderRule? {
        guard let legacyHour = defaults.object(forKey: reminderHourKey) as? Int,
              let legacyMinute = defaults.object(forKey: reminderMinuteKey) as? Int else {
            return nil
        }
        return PickupReminderRule(dayOffset: 1, hour: legacyHour, minute: legacyMinute)
    }
}

public struct DefaultDisplayPreferencesStore: DisplayPreferencesStoring {
    public init() {}

    public func saveVisibleWasteTypes(_ types: Set<WasteType>) {}

    public func loadVisibleWasteTypes() -> Set<WasteType>? {
        nil
    }

    public func saveDefaultDisplayMode(_ modeRawValue: String) {}

    public func loadDefaultDisplayMode() -> String? {
        nil
    }

    public func saveShowsLegend(_ showsLegend: Bool) {}

    public func loadShowsLegend() -> Bool? {
        nil
    }

    public func saveRemindersEnabled(_ isEnabled: Bool) {}

    public func loadRemindersEnabled() -> Bool? {
        nil
    }

    public func saveReminderRules(_ rules: [PickupReminderRule]) {}

    public func loadReminderRules() -> [PickupReminderRule]? {
        nil
    }
}
