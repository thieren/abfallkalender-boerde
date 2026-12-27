import SwiftUI

// Shared display modes for the schedule panel.
enum ScheduleDisplayMode: String, CaseIterable, Identifiable {
    case list
    case week
    case month

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list:
            return "Liste"
        case .week:
            return "Woche"
        case .month:
            return "Monat"
        }
    }
}

struct MonthDetailSelection: Identifiable {
    let date: Date
    let pickups: [WastePickup]

    var id: TimeInterval {
        date.timeIntervalSince1970
    }
}

struct PullDistancePreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
