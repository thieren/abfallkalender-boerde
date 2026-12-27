import SwiftUI

struct ScheduleCardView: View {
    @ScaledMetric(relativeTo: .body) private var cardWidth: CGFloat = 320
    @Environment(\.dynamicTypeSize) private var typeSize

    private var columns: [GridItem] {
        typeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: cardWidth), spacing: 14, alignment: .top)]
    }
    @ObservedObject var viewModel: HomeViewModel
    @Binding var displayMode: ScheduleDisplayMode

    @State private var selectedMonthDetail: MonthDetailSelection?
    @State private var width: CGFloat = 0
    @State private var calendarMode: ScheduleDisplayMode = .month

    private var split: Bool {
        !typeSize.isAccessibilitySize && width >= max(680, cardWidth * 2 + 24)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Abfalltermine")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                if viewModel.isLoading {
                    ProgressView()
                        .tint(.white)
                }
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if !split, viewModel.hasSavedAddress, !viewModel.pickups.isEmpty {
                Picker("Ansicht", selection: $displayMode) {
                    ForEach(ScheduleDisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .tint(Color.white.opacity(0.26))
                .environment(\.colorScheme, .dark)
            }

            if !split, shouldShowLegend {
                wasteTypeLegend
            }

            if !viewModel.hasSavedAddress {
                Text("Bitte zuerst eine Adresse in den Einstellungen auswählen.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.78))
                    .padding(.vertical, 12)
            } else if viewModel.pickups.isEmpty {
                Text(viewModel.isLoading ? "Lade Termine..." : "Noch keine Termine geladen")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.78))
                    .padding(.vertical, 12)
            } else if displayedPickups.isEmpty {
                Text("Keine Termine für die aktuell gewählten Entsorgungsarten.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.78))
                    .padding(.vertical, 12)
            } else if split {
                splitSchedule
            } else {
                scheduleContent
            }

#if DEBUG
            Text(lastUpdatedText)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.65))
#endif
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: displayMode, initial: true) { _, mode in
            if mode != .list { calendarMode = mode }
        }
        .onChange(of: split) { selectedMonthDetail = nil }
    }

    private var splitSchedule: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Nächste Abholungen").font(.headline).foregroundStyle(.white)
                ForEach(listSections) { section in listSectionView(section) }
            }
            .frame(width: max(cardWidth, width * 0.41))
            VStack(alignment: .leading, spacing: 12) {
                Picker("Kalender", selection: $calendarMode) {
                    Text("Woche").tag(ScheduleDisplayMode.week)
                    Text("Monat").tag(ScheduleDisplayMode.month)
                }
                .pickerStyle(.segmented)
                .environment(\.colorScheme, .dark)
                if viewModel.showsLegendInSchedule && !legendTypes.isEmpty { wasteTypeLegend }
                calendarCards(mode: calendarMode, columns: [GridItem(.flexible())])
            }
        }
    }

    @ViewBuilder
    private var scheduleContent: some View {
        switch displayMode {
        case .list:
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(listSections) { section in
                    listSectionView(section)
                }
            }
        case .week, .month:
            calendarCards(mode: displayMode, columns: columns)
        }
    }

    private func calendarCards(mode: ScheduleDisplayMode, columns: [GridItem]) -> some View {
        let index = pickupsByDay
        return LazyVGrid(columns: columns, spacing: 14) {
            if mode == .week {
                ForEach(weekStartsForDisplay, id: \.self) { weekStart in
                    weekCard(weekStart: weekStart, index: index)
                }
            } else {
                ForEach(monthStartsForDisplay, id: \.self) { monthStart in
                    monthCard(monthStart: monthStart, index: index)
                }
            }
        }
    }

    private func scheduleRow(for pickup: WastePickup) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Image(systemName: pickup.type.symbolName)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(pickup.type.tintColor, in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(pickup.type.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(fullDateText(for: pickup.date))
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.76))
            }

            Text(daysUntilText(for: pickup.date))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.20), in: Capsule())
                .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 10)
        .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func listSectionView(_ section: ScheduleListSection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(section.title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white.opacity(0.86))

            if section.pickups.isEmpty {
                Text("Keine Termine")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.66))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 6) {
                    ForEach(section.pickups) { pickup in
                        scheduleRow(for: pickup)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
    }

    private func weekCard(weekStart: Date, index: [Date: [WastePickup]]) -> some View {
        let weekEnd = displayCalendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        let weekEvents = pickupsForWeek(start: weekStart)

        return VStack(alignment: .leading, spacing: 8) {
            Text("KW \(displayCalendar.component(.weekOfYear, from: weekStart)) • \(shortDayMonthText(for: weekStart)) - \(shortDayMonthText(for: weekEnd))")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white.opacity(0.84))

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                ForEach(0..<7, id: \.self) { offset in
                    let day = displayCalendar.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
                    let dayPickups = index[displayCalendar.startOfDay(for: day)] ?? []
                    let dayTypes = uniqueTypes(from: dayPickups)
                    let isWeekend = displayCalendar.isDateInWeekend(day)
                    let isToday = displayCalendar.isDateInToday(day)

                    VStack(spacing: 4) {
                        Text(shortWeekdayText(for: day))
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.72))
                        Text(day.formatted(.dateTime.day()))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.94))

                        if dayPickups.isEmpty {
                            Spacer()
                                .frame(height: 18)
                        } else {
                            VStack(spacing: 3) {
                                ForEach(dayTypes.prefix(3), id: \.rawValue) { type in
                                    Image(systemName: type.symbolName)
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 16, height: 16)
                                        .background(type.tintColor, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                }
                                if dayTypes.count > 3 {
                                    Text("+\(dayTypes.count - 3)")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.8))
                                }
                            }
                            .frame(minHeight: 18)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 74)
                    .padding(.vertical, 4)
                    .background(
                        dayBackgroundColor(isWeekend: isWeekend, hasPickup: !dayPickups.isEmpty),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(isToday ? Color.orange.opacity(0.85) : Color.clear, lineWidth: 2)
                    }
                }
            }

            if weekEvents.isEmpty {
                Text("Keine Entleerung in dieser Woche")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.74))
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(weekEvents.enumerated()), id: \.element.id) { index, pickup in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text("• \(shortWeekdayDayMonthText(for: pickup.date)): \(pickup.type.title)")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.82))
                                Spacer()
                                Text(daysUntilText(for: pickup.date))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.76))
                            }

                            if index > 0 {
                                Text(gapText(from: weekEvents[index - 1].date, to: pickup.date))
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.66))
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.20), lineWidth: 1)
        )
    }

    private func monthCard(monthStart: Date, index: [Date: [WastePickup]]) -> some View {
        let weekdaySymbols = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        let monthItems = monthGridItems(for: monthStart)

        return VStack(alignment: .leading, spacing: 8) {
            Text(monthYearText(for: monthStart))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white.opacity(0.84))

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.74))
                        .frame(maxWidth: .infinity)
                }

                ForEach(Array(monthItems.enumerated()), id: \.offset) { _, item in
                    monthDayCell(for: item, index: index)
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.20), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func monthDayCell(for day: Date?, index: [Date: [WastePickup]]) -> some View {
        if let day {
            let dayPickups = index[displayCalendar.startOfDay(for: day)] ?? []
            let dayTypes = uniqueTypes(from: dayPickups)
            let isWeekend = displayCalendar.isDateInWeekend(day)
            let isToday = displayCalendar.isDateInToday(day)
            let isSelected = selectedMonthDetail.map { displayCalendar.isDate($0.date, inSameDayAs: day) } ?? false

            Button {
                guard !dayPickups.isEmpty else {
                    selectedMonthDetail = nil
                    return
                }

                if isSelected {
                    selectedMonthDetail = nil
                } else {
                    selectedMonthDetail = MonthDetailSelection(date: day, pickups: dayPickups)
                }
            } label: {
                VStack(spacing: 3) {
                    Text(day.formatted(.dateTime.day()))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(dayPickups.isEmpty ? Color.white.opacity(0.88) : Color.white)

                    HStack(spacing: 2) {
                        ForEach(dayTypes.prefix(3), id: \.rawValue) { type in
                            Circle()
                                .fill(type.tintColor)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .frame(height: 6)
                }
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(
                    dayBackgroundColor(isWeekend: isWeekend, hasPickup: !dayPickups.isEmpty, emphasizedFilled: true),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(isToday ? Color.orange.opacity(0.85) : Color.clear, lineWidth: 1.8)
                }
            }
            .buttonStyle(.plain)
            // Inline popover keeps the user in the calendar context instead of opening another sheet.
            .popover(
                isPresented: Binding(
                    get: { isSelected },
                    set: { newValue in
                        if !newValue {
                            selectedMonthDetail = nil
                        }
                    }
                ),
                attachmentAnchor: .rect(.bounds),
                arrowEdge: .bottom
            ) {
                monthInlineDetail(for: day, pickups: dayPickups)
                    .presentationCompactAdaptation(.popover)
            }
            .zIndex(isSelected ? 2 : 0)
        } else {
            Color.clear
                .frame(height: 46)
        }
    }

    private var displayCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "de_DE")
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }

    private var displayedPickups: [WastePickup] {
        viewModel.filteredPickups
    }

    private var listSections: [ScheduleListSection] {
        PickupCalendar.sections(displayedPickups)
    }

    private var legendTypes: [WasteType] {
        viewModel.availableWasteTypes
            .filter { viewModel.isWasteTypeVisible($0) }
            .sorted(by: { $0.rawValue < $1.rawValue })
    }

    private var shouldShowLegend: Bool {
        viewModel.showsLegendInSchedule && displayMode != .list && !displayedPickups.isEmpty && !legendTypes.isEmpty
    }

    private var wasteTypeLegend: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Legende")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.74))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6)], spacing: 6) {
                ForEach(legendTypes, id: \.rawValue) { type in
                    HStack(spacing: 6) {
                        Image(systemName: type.symbolName)
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 14, height: 14)
                            .background(type.tintColor, in: RoundedRectangle(cornerRadius: 4, style: .continuous))

                        Text(type.title)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.84))
                            .lineLimit(1)

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
    }

    private var pickupsByDay: [Date: [WastePickup]] {
        Dictionary(grouping: displayedPickups) { displayCalendar.startOfDay(for: $0.date) }
    }

    private var weekStartsForDisplay: [Date] {
        guard let start = displayCalendar.dateInterval(of: .weekOfYear, for: Date())?.start else {
            return []
        }
        return (0..<6).compactMap { displayCalendar.date(byAdding: .weekOfYear, value: $0, to: start) }
    }

    private var monthStartsForDisplay: [Date] {
        let comps = displayCalendar.dateComponents([.year, .month], from: Date())
        guard let currentMonth = displayCalendar.date(from: comps) else {
            return []
        }
        return (0..<3).compactMap { displayCalendar.date(byAdding: .month, value: $0, to: currentMonth) }
    }

    private func pickupsForWeek(start: Date) -> [WastePickup] {
        guard let end = displayCalendar.date(byAdding: .day, value: 7, to: start) else { return [] }
        return displayedPickups.filter { $0.date >= start && $0.date < end }
    }

    // Build a monday-based month grid with leading empty cells.
    private func monthGridItems(for monthStart: Date) -> [Date?] {
        guard let days = displayCalendar.range(of: .day, in: .month, for: monthStart) else {
            return []
        }

        let weekday = displayCalendar.component(.weekday, from: monthStart)
        let mondayBasedOffset = (weekday + 5) % 7

        var items: [Date?] = Array(repeating: nil, count: mondayBasedOffset)
        items.reserveCapacity(mondayBasedOffset + days.count)

        for day in days {
            if let date = displayCalendar.date(byAdding: .day, value: day - 1, to: monthStart) {
                items.append(date)
            }
        }

        return items
    }

    private func uniqueTypes(from pickups: [WastePickup]) -> [WasteType] {
        Array(Set(pickups.map(\.type))).sorted(by: { $0.rawValue < $1.rawValue })
    }

    private func monthInlineDetail(for day: Date, pickups: [WastePickup]) -> some View {
        let types = uniqueTypes(from: pickups)

        return VStack(alignment: .leading, spacing: 10) {
            Text(detailedDateText(for: day))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.76))

            ForEach(types, id: \.rawValue) { type in
                HStack(spacing: 8) {
                    Image(systemName: type.symbolName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(type.tintColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text(type.title)
                        .font(.footnote)
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: 220, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

#if DEBUG
    private var lastUpdatedText: String {
        guard let lastUpdated = viewModel.lastUpdated else {
            return "Noch keine Aktualisierung durchgeführt"
        }
        return "Zuletzt aktualisiert: \(lastUpdatedTextFormatter.string(from: lastUpdated))"
    }
#endif

    private func fullDateText(for date: Date) -> String {
        fullDateFormatter.string(from: date)
    }

    private func shortWeekdayText(for date: Date) -> String {
        shortWeekdayFormatter.string(from: date)
    }

    private func shortDayMonthText(for date: Date) -> String {
        shortDayMonthFormatter.string(from: date)
    }

    private func shortWeekdayDayMonthText(for date: Date) -> String {
        shortWeekdayDayMonthFormatter.string(from: date)
    }

    private func monthYearText(for date: Date) -> String {
        monthYearFormatter.string(from: date)
    }

    private func detailedDateText(for date: Date) -> String {
        detailedDateFormatter.string(from: date)
    }

    private func daysUntilText(for date: Date) -> String {
        PickupCalendar.relative(date)
    }

    private func gapText(from startDate: Date, to endDate: Date) -> String {
        let start = displayCalendar.startOfDay(for: startDate)
        let end = displayCalendar.startOfDay(for: endDate)
        let days = displayCalendar.dateComponents([.day], from: start, to: end).day ?? 0

        if days <= 0 { return "gleicher Tag" }
        if days == 1 { return "1 Tag Abstand" }
        return "\(days) Tage Abstand"
    }

    private func dayBackgroundColor(isWeekend: Bool, hasPickup: Bool, emphasizedFilled: Bool = false) -> Color {
        /*if hasPickup {
            if isWeekend {
                return emphasizedFilled ? Color.white.opacity(0.24) : Color.white.opacity(0.20)
            }
            return emphasizedFilled ? Color.white.opacity(0.34) : Color.white.opacity(0.28)
        }*/

        return isWeekend ? Color.white.opacity(0.13) : Color.white.opacity(0.06)
    }
}

private let germanLocale = Locale(identifier: "de_DE")

private let shortWeekdayFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = germanLocale
    formatter.timeZone = .current
    formatter.dateFormat = "ccc"
    return formatter
}()

private let shortDayMonthFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = germanLocale
    formatter.timeZone = .current
    formatter.dateFormat = "d. LLL"
    return formatter
}()

private let shortWeekdayDayMonthFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = germanLocale
    formatter.timeZone = .current
    formatter.dateFormat = "ccc d. LLL"
    return formatter
}()

private let fullDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = germanLocale
    formatter.timeZone = .current
    formatter.dateFormat = "ccc, d. MMMM yyyy"
    return formatter
}()

private let monthYearFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = germanLocale
    formatter.timeZone = .current
    formatter.dateFormat = "LLLL yyyy"
    return formatter
}()

private let detailedDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = germanLocale
    formatter.timeZone = .current
    formatter.dateFormat = "EEEE, d. MMMM yyyy"
    return formatter
}()

#if DEBUG
private let lastUpdatedTextFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = germanLocale
    formatter.timeZone = .current
    formatter.dateFormat = "d. LLLL yyyy, HH:mm:ss"
    return formatter
}()
#endif

struct ScheduleCardView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            ScheduleCardPreviewContainer(mode: .list)
                .previewDisplayName("Liste")

            ScheduleCardPreviewContainer(mode: .week)
                .previewDisplayName("Woche")

            ScheduleCardPreviewContainer(mode: .month)
                .previewDisplayName("Monat")

            ScheduleCardPreviewContainer(mode: .week)
                .previewLayout(.fixed(width: 890, height: 626))
                .previewDisplayName("Duo · Woche")

            ScheduleCardPreviewContainer(mode: .month)
                .previewLayout(.fixed(width: 890, height: 626))
                .previewDisplayName("Duo · Monat")

            ScheduleCardPreviewContainer(mode: .list)
                .dynamicTypeSize(.accessibility1)
                .previewLayout(.fixed(width: 350, height: 680))
                .previewDisplayName("Kompakt · Große Schrift")
        }
    }
}

@MainActor
private struct ScheduleCardPreviewContainer: View {
    @StateObject private var viewModel: HomeViewModel
    @State private var hasLoaded = false

    private let mode: ScheduleDisplayMode

    init(mode: ScheduleDisplayMode) {
        self.mode = mode
        _viewModel = StateObject(wrappedValue: PreviewFactory.makeHomeViewModel())
    }

    var body: some View {
        ScheduleCardView(viewModel: viewModel, displayMode: .constant(mode))
            .padding()
            .background(Color.black.opacity(0.2))
            .task {
                guard !hasLoaded else { return }
                hasLoaded = true
                await viewModel.refreshSchedule()
            }
    }
}
