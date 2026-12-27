import WidgetKit
import SwiftUI


private struct StoredAddress: Codable {
    let city: String
    let street: String
    let houseNumber: String

    var displayText: String {
        "\(city), \(street) \(houseNumber)"
    }
}



private enum AbfallWidgetState {
    case noAddress
    case noData(addressText: String)
    case loaded(addressText: String, pickups: [WidgetPickupSnapshot], lastUpdated: Date)
}

private struct AbfallWidgetEntry: TimelineEntry {
    let date: Date
    let state: AbfallWidgetState
}

private struct AbfallWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> AbfallWidgetEntry {
        AbfallWidgetEntry(
            date: Date(),
            state: .loaded(
                addressText: "Musterstadt, Musterweg 2",
                pickups: [
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(86_400), typeRawValue: WasteType.bioabfall.rawValue, iconURLString: nil),
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(172_800), typeRawValue: WasteType.papier.rawValue, iconURLString: nil),
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(3 * 86_400), typeRawValue: WasteType.restabfall.rawValue, iconURLString: nil)
                ],
                lastUpdated: Date()
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (AbfallWidgetEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AbfallWidgetEntry>) -> Void) {
        let entry = loadEntry()
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1_800)
        var entries = [entry]
        // Precompute the noon switch even if WidgetKit delays the next reload.
        if context.family == .accessoryRectangular,
           let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: entry.date),
           entry.date < noon {
            entries.append(AbfallWidgetEntry(date: noon, state: entry.state))
        }
        completion(Timeline(entries: entries, policy: .after(nextRefresh)))
    }

    private func loadEntry() -> AbfallWidgetEntry {
        let defaults = SharedDefaults.defaults

        guard let addressData = defaults.data(forKey: SharedDefaults.savedAddressKey),
              let address = try? JSONDecoder().decode(StoredAddress.self, from: addressData) else {
            return AbfallWidgetEntry(date: Date(), state: .noAddress)
        }

        let addressText = address.displayText
        guard let snapshotData = defaults.data(forKey: SharedDefaults.widgetScheduleSnapshotKey),
              let snapshot = try? JSONDecoder().decode(WidgetScheduleSnapshot.self, from: snapshotData) else {
            return AbfallWidgetEntry(date: Date(), state: .noData(addressText: addressText))
        }

        let startOfToday = calendar.startOfDay(for: Date())
        let upcoming = snapshot.pickups
            .filter { $0.date >= startOfToday }
            .sorted(by: { $0.date < $1.date })

        guard !upcoming.isEmpty else {
            return AbfallWidgetEntry(date: Date(), state: .noData(addressText: addressText))
        }

        return AbfallWidgetEntry(
            date: Date(),
            state: .loaded(addressText: addressText, pickups: upcoming, lastUpdated: snapshot.lastUpdated)
        )
    }
}

struct AbfallTermineWidget: Widget {
    let kind: String = "AbfallTermineWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AbfallWidgetProvider()) { entry in
            AbfallTermineWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Abfallkalender Börde")
        .description("Zeigt kommende Entsorgungstermine als kompakte Übersicht.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

private struct AbfallTermineWidgetEntryView: View {
    let entry: AbfallWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .accessoryRectangular {
            lockScreen
                .containerBackground(for: .widget) { Color.clear }
        } else {
            homeScreen
        }
    }

    @ViewBuilder
    private var lockScreen: some View {
        switch entry.state {
        case .noAddress:
            Label("Keine Adresse", systemImage: "mappin.slash")
        case .noData:
            Label("Keine Termine", systemImage: "calendar")
        case let .loaded(_, pickups, _):
            let next = PickupCalendar.nextDay(pickups.map(\.pickup), now: entry.date)
            if let first = next.first {
                VStack(alignment: .leading, spacing: 1) {
                    Text(PickupCalendar.relative(first.date, now: entry.date).capitalized)
                        .font(.caption.bold())
                    HStack(spacing: 4) {
                        ForEach(next, id: \.type) { pickup in
                            Image(systemName: pickup.type.symbolName)
                                .accessibilityHidden(true)
                        }
                        Text(next.map { $0.type.title }.joined(separator: " + "))
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Label("Keine Termine", systemImage: "calendar")
            }
        }
    }

    private var homeScreen: some View {
        Group {
            switch entry.state {
            case .noAddress:
                emptyState(
                    icon: "mappin.slash",
                    title: "Keine Adresse",
                    text: "Bitte in der App eine Adresse speichern."
                )
            case let .noData(addressText):
                emptyState(
                    icon: "tray",
                    title: "Noch keine Termine",
                    text: "\(addressText)\nIn der App aktualisieren."
                )
            case let .loaded(addressText, pickups, _):
                content(addressText: addressText, pickups: pickups)
            }
        }
        .padding(contentPadding)
        .containerBackground(for: .widget) {
            background
        }
    }

    private var background: some View {
        LinearGradient(
            colors: [Color(red: 0.10, green: 0.18, blue: 0.24), Color(red: 0.12, green: 0.30, blue: 0.28)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    @ViewBuilder
    private func content(addressText: String, pickups: [WidgetPickupSnapshot]) -> some View {
        switch family {
        case .systemSmall:
            smallListView(pickups: pickups)
        case .systemMedium:
            mediumWeekView(addressText: addressText, pickups: pickups)
        default:
            largeMonthView(addressText: addressText, pickups: pickups)
        }
    }

    private var contentPadding: CGFloat {
        switch family {
        case .systemSmall: return 8
        case .systemMedium: return 10
        default: return 10
        }
    }

    private func smallListView(pickups: [WidgetPickupSnapshot]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Bald dran")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
            }

            ForEach(pickups.prefix(3)) { pickup in
                HStack(spacing: 8) {
                    Image(systemName: pickup.type.symbolName)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 18, height: 18)
                        .background(pickup.type.tintColor, in: RoundedRectangle(cornerRadius: 5, style: .continuous))

                    Text(daysUntilText(for: pickup.date))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private func mediumWeekView(addressText: String, pickups: [WidgetPickupSnapshot]) -> some View {
        let days = nextDays(count: 7, from: Date())
        let pickupsByDay = groupedByDay(pickups)

        return VStack(alignment: .leading, spacing: 8) {
            Text("Wochentermine")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.9))

            Text(addressText)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(days, id: \.self) { day in
                    let dayPickups = pickupsByDay[startOfDay(day)] ?? []
                    let dayTypes = uniqueTypes(from: dayPickups)
                    let isToday = calendar.isDateInToday(day)

                    VStack(spacing: 3) {
                        Text(day.formatted(.dateTime.weekday(.short).locale(Locale(identifier: "de_DE"))))
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                        Text(day.formatted(.dateTime.day()))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white)

                        if dayTypes.isEmpty {
                            Circle()
                                .fill(Color.white.opacity(0.25))
                                .frame(width: 5, height: 5)
                        } else {
                            VStack(spacing: 2) {
                                ForEach(dayTypes.prefix(2), id: \.rawValue) { type in
                                    Image(systemName: type.symbolName)
                                        .font(.system(size: 7, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 14, height: 14)
                                        .background(type.tintColor, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(
                        Color.white.opacity(dayTypes.isEmpty ? 0.12 : 0.22),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(isToday ? Color.orange.opacity(0.85) : Color.clear, lineWidth: 1.6)
                    }
                }
            }
        }
    }

    private func largeMonthView(addressText: String, pickups: [WidgetPickupSnapshot]) -> some View {
        let monthStart = firstDayOfCurrentMonth()
        let monthItems = monthGridItems(for: monthStart)
        let pickupsByDay = groupedByDay(pickups)
        let weekdaySymbols = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(monthStart.formatted(.dateTime.month(.wide).year()))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
            }

            Text(addressText)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 3) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(maxWidth: .infinity)
                }

                ForEach(Array(monthItems.enumerated()), id: \.offset) { _, item in
                    if let day = item {
                        let dayPickups = pickupsByDay[startOfDay(day)] ?? []
                        let dayTypes = uniqueTypes(from: dayPickups)
                        let isToday = calendar.isDateInToday(day)

                        VStack(spacing: 2) {
                            Text(day.formatted(.dateTime.day()))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white)

                            HStack(spacing: 1.5) {
                                ForEach(dayTypes.prefix(3), id: \.rawValue) { type in
                                    Circle()
                                        .fill(type.tintColor)
                                        .frame(width: 3.5, height: 3.5)
                                }
                            }
                            .frame(height: 4)
                        }
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(
                            Color.white.opacity(dayTypes.isEmpty ? 0.09 : 0.20),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(isToday ? Color.orange.opacity(0.85) : Color.clear, lineWidth: 1.4)
                        }
                    } else {
                        Color.clear
                            .frame(height: 30)
                    }
                }
            }

            if let nextPickup = pickups.first {
                HStack(spacing: 6) {
                    Image(systemName: nextPickup.type.symbolName)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 14, height: 14)
                        .background(nextPickup.type.tintColor, in: RoundedRectangle(cornerRadius: 4, style: .continuous))

                    Text("Nächster Termin: \(nextPickup.type.title) \(daysUntilText(for: nextPickup.date))")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                }
                .padding(.top, 2)
            }
        }
    }

    private func emptyState(icon: String, title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white.opacity(0.8))
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
            Text(text)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
            Spacer(minLength: 0)
        }
    }

    private func groupedByDay(_ pickups: [WidgetPickupSnapshot]) -> [Date: [WidgetPickupSnapshot]] {
        Dictionary(grouping: pickups) { startOfDay($0.date) }
    }

    private func uniqueTypes(from pickups: [WidgetPickupSnapshot]) -> [WasteType] {
        Array(Set(pickups.map(\.type))).sorted(by: { $0.rawValue < $1.rawValue })
    }

    private func nextDays(count: Int, from start: Date) -> [Date] {
        let base = startOfDay(start)
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: base) }
    }

    private func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    private func firstDayOfCurrentMonth() -> Date {
        let components = calendar.dateComponents([.year, .month], from: Date())
        return calendar.date(from: components) ?? Date()
    }

    private func monthGridItems(for monthStart: Date) -> [Date?] {
        guard let days = calendar.range(of: .day, in: .month, for: monthStart) else {
            return []
        }

        let weekday = calendar.component(.weekday, from: monthStart)
        let mondayBasedOffset = (weekday + 5) % 7

        var items: [Date?] = Array(repeating: nil, count: mondayBasedOffset)
        items.reserveCapacity(mondayBasedOffset + days.count)

        for day in days {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) {
                items.append(date)
            }
        }

        return items
    }

    private func daysUntilText(for date: Date) -> String {
        PickupCalendar.relative(date)
    }
}

private var calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "de_DE")
    calendar.firstWeekday = 2
    return calendar
}()

#if DEBUG
private extension AbfallWidgetEntry {
    static let previewPickups: [WidgetPickupSnapshot] = [
        WidgetPickupSnapshot(
            date: Date().addingTimeInterval(86_400),
            typeRawValue: WasteType.bioabfall.rawValue,
            iconURLString: nil
        ),
        WidgetPickupSnapshot(
            date: Date().addingTimeInterval(2 * 86_400),
            typeRawValue: WasteType.papier.rawValue,
            iconURLString: nil
        ),
        WidgetPickupSnapshot(
            date: Date().addingTimeInterval(4 * 86_400),
            typeRawValue: WasteType.restabfall.rawValue,
            iconURLString: nil
        )
    ]

    static var previewLoaded: AbfallWidgetEntry {
        AbfallWidgetEntry(
            date: Date(),
            state: .loaded(
                addressText: "Musterstadt, Musterweg 2",
                pickups: previewPickups,
                lastUpdated: Date()
            )
        )
    }

    static var previewNoData: AbfallWidgetEntry {
        AbfallWidgetEntry(
            date: Date(),
            state: .noData(addressText: "Musterstadt, Musterweg 2")
        )
    }

    static var previewNoAddress: AbfallWidgetEntry {
        AbfallWidgetEntry(
            date: Date(),
            state: .noAddress
        )
    }
}

struct AbfallTermineWidget_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            AbfallTermineWidgetEntryView(entry: .previewLoaded)
                .previewContext(WidgetPreviewContext(family: .accessoryRectangular))
                .previewDisplayName("Sperrbildschirm")

            AbfallTermineWidgetEntryView(entry: .previewLoaded)
                .previewContext(WidgetPreviewContext(family: .systemSmall))
                .previewDisplayName("Small · Termine")

            AbfallTermineWidgetEntryView(entry: .previewLoaded)
                .previewContext(WidgetPreviewContext(family: .systemMedium))
                .previewDisplayName("Medium · Termine")

            AbfallTermineWidgetEntryView(entry: .previewLoaded)
                .previewContext(WidgetPreviewContext(family: .systemLarge))
                .previewDisplayName("Large · Termine")

            AbfallTermineWidgetEntryView(entry: .previewNoData)
                .previewContext(WidgetPreviewContext(family: .systemSmall))
                .previewDisplayName("Small · Keine Daten")

            AbfallTermineWidgetEntryView(entry: .previewNoAddress)
                .previewContext(WidgetPreviewContext(family: .systemSmall))
                .previewDisplayName("Small · Keine Adresse")
        }
    }
}
#endif
