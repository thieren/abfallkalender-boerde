import Foundation

public struct PickupReminderRule: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public var dayOffset: Int
    public var hour: Int
    public var minute: Int

    public init(
        id: UUID = UUID(),
        dayOffset: Int,
        hour: Int,
        minute: Int
    ) {
        self.id = id
        self.dayOffset = Self.clampDayOffset(dayOffset)
        self.hour = Self.clampHour(hour)
        self.minute = Self.clampMinute(minute)
    }

    public var normalized: PickupReminderRule {
        PickupReminderRule(
            id: id,
            dayOffset: dayOffset,
            hour: hour,
            minute: minute
        )
    }

    public var signature: String {
        "\(dayOffset)-\(hour)-\(minute)"
    }

    public static var defaultRule: PickupReminderRule {
        PickupReminderRule(dayOffset: 1, hour: 18, minute: 0)
    }

    public static var sameDayMorningRule: PickupReminderRule {
        PickupReminderRule(dayOffset: 0, hour: 7, minute: 0)
    }

    private static func clampDayOffset(_ value: Int) -> Int {
        min(max(value, 0), 7)
    }

    private static func clampHour(_ value: Int) -> Int {
        min(max(value, 0), 23)
    }

    private static func clampMinute(_ value: Int) -> Int {
        min(max(value, 0), 59)
    }
}
