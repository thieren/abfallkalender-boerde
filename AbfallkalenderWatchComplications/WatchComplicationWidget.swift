import WidgetKit
import SwiftUI


private struct StoredAddress: Codable {
    let city: String
    let street: String
    let houseNumber: String
}

private extension WasteType {
    var inlineName: String {
        switch self {
        case .restabfall: return "Rest"
        case .leichtverpackung: return "LVP"
        case .bioabfall: return "Bio"
        case .papier: return "Papier"
        case .weihnachtsbaum: return "Baum"
        case .schadstoffmobil: return "Schadstoff"
        case .unknown: return "Termin"
        }
    }

    var compactName: String {
        switch self {
        case .restabfall: return "Rest"
        case .leichtverpackung: return "LVP"
        case .bioabfall: return "Bio"
        case .papier: return "Papier"
        case .weihnachtsbaum: return "Baum"
        case .schadstoffmobil: return "Schad."
        case .unknown: return "Termin"
        }
    }

    var shortName: String {
        switch self {
        case .restabfall: return "Rest"
        case .leichtverpackung: return "LVP"
        case .bioabfall: return "Bio"
        case .papier: return "Pap"
        case .weihnachtsbaum: return "Baum"
        case .schadstoffmobil: return "Schad."
        case .unknown: return "Sonst."
        }
    }


}

private enum ComplicationState {
    case noAddress
    case noData
    case loaded(pickups: [WidgetPickupSnapshot], lastUpdated: Date)
}

private struct ComplicationEntry: TimelineEntry {
    let date: Date
    let state: ComplicationState
}

private struct ComplicationProvider: TimelineProvider {
    func placeholder(in context: Context) -> ComplicationEntry {
        ComplicationEntry(
            date: Date(),
            state: .loaded(
                pickups: [
                    WidgetPickupSnapshot(date: Date(), typeRawValue: WasteType.bioabfall.rawValue, iconURLString: nil),
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(86_400), typeRawValue: WasteType.papier.rawValue, iconURLString: nil)
                ],
                lastUpdated: Date()
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ComplicationEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ComplicationEntry>) -> Void) {
        let entry = loadEntry()
        let refreshDate = nextRefreshDate(for: entry)
        completion(Timeline(entries: [entry], policy: .after(refreshDate)))
    }

    private func loadEntry() -> ComplicationEntry {
        let defaults = SharedDefaults.defaults

        guard let addressData = defaults.data(forKey: SharedDefaults.syncedAddressData),
              (try? JSONDecoder().decode(StoredAddress.self, from: addressData)) != nil else {
            return ComplicationEntry(date: Date(), state: .noAddress)
        }

        guard let snapshotData = defaults.data(forKey: SharedDefaults.syncedSnapshotData),
              let snapshot = try? JSONDecoder().decode(WidgetScheduleSnapshot.self, from: snapshotData) else {
            return ComplicationEntry(date: Date(), state: .noData)
        }

        let upcoming = snapshot.pickups
            .filter { $0.date >= calendar.startOfDay(for: Date()) }
            .sorted(by: { $0.date < $1.date })

        guard !upcoming.isEmpty else {
            return ComplicationEntry(date: Date(), state: .noData)
        }

        return ComplicationEntry(
            date: Date(),
            state: .loaded(pickups: upcoming, lastUpdated: snapshot.lastUpdated)
        )
    }

    private func nextRefreshDate(for entry: ComplicationEntry) -> Date {
        let now = Date()
        let defaultRefresh = calendar.date(byAdding: .hour, value: 2, to: now) ?? now.addingTimeInterval(7_200)

        guard case let .loaded(pickups, _) = entry.state,
              let firstPickup = pickups.first,
              calendar.isDateInToday(firstPickup.date) else {
            return defaultRefresh
        }

        let todayStart = calendar.startOfDay(for: now)
        guard let noonToday = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: todayStart),
              now < noonToday else {
            return defaultRefresh
        }

        return min(defaultRefresh, noonToday)
    }
}

struct AbfallWatchComplicationWidget: Widget {
    let kind: String = "AbfallWatchComplicationWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ComplicationProvider()) { entry in
            WatchComplicationEntryView(entry: entry)
        }
        .configurationDisplayName("Abfall Komplikation")
        .description("Nächster Entsorgungstermin als Watch-Komplikation.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline, .accessoryRectangular])
    }
}

struct AbfallWatchWeekComplicationWidget: Widget {
    let kind: String = "AbfallWatchWeekComplicationWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ComplicationProvider()) { entry in
            WatchWeekRectangularComplicationEntryView(entry: entry)
        }
        .configurationDisplayName("Abfall Woche")
        .description("Wochendarstellung mit 4 Tagen ab heute.")
        .supportedFamilies([.accessoryRectangular])
    }
}

private struct WatchComplicationEntryView: View {
    let entry: ComplicationEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                circularView
            case .accessoryCorner:
                cornerView
            case .accessoryInline:
                inlineView
            case .accessoryRectangular:
                rectangularView
            default:
                inlineView
            }
        }
        // Required so widget previews and runtime rendering have a valid widget container.
        .containerBackground(for: .widget) {
            Color.clear
        }
    }

    private var nextPickup: WidgetPickupSnapshot? {
        if case let .loaded(pickups, _) = entry.state {
            return pickups.first
        }
        return nil
    }

    // For single-slot complication families we switch away from "today" after 12:00.
    private var singleDisplayPickup: WidgetPickupSnapshot? {
        guard case let .loaded(pickups, _) = entry.state else {
            return nil
        }
        return adjustedSingleDisplayPickup(from: pickups)
    }

    private var secondaryPickup: WidgetPickupSnapshot? {
        if case let .loaded(pickups, _) = entry.state, pickups.count > 1 {
            return pickups[1]
        }
        return nil
    }

    // Single-slot families (circular/corner/inline) share one target day.
    private var singleDayDisplayPickups: [WidgetPickupSnapshot] {
        guard case let .loaded(pickups, _) = entry.state,
              let selected = adjustedSingleDisplayPickup(from: pickups) else {
            return []
        }
        return pickups.filter { calendar.isDate($0.date, inSameDayAs: selected.date) }
    }

    private var circularView: some View {
        Group {
            if let firstCircularPickup = singleDayDisplayPickups.first {
                CircularPickupPieView(
                    pickups: singleDayDisplayPickups,
                    overlayText: circularOverlayText(for: firstCircularPickup.date)
                )
                .padding(2)
                .widgetLabel {
                    Text(compactRelativeText(for: firstCircularPickup.date))
                }
            } else {
                ZStack {
                    Circle()
                        .fill(Color.secondary.opacity(0.25))
                    Image(systemName: fallbackSymbolName)
                        .font(.system(size: 16, weight: .bold))
                }
                .padding(2)
                .widgetLabel { Text("--") }
            }
        }
    }

    private var cornerView: some View {
        Group {
            if let firstPickup = singleDayDisplayPickups.first,
               let summary = cornerSummaryText {
                Image(systemName: firstPickup.type.symbolName)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(firstPickup.type.tintColor)
                    .widgetAccentable()
                    .widgetCurvesContent()
                    .widgetLabel {
                        Text(summary)
                    }
            } else {
                Image(systemName: fallbackSymbolName)
                    .widgetCurvesContent()
                    .widgetLabel {
                        Text("--")
                    }
            }
        }
    }

    private var inlineView: some View {
        Group {
            if let summary = inlineSummaryText {
                if singleDayDisplayPickups.count == 1, let firstPickup = singleDayDisplayPickups.first {
                    Text("\(Image(systemName: firstPickup.type.symbolName)) \(summary)")
                } else {
                    Text(summary)
                }
            } else {
                Text(fallbackInlineText)
            }
        }
    }

    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Nächster Termin")
                .font(.caption2)
                .foregroundStyle(.secondary)

            if let nextPickup {
                complicationRow(for: nextPickup)
                if let secondaryPickup {
                    complicationRow(for: secondaryPickup)
                }
            } else {
                RectangularComplicationFallbackView(
                    symbol: rectangularFallbackSymbolName,
                    text: rectangularFallbackText
                )
            }
        }
    }

    private func complicationRow(for pickup: WidgetPickupSnapshot) -> some View {
        HStack(spacing: 5) {
            Image(systemName: pickup.type.symbolName)
                .font(.caption2.weight(.bold))
                .foregroundStyle(pickup.type.tintColor)
                .widgetAccentable()

            Text("\(inlineRelativeText(for: pickup.date)) · \(pickup.type.inlineName)")
                .font(.caption2)
                .lineLimit(1)
        }
    }

    private var fallbackSymbolName: String {
        switch entry.state {
        case .noAddress: return "mappin.slash"
        case .noData: return "tray"
        case .loaded: return "calendar"
        }
    }

    private var fallbackInlineText: String {
        switch entry.state {
        case .noAddress: return "Abfall: Keine Adresse"
        case .noData: return "Abfall: Keine Termine"
        case .loaded: return "Abfall"
        }
    }

    private var rectangularFallbackSymbolName: String {
        switch entry.state {
        case .noAddress:
            return "mappin.slash"
        case .noData, .loaded:
            return "tray"
        }
    }

    private var rectangularFallbackText: String {
        switch entry.state {
        case .noAddress:
            return "Keine Adresse"
        case .noData, .loaded:
            return "Keine Termine"
        }
    }

    private func compactRelativeText(for date: Date) -> String {
        let days = daysUntil(date)
        if days <= 0 { return "Heute" }
        if days == 1 { return "Morg." }
        if days == 2 { return "2T" }
        return "\(days)T"
    }

    private func circularOverlayText(for date: Date) -> String {
        let days = daysUntil(date)
        if days <= 0 { return "H" }
        return "+\(days)"
    }

    private func inlineRelativeText(for date: Date) -> String {
        PickupCalendar.relative(date)
    }

    private var cornerSummaryText: String? {
        if singleDayDisplayPickups.count == 1, let firstPickup = singleDayDisplayPickups.first {
            return "\(firstPickup.type.compactName) \(compactRelativeText(for: firstPickup.date))"
        }
        return multiDaySummary(maxVisibleTypes: 2, useCompactDayToken: true)
    }

    private var inlineSummaryText: String? {
        if singleDayDisplayPickups.count == 1, let firstPickup = singleDayDisplayPickups.first {
            return "\(firstPickup.type.inlineName) \(inlineRelativeText(for: firstPickup.date))"
        }
        return multiDaySummary(maxVisibleTypes: 3, useCompactDayToken: false)
    }

    private func multiDaySummary(maxVisibleTypes: Int, useCompactDayToken: Bool) -> String? {
        guard let firstPickup = singleDayDisplayPickups.first else { return nil }
        let typeText = compactTypeList(for: singleDayDisplayPickups, maxVisible: maxVisibleTypes)
        let whenText = useCompactDayToken ? compactWhenToken(for: firstPickup.date) : inlineWhenToken(for: firstPickup.date)
        return "\(typeText) \(whenText)"
    }

    private func compactTypeList(for pickups: [WidgetPickupSnapshot], maxVisible: Int) -> String {
        var seen = Set<String>()
        let uniqueNames = pickups.compactMap { pickup -> String? in
            let name = pickup.type.shortName
            guard !seen.contains(name) else { return nil }
            seen.insert(name)
            return name
        }

        guard uniqueNames.count > maxVisible else {
            return uniqueNames.joined(separator: "/")
        }

        let visible = uniqueNames.prefix(maxVisible).joined(separator: "/")
        return "\(visible)/…"
    }

    private func compactWhenToken(for date: Date) -> String {
        let days = daysUntil(date)
        if days <= 0 { return "H" }
        return "+\(days)"
    }

    private func inlineWhenToken(for date: Date) -> String {
        let days = daysUntil(date)
        if days <= 0 { return "heute" }
        return "+\(days)"
    }

    private func daysUntil(_ date: Date) -> Int {
        let start = calendar.startOfDay(for: Date())
        let target = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: start, to: target).day ?? 0
    }

    private func adjustedSingleDisplayPickup(from pickups: [WidgetPickupSnapshot]) -> WidgetPickupSnapshot? {
        guard let firstPickup = pickups.first else { return nil }
        guard calendar.isDateInToday(firstPickup.date) else { return firstPickup }

        let now = Date()
        let todayStart = calendar.startOfDay(for: now)
        guard let noonToday = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: todayStart),
              now >= noonToday else {
            return firstPickup
        }

        return pickups.first(where: { !calendar.isDateInToday($0.date) }) ?? firstPickup
    }
}

private struct WatchWeekRectangularComplicationEntryView: View {
    let entry: ComplicationEntry
    private let dayCount = 4

    var body: some View {
        Group {
            switch entry.state {
            case .noAddress:
                RectangularComplicationFallbackView(symbol: "mappin.slash", text: "Keine Adresse")
            case .noData:
                RectangularComplicationFallbackView(symbol: "tray", text: "Keine Termine")
            case let .loaded(pickups, _):
                weekView(with: pickups)
            }
        }
        .containerBackground(for: .widget) {
            Color.clear
        }
    }

    private func weekView(with pickups: [WidgetPickupSnapshot]) -> some View {
        let days = nextDays(count: dayCount)

        return VStack(alignment: .leading, spacing: 4) {
            Text("Abfallkalender")
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary.opacity(0.85))

            HStack(spacing: 3) {
                ForEach(days, id: \.self) { day in
                    WeekMiniDayCell(date: day, pickups: pickupsForDay(day, from: pickups))
                }
            }
        }
    }

    private func nextDays(count: Int) -> [Date] {
        let today = calendar.startOfDay(for: Date())
        return (0..<count).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today)
        }
    }

    private func pickupsForDay(_ day: Date, from pickups: [WidgetPickupSnapshot]) -> [WidgetPickupSnapshot] {
        pickups.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }
}

private struct RectangularComplicationFallbackView: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption2.weight(.bold))
            Text(text)
                .font(.caption2)
                .lineLimit(1)
        }
    }
}

private struct WeekMiniDayCell: View {
    let date: Date
    let pickups: [WidgetPickupSnapshot]

    var body: some View {
        VStack(spacing: 2) {
            Text(shortWeekday(from: date))
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if uniqueTypes.isEmpty {
                Text("–")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 1) {
                    ForEach(Array(uniqueTypes.prefix(2).enumerated()), id: \.offset) { _, type in
                        Image(systemName: type.symbolName)
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(type.tintColor)
                    }

                    if uniqueTypes.count > 2 {
                        Text("+\(uniqueTypes.count - 2)")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 30)
        .padding(.vertical, 2)
        .background(cellBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(isToday ? Color.orange.opacity(0.90) : Color.clear, lineWidth: 1)
        )
    }

    private var uniqueTypes: [WasteType] {
        var seen = Set<String>()
        return pickups.compactMap { pickup in
            guard !seen.contains(pickup.typeRawValue) else { return nil }
            seen.insert(pickup.typeRawValue)
            return pickup.type
        }
    }

    private var isToday: Bool {
        calendar.isDateInToday(date)
    }

    private var cellBackground: Color {
        if isToday {
            return Color.orange.opacity(0.14)
        }
        if calendar.isDateInWeekend(date) {
            return Color.secondary.opacity(0.20)
        }
        return Color.secondary.opacity(0.11)
    }

    private func shortWeekday(from date: Date) -> String {
        shortWeekdayFormatter.string(from: date)
            .replacingOccurrences(of: ".", with: "")
    }
}

private struct CircularPickupPieView: View {
    let pickups: [WidgetPickupSnapshot]
    let overlayText: String
    private let startAngle = Angle.degrees(-45)

    var body: some View {
        let safePickups = Array(pickups.prefix(6))
        let segmentCount = max(1, safePickups.count)
        let segmentDegrees = 360.0 / Double(segmentCount)

        return ZStack {
            ForEach(Array(safePickups.enumerated()), id: \.offset) { index, pickup in
                let start = Angle.degrees(startAngle.degrees + Double(index) * segmentDegrees)
                let end = Angle.degrees(startAngle.degrees + Double(index + 1) * segmentDegrees)

                CircularSlice(startAngle: start, endAngle: end)
                    .fill(pickup.type.tintColor.opacity(0.30))

                Image(systemName: pickup.type.symbolName)
                    .font(.system(size: 17, weight: .black))
                    .foregroundStyle(pickup.type.tintColor)
                    .widgetAccentable()
                    .clipShape(CircularSlice(startAngle: start, endAngle: end))
            }

            CircularSliceSeparators(count: segmentCount, startAngle: startAngle)

            Text(overlayText)
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.30), in: Capsule())
        }
    }
}

private struct CircularSlice: Shape {
    let startAngle: Angle
    let endAngle: Angle

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        path.move(to: center)
        path.addArc(
            center: center,
            radius: radius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

private struct CircularSliceSeparators: View {
    let count: Int
    let startAngle: Angle

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            let radius = min(proxy.size.width, proxy.size.height) / 2
            let segmentDegrees = 360.0 / Double(max(1, count))

            Canvas { context, _ in
                guard count > 1 else { return }
                for idx in 0..<count {
                    let angle = Angle.degrees(startAngle.degrees + Double(idx) * segmentDegrees)
                    let end = CGPoint(
                        x: center.x + CGFloat(cos(angle.radians)) * radius,
                        y: center.y + CGFloat(sin(angle.radians)) * radius
                    )

                    var line = Path()
                    line.move(to: center)
                    line.addLine(to: end)
                    context.stroke(line, with: .color(.white.opacity(0.95)), lineWidth: 1)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private var calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "de_DE")
    calendar.firstWeekday = 2
    return calendar
}()

private var shortWeekdayFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "de_DE")
    formatter.dateFormat = "EE"
    return formatter
}()

#if DEBUG
private extension ComplicationEntry {
    static var previewLoaded: ComplicationEntry {
        ComplicationEntry(
            date: Date(),
            state: .loaded(
                pickups: [
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(86_400), typeRawValue: WasteType.bioabfall.rawValue, iconURLString: nil),
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(2 * 86_400), typeRawValue: WasteType.restabfall.rawValue, iconURLString: nil),
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(2 * 86_400), typeRawValue: WasteType.papier.rawValue, iconURLString: nil)
                ],
                lastUpdated: Date()
            )
        )
    }

    static var previewLoadedTwoSameDay: ComplicationEntry {
        ComplicationEntry(
            date: Date(),
            state: .loaded(
                pickups: [
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(86_400), typeRawValue: WasteType.bioabfall.rawValue, iconURLString: nil),
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(86_400), typeRawValue: WasteType.restabfall.rawValue, iconURLString: nil)
                ],
                lastUpdated: Date()
            )
        )
    }

    static var previewLoadedThreeSameDay: ComplicationEntry {
        ComplicationEntry(
            date: Date(),
            state: .loaded(
                pickups: [
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(86_400), typeRawValue: WasteType.bioabfall.rawValue, iconURLString: nil),
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(86_400), typeRawValue: WasteType.restabfall.rawValue, iconURLString: nil),
                    WidgetPickupSnapshot(date: Date().addingTimeInterval(86_400), typeRawValue: WasteType.papier.rawValue, iconURLString: nil)
                ],
                lastUpdated: Date()
            )
        )
    }

    static var previewNoAddress: ComplicationEntry {
        ComplicationEntry(date: Date(), state: .noAddress)
    }

    static var previewNoData: ComplicationEntry {
        ComplicationEntry(date: Date(), state: .noData)
    }
}

struct AbfallWatchComplicationWidget_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            
            WatchComplicationEntryView(entry: .previewLoaded)
                .previewContext(WidgetPreviewContext(family: .accessoryCircular))
                .previewDisplayName("Circ.")
            
            WatchComplicationEntryView(entry: .previewLoadedTwoSameDay)
                .previewContext(WidgetPreviewContext(family: .accessoryCircular))
                .previewDisplayName("Circ. 2 Term.")

            WatchComplicationEntryView(entry: .previewLoadedThreeSameDay)
                .previewContext(WidgetPreviewContext(family: .accessoryCircular))
                .previewDisplayName("Circ. 3 Term.")
            
            WatchComplicationEntryView(entry: .previewLoaded)
                .previewContext(WidgetPreviewContext(family: .accessoryCorner))
                .previewDisplayName("Corner")

            WatchComplicationEntryView(entry: .previewLoadedTwoSameDay)
                .previewContext(WidgetPreviewContext(family: .accessoryCorner))
                .previewDisplayName("Corn. 2 Term.")

            WatchComplicationEntryView(entry: .previewLoadedThreeSameDay)
                .previewContext(WidgetPreviewContext(family: .accessoryCorner))
                .previewDisplayName("Corn. 3 Term.")
            
            WatchComplicationEntryView(entry: .previewLoaded)
                .previewContext(WidgetPreviewContext(family: .accessoryInline))
                .previewDisplayName("Inline")

            WatchComplicationEntryView(entry: .previewLoadedTwoSameDay)
                .previewContext(WidgetPreviewContext(family: .accessoryInline))
                .previewDisplayName("Inline · 2 Termine")

            WatchComplicationEntryView(entry: .previewLoadedThreeSameDay)
                .previewContext(WidgetPreviewContext(family: .accessoryInline))
                .previewDisplayName("Inline · 3 Termine")

            WatchComplicationEntryView(entry: .previewLoaded)
                .previewContext(WidgetPreviewContext(family: .accessoryRectangular))
                .previewDisplayName("Rectangular")

            WatchWeekRectangularComplicationEntryView(entry: .previewLoaded)
                .previewContext(WidgetPreviewContext(family: .accessoryRectangular))
                .previewDisplayName("Rect. Woche · 4 Tage")

            WatchComplicationEntryView(entry: .previewNoAddress)
                .previewContext(WidgetPreviewContext(family: .accessoryInline))
                .previewDisplayName("Inline · Keine Adresse")

            WatchComplicationEntryView(entry: .previewNoData)
                .previewContext(WidgetPreviewContext(family: .accessoryRectangular))
                .previewDisplayName("Rectangular · Keine Daten")

            WatchWeekRectangularComplicationEntryView(entry: .previewNoData)
                .previewContext(WidgetPreviewContext(family: .accessoryRectangular))
                .previewDisplayName("Rect. Woche · Keine Daten")
        }
    }
}
#endif
