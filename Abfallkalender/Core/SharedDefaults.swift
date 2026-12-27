import Foundation

public enum SharedDefaults {
    static let syncedAddressData = "watch_synced_address_data"
    static let syncedSnapshotData = "watch_synced_snapshot_data"
    private static let infoKey = "AppGroupIdentifier"
    private static let fallbackSuiteName = "group.com.example.Abfallkalender"

    public static var suiteName: String {
        Bundle.main.object(forInfoDictionaryKey: infoKey) as? String ?? fallbackSuiteName
    }
    public static let savedAddressKey = "saved_address"
    public static let visibleWasteTypesKey = "visible_waste_types"
    public static let defaultDisplayModeKey = "default_display_mode"
    public static let showLegendKey = "show_schedule_legend"
    public static let remindersEnabledKey = "pickup_reminders_enabled"
    public static let reminderRulesKey = "pickup_reminder_rules"
    public static let reminderHourKey = "pickup_reminder_hour"
    public static let reminderMinuteKey = "pickup_reminder_minute"
    public static let widgetScheduleSnapshotKey = "widget_schedule_snapshot"

    public static var defaults: UserDefaults {
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            assertionFailure("Shared App Group '\(suiteName)' is unavailable.")
            print("[SharedDefaults] App Group unavailable: \(suiteName). Falling back to standard defaults.")
            return .standard
        }
        return defaults
    }
}

public struct WidgetPickupSnapshot: Codable, Equatable, Sendable, Identifiable {
    public var id: String { "\(date.timeIntervalSince1970)_\(typeRawValue)_\(iconURLString ?? "")" }
    var type: WasteType { WasteType(rawValue: typeRawValue) ?? .unknown }
    var pickup: WastePickup {
        WastePickup(date: date, type: type, iconURL: iconURLString.flatMap { URL(string: $0) })
    }
    public let date: Date
    public let typeRawValue: String
    public let iconURLString: String?

    public init(date: Date, typeRawValue: String, iconURLString: String?) {
        self.date = date
        self.typeRawValue = typeRawValue
        self.iconURLString = iconURLString
    }
}

public struct WidgetScheduleSnapshot: Codable, Equatable, Sendable {
    public let pickups: [WidgetPickupSnapshot]
    public let lastUpdated: Date

    public init(pickups: [WidgetPickupSnapshot], lastUpdated: Date) {
        self.pickups = pickups
        self.lastUpdated = lastUpdated
    }
}

public enum WidgetScheduleSnapshotStore {
    public static func save(
        pickups: [WastePickup],
        lastUpdated: Date,
        defaults: UserDefaults = SharedDefaults.defaults
    ) {
        let snapshot = WidgetScheduleSnapshot(
            pickups: pickups.map {
                WidgetPickupSnapshot(
                    date: $0.date,
                    typeRawValue: $0.type.rawValue,
                    iconURLString: $0.iconURL?.absoluteString
                )
            },
            lastUpdated: lastUpdated
        )

        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: SharedDefaults.widgetScheduleSnapshotKey)
    }

    public static func load(defaults: UserDefaults = SharedDefaults.defaults) -> WidgetScheduleSnapshot? {
        guard let data = defaults.data(forKey: SharedDefaults.widgetScheduleSnapshotKey) else {
            return nil
        }
        return try? JSONDecoder().decode(WidgetScheduleSnapshot.self, from: data)
    }

    public static func clear(defaults: UserDefaults = SharedDefaults.defaults) {
        defaults.removeObject(forKey: SharedDefaults.widgetScheduleSnapshotKey)
    }
}
