import Foundation

public protocol PickupReminderScheduling: Sendable {
    func updateSchedule(
        address: AddressInput?,
        pickups: [WastePickup],
        isEnabled: Bool,
        reminderRules: [PickupReminderRule]
    ) async
}

public struct NoopPickupReminderScheduler: PickupReminderScheduling {
    public init() {}

    public func updateSchedule(
        address: AddressInput?,
        pickups: [WastePickup],
        isEnabled: Bool,
        reminderRules: [PickupReminderRule]
    ) async {}
}
