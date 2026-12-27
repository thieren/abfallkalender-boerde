import Foundation
#if canImport(SwiftUI)
import SwiftUI

extension WasteType {
    var tintColor: Color {
        switch self {
        case .restabfall: return .gray
        case .leichtverpackung: return .yellow
        case .bioabfall: return .green
        case .papier: return .blue
        case .weihnachtsbaum: return .mint
        case .schadstoffmobil: return .orange
        case .unknown: return .secondary
        }
    }
}
#endif

struct ScheduleListSection: Identifiable {
    let title: String
    let pickups: [WastePickup]
    var id: String { title }
}

enum PickupCalendar {
    static func nextDay(_ pickups: [WastePickup], now: Date, calendar: Calendar = .current) -> [WastePickup] {
        let start = calendar.startOfDay(for: now)
        let offset = calendar.component(.hour, from: now) >= 12 ? 1 : 0
        guard let cutoff = calendar.date(byAdding: .day, value: offset, to: start),
              let first = pickups.lazy.map(\.date).filter({ $0 >= cutoff }).min() else { return [] }
        var seen = Set<WasteType>()
        return pickups.filter { calendar.isDate($0.date, inSameDayAs: first) && seen.insert($0.type).inserted }
    }

    static func sections(_ pickups: [WastePickup], now: Date = Date()) -> [ScheduleListSection] {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let today = calendar.startOfDay(for: now)
        guard let next = calendar.dateInterval(of: .weekOfYear, for: today)?.end,
              let later = calendar.date(byAdding: .day, value: 7, to: next) else { return [] }

        var seen = Set<WasteType>()
        var groups = [[WastePickup](), [], []]
        for pickup in pickups.sorted(by: { $0.date < $1.date }) where pickup.date >= today {
            guard seen.insert(pickup.type).inserted else { continue }
            groups[pickup.date < next ? 0 : (pickup.date < later ? 1 : 2)].append(pickup)
        }
        return zip(["Diese Woche", "Nächste Woche", "Später"], groups).compactMap { title, items in
            items.isEmpty ? nil : ScheduleListSection(title: title, pickups: items)
        }
    }

    static func relative(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case ...0: return "heute"
        case 1: return "morgen"
        case 2: return "übermorgen"
        default: return "in \(days) Tagen"
        }
    }
}

public enum WasteType: String, Codable, Sendable, CaseIterable {
    case restabfall
    case leichtverpackung
    case bioabfall
    case papier
    case weihnachtsbaum
    case schadstoffmobil
    case unknown

    public var title: String {
        switch self {
        case .restabfall: return "Restabfall"
        case .leichtverpackung: return "Leichtverpackung"
        case .bioabfall: return "Bioabfall"
        case .papier: return "Papier"
        case .weihnachtsbaum: return "Weihnachtsbaum"
        case .schadstoffmobil: return "Schadstoffmobil"
        case .unknown: return "Sonstiges"
        }
    }

    public var symbolName: String {
        switch self {
        case .restabfall: return "trash.fill"
        case .leichtverpackung: return "shippingbox.fill"
        case .bioabfall: return "leaf.fill"
        case .papier: return "doc.on.doc.fill"
        case .weihnachtsbaum: return "tree.fill"
        case .schadstoffmobil: return "exclamationmark.triangle.fill"
        case .unknown: return "calendar"
        }
    }

    static func resolve(title: String, iconURL: String) -> WasteType {
        let normalizedTitle = title
            .lowercased()
            .folding(options: .diacriticInsensitive, locale: .current)

        if normalizedTitle.contains("restabfall") { return .restabfall }
        if normalizedTitle.contains("leicht") { return .leichtverpackung }
        if normalizedTitle.contains("bio") { return .bioabfall }
        if normalizedTitle.contains("papier") || normalizedTitle.contains("karton") { return .papier }
        if normalizedTitle.contains("weihnacht") { return .weihnachtsbaum }
        if normalizedTitle.contains("schadstoff") { return .schadstoffmobil }

        let filename = iconURL.lowercased()
        if filename.contains("icon_hausmuell") { return .restabfall }
        if filename.contains("icon_gelbersack") { return .leichtverpackung }
        if filename.contains("icon_bio") { return .bioabfall }
        if filename.contains("icon_papier") { return .papier }
        if filename.contains("xmas") { return .weihnachtsbaum }
        if filename.contains("problemmuell") { return .schadstoffmobil }

        return .unknown
    }
}

public struct WastePickup: Identifiable, Equatable, Codable, Sendable {
    public let date: Date
    public let type: WasteType
    public let iconURL: URL?

    public init(date: Date, type: WasteType, iconURL: URL?) {
        self.date = date
        self.type = type
        self.iconURL = iconURL
    }

    public var id: String {
        "\(Int(date.timeIntervalSince1970))_\(type.rawValue)_\(iconURL?.absoluteString ?? "")"
    }
}
