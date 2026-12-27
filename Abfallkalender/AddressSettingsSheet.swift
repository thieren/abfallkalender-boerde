import SwiftUI
import CoreLocation
import CoreLocationUI
import MapKit

struct AddressSettingsSheet: View {
    @ObservedObject var viewModel: HomeViewModel
    var addressOnly = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var locating = false
    @State private var locationHint = ""
    @State private var cityQuery = ""
    @State private var streetQuery = ""
    @State private var houseNumberQuery = ""
    @State private var selectedDefaultDisplayMode: ScheduleDisplayMode = .list

    var body: some View {
        NavigationStack {
            Group {
                if addressOnly {
                    addressSettingsPage
                } else {
                    settingsMenu
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }
                }
            }
            .task {
                await viewModel.prepareAddressSelection()
                syncQueriesFromSelection()
                syncDefaultDisplayModeFromViewModel()
            }
            .onChange(of: cityQuery) { _, newValue in
                handleCityQueryChanged(newValue)
            }
            .onChange(of: streetQuery) { _, newValue in
                handleStreetQueryChanged(newValue)
            }
            .onChange(of: houseNumberQuery) { _, newValue in
                handleHouseNumberQueryChanged(newValue)
            }
            .onChange(of: viewModel.defaultDisplayModeRawValue) { _, _ in
                syncDefaultDisplayModeFromViewModel()
            }
            .onChange(of: selectedDefaultDisplayMode) { _, newValue in
                guard viewModel.defaultDisplayModeRawValue != newValue.rawValue else { return }
                viewModel.setDefaultDisplayModeRawValue(newValue.rawValue)
            }
        }
    }

    private var settingsMenu: some View {
        ZStack {
            backgroundGradient.ignoresSafeArea()

            List {
                Section {
                    NavigationLink {
                        addressSettingsPage
                    } label: {
                        settingsMenuRow(
                            title: "Adresse",
                            subtitle: viewModel.savedAddressDisplayText,
                            icon: "mappin.and.ellipse",
                            accent: Color(red: 0.20, green: 0.48, blue: 0.85)
                        )
                    }

                    NavigationLink {
                        displaySettingsPage
                    } label: {
                        settingsMenuRow(
                            title: "Anzeige",
                            subtitle: displaySummaryText,
                            icon: "paintbrush.pointed",
                            accent: Color(red: 0.27, green: 0.62, blue: 0.43)
                        )
                    }

                    NavigationLink {
                        remindersSettingsPage
                    } label: {
                        settingsMenuRow(
                            title: "Erinnerungen",
                            subtitle: reminderSummaryText,
                            icon: "bell.badge.fill",
                            accent: Color(red: 0.86, green: 0.48, blue: 0.22)
                        )
                    }
#if DEBUG
                    NavigationLink {
                        RefreshHistoryView(model: viewModel)
                    } label: {
                        settingsMenuRow(title: "Aktualisierungen", subtitle: "Letzte 10 Versuche · Debug",
                                        icon: "clock.arrow.circlepath", accent: .indigo)
                    }
#endif
                }
                .listRowBackground(menuRowBackground)

                Section {
                    NavigationLink {
                        ProjectInfoView()
                    } label: {
                        settingsMenuRow(
                            title: "Info",
                            subtitle: "Projekt, Datenquelle und GitHub",
                            icon: "info.circle.fill",
                            accent: .teal
                        )
                    }
                }
                .listRowBackground(menuRowBackground)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Einstellungen")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var backgroundGradient: LinearGradient {
        if colorScheme == .dark {
            return LinearGradient(
                colors: [Color(red: 0.11, green: 0.14, blue: 0.18), Color(red: 0.08, green: 0.12, blue: 0.17)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }

        return LinearGradient(
            colors: [Color(red: 0.95, green: 0.98, blue: 0.96), Color(red: 0.88, green: 0.95, blue: 0.99)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var menuRowBackground: Color {
        colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.70)
    }

    private var insetCardBackground: Color {
        colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.55)
    }

    private var displaySummaryText: String {
        let mode = ScheduleDisplayMode(rawValue: viewModel.defaultDisplayModeRawValue)?.title ?? ScheduleDisplayMode.list.title
        let legendText = viewModel.showsLegendInSchedule ? "Legende an" : "Legende aus"
        return "Standard: \(mode) · \(legendText)"
    }

    private var reminderSummaryText: String {
        guard viewModel.remindersEnabled else {
            return "Aus"
        }

        let summaries = viewModel.reminderRules.prefix(2).map(reminderRuleSummary)
        let suffix = viewModel.reminderRules.count > 2 ? " +\(viewModel.reminderRules.count - 2)" : ""
        return "An · \(summaries.joined(separator: " · "))\(suffix)"
    }

    private func settingsMenuRow(title: String, subtitle: String, icon: String, accent: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    private var addressSettingsPage: some View {
        settingsPageContainer(
            title: "Adresse",
            subtitle: "Wähle Ort, Straße und Hausnummer in dieser Reihenfolge aus."
        ) {
            VStack(alignment: .leading, spacing: 8) {
                if locating {
                    ProgressView("Standort wird ermittelt …")
                    Button("Abbrechen") { locating = false }
                } else {
                    LocationButton(.currentLocation) {
                        locationHint = ""
                        locating = true
                    }
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(.white)
                    .tint(.blue)
                    .cornerRadius(12)
                    .disabled(viewModel.cityOptions.isEmpty || viewModel.isLoadingCities ||
                              viewModel.isLoadingStreets || viewModel.isLoadingHouseNumbers)
                }
                Text(locationHint.isEmpty ? "Einmalig über Apple Karten vorausfüllen. Gespeichert wird erst nach Bestätigung." : locationHint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .task(id: locating) {
                guard locating else { return }
                await locate()
                if !Task.isCancelled { locating = false }
            }
            .onDisappear { locating = false }

            Group { addressSettingsContent }
                .disabled(locating)
        }
    }

    private var displaySettingsPage: some View {
        settingsPageContainer(
            title: "Anzeige",
            subtitle: "Lege Standardansicht und sichtbare Inhalte fest."
        ) {
            displaySettingsContent
        }
    }

    private var remindersSettingsPage: some View {
        settingsPageContainer(
            title: "Erinnerungen",
            subtitle: "Steuere Benachrichtigungen für anstehende Entleerungen am Vortag."
        ) {
            remindersSettingsContent
        }
    }

    private func settingsPageContainer<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            backgroundGradient.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title)
                            .font(.headline)
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    content()
                }
                .padding(20)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var addressSettingsContent: some View {
        cityStep

        if viewModel.selectedCityID != nil {
            streetStep
        }

        if viewModel.selectedStreetID != nil {
            houseNumberStep
        }

        if let addressSelectionError = viewModel.addressSelectionError {
            Text(addressSelectionError)
                .font(.footnote)
                .foregroundStyle(.red)
        }

        if viewModel.selectedHouseNumberID != nil {
            selectedAddressPreview
        }

        saveButton

        if viewModel.hasSavedAddress {
            Button(role: .destructive) {
                viewModel.clearSavedAddress()
                cityQuery = ""
                streetQuery = ""
                houseNumberQuery = ""
                dismiss()
            } label: {
                Text("Gespeicherte Adresse entfernen")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
        }
    }

    private var displaySettingsContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Standardansicht")
                    .font(.headline)
                Text("Diese Ansicht wird beim Öffnen der App zuerst angezeigt.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Picker("Standardansicht", selection: $selectedDefaultDisplayMode) {
                    ForEach(ScheduleDisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }
            .padding(.bottom, 6)

            Divider()

            Toggle(isOn: legendVisibilityBinding) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Legende in Woche/Monat")
                        .font(.headline)
                    Text("Zeigt oberhalb des Kalenders die Symbole mit Bezeichnungen.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)

            Divider()

            HStack {
                Text("Entsorgungsarten anzeigen")
                    .font(.headline)
                Spacer()
            }

            Text("Wähle aus, welche Arten in Liste, Woche und Monat sichtbar sind.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button("Alle") {
                    viewModel.showAllWasteTypes()
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.23, green: 0.63, blue: 0.44))

                Button("Keine") {
                    viewModel.hideAllWasteTypes()
                }
                .buttonStyle(.bordered)
            }

            VStack(spacing: 8) {
                ForEach(viewModel.availableWasteTypes, id: \.rawValue) { type in
                    Toggle(
                        isOn: Binding(
                            get: { viewModel.isWasteTypeVisible(type) },
                            set: { viewModel.setWasteTypeVisibility(type, isVisible: $0) }
                        )
                    ) {
                        HStack(spacing: 10) {
                            Image(systemName: type.symbolName)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(type.tintColor, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            Text(type.title)
                                .font(.subheadline)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var legendVisibilityBinding: Binding<Bool> {
        Binding(
            get: { viewModel.showsLegendInSchedule },
            set: { viewModel.setShowsLegendInSchedule($0) }
        )
    }

    private var remindersEnabledBinding: Binding<Bool> {
        Binding(
            get: { viewModel.remindersEnabled },
            set: { viewModel.setRemindersEnabled($0) }
        )
    }

    private func reminderTimeBinding(for ruleID: UUID) -> Binding<Date> {
        Binding(
            get: {
                let calendar = Calendar.current
                guard let rule = viewModel.reminderRules.first(where: { $0.id == ruleID }) else {
                    return calendar.date(from: DateComponents(hour: 18, minute: 0)) ?? Date()
                }
                var components = calendar.dateComponents([.year, .month, .day], from: Date())
                components.hour = rule.hour
                components.minute = rule.minute
                components.second = 0
                return calendar.date(from: components) ?? Date()
            },
            set: { newValue in
                let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                viewModel.setReminderRuleTime(
                    ruleID: ruleID,
                    hour: components.hour ?? 18,
                    minute: components.minute ?? 0
                )
            }
        )
    }

    private func reminderDayOffsetBinding(for ruleID: UUID) -> Binding<Int> {
        Binding(
            get: { viewModel.reminderRules.first(where: { $0.id == ruleID })?.dayOffset ?? 1 },
            set: { viewModel.setReminderRuleDayOffset(ruleID: ruleID, dayOffset: $0) }
        )
    }

    private var remindersSettingsContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: remindersEnabledBinding) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Benachrichtigungen")
                        .font(.headline)
                    Text("Erinnert dich am Vortag an die nächste Abholung.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)

            if viewModel.remindersEnabled {
                Divider()

                ForEach(Array(viewModel.reminderRules.enumerated()), id: \.element.id) { index, rule in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Erinnerung \(index + 1)")
                                .font(.subheadline.weight(.semibold))
                            Spacer()

                            if viewModel.reminderRules.count > 1 {
                                Button(role: .destructive) {
                                    viewModel.removeReminderRule(ruleID: rule.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.footnote.weight(.semibold))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Picker("Wann", selection: reminderDayOffsetBinding(for: rule.id)) {
                            ForEach(0...7, id: \.self) { dayOffset in
                                Text(dayOffsetTitle(dayOffset)).tag(dayOffset)
                            }
                        }
                        .pickerStyle(.menu)

                        DatePicker(
                            "Uhrzeit",
                            selection: reminderTimeBinding(for: rule.id),
                            displayedComponents: .hourAndMinute
                        )
                        .datePickerStyle(.compact)
                    }
                    .padding(10)
                    .background(insetCardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Button {
                    viewModel.addReminderRule()
                } label: {
                    Label("Weitere Erinnerung hinzufügen", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)

                if !viewModel.hasSavedAddress {
                    Text("Hinweis: Bitte zuerst eine Adresse speichern, damit Erinnerungen geplant werden können.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var cityStep: some View {
        SearchStepCard(
            step: "1",
            title: "Ort",
            placeholder: "Ort suchen (z.B. W)",
            query: $cityQuery,
            options: optionsForDisplay(viewModel.cityOptions, query: cityQuery),
            isLoading: viewModel.isLoadingCities,
            selectedID: viewModel.selectedCityID,
            onSelect: selectCity,
            onClear: clearCity
        )
    }

    private var streetStep: some View {
        SearchStepCard(
            step: "2",
            title: "Straße",
            placeholder: "Straße suchen",
            query: $streetQuery,
            options: optionsForDisplay(viewModel.streetOptions, query: streetQuery),
            isLoading: viewModel.isLoadingStreets,
            selectedID: viewModel.selectedStreetID,
            onSelect: selectStreet,
            onClear: clearStreet
        )
    }

    private var houseNumberStep: some View {
        SearchStepCard(
            step: "3",
            title: "Hausnummer",
            placeholder: "Hausnummer suchen",
            query: $houseNumberQuery,
            options: optionsForDisplay(viewModel.houseNumberOptions, query: houseNumberQuery),
            isLoading: viewModel.isLoadingHouseNumbers,
            selectedID: viewModel.selectedHouseNumberID,
            onSelect: selectHouseNumber,
            onClear: clearHouseNumber
        )
    }

    private var selectedAddressPreview: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(.green)
            Text("Ausgewählt: \(cityQuery), \(streetQuery) \(houseNumberQuery)")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(insetCardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var saveButton: some View {
        Button {
            Task {
                await viewModel.saveSelectedAddressAndRefresh()
                if viewModel.hasSavedAddress && viewModel.addressSelectionError == nil {
                    dismiss()
                }
            }
        } label: {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                Text("Adresse speichern")
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color(red: 0.23, green: 0.63, blue: 0.44))
        .disabled(!viewModel.canSaveSelectedAddress || viewModel.isLoading)
    }

    private func dayOffsetTitle(_ dayOffset: Int) -> String {
        switch dayOffset {
        case 0:
            return "Am Abholtag"
        case 1:
            return "1 Tag vorher"
        default:
            return "\(dayOffset) Tage vorher"
        }
    }

    private func reminderRuleSummary(_ rule: PickupReminderRule) -> String {
        let calendar = Calendar.current
        let date = calendar.date(from: DateComponents(hour: rule.hour, minute: rule.minute)) ?? Date()
        let time = date.formatted(date: .omitted, time: .shortened)
        if rule.dayOffset == 0 {
            return "Tag selbst \(time)"
        }
        if rule.dayOffset == 1 {
            return "Vortag \(time)"
        }
        return "\(rule.dayOffset) Tage vorher \(time)"
    }

    private func syncQueriesFromSelection() {
        cityQuery = label(for: viewModel.selectedCityID, in: viewModel.cityOptions) ?? ""
        streetQuery = label(for: viewModel.selectedStreetID, in: viewModel.streetOptions) ?? ""
        houseNumberQuery = label(for: viewModel.selectedHouseNumberID, in: viewModel.houseNumberOptions) ?? ""
    }

    // Keep segmented control selection in sync with the persisted preference.
    private func syncDefaultDisplayModeFromViewModel() {
        selectedDefaultDisplayMode = ScheduleDisplayMode(rawValue: viewModel.defaultDisplayModeRawValue) ?? .list
    }

    private func label(for id: Int?, in options: [AddressOption]) -> String? {
        guard let id else { return nil }
        return options.first(where: { $0.id == id })?.label
    }

    private func optionsForDisplay(_ options: [AddressOption], query: String) -> [AddressOption] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        // Mirror the website behavior: start with a short list and narrow while typing.
        if trimmed.isEmpty {
            return Array(options.prefix(8))
        }

        let normalizedQuery = normalize(trimmed)
        let filtered = options.filter {
            normalize($0.label).contains(normalizedQuery)
        }

        return Array(filtered.prefix(25))
    }

    private func normalize(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func handleCityQueryChanged(_ newValue: String) {
        guard let selectedID = viewModel.selectedCityID,
              let selectedLabel = label(for: selectedID, in: viewModel.cityOptions) else {
            return
        }

        if normalize(selectedLabel) != normalize(newValue) {
            clearCity()
        }
    }

    private func handleStreetQueryChanged(_ newValue: String) {
        guard let selectedID = viewModel.selectedStreetID,
              let selectedLabel = label(for: selectedID, in: viewModel.streetOptions) else {
            return
        }

        if normalize(selectedLabel) != normalize(newValue) {
            clearStreet()
        }
    }

    private func handleHouseNumberQueryChanged(_ newValue: String) {
        guard let selectedID = viewModel.selectedHouseNumberID,
              let selectedLabel = label(for: selectedID, in: viewModel.houseNumberOptions) else {
            return
        }

        if normalize(selectedLabel) != normalize(newValue) {
            clearHouseNumber()
        }
    }

    private func selectCity(_ option: AddressOption) {
        cityQuery = option.label
        viewModel.selectedCityID = option.id
        streetQuery = ""
        houseNumberQuery = ""

        Task { await viewModel.handleCitySelectionChange(to: option.id) }
    }

    private func clearCity() {
        cityQuery = ""
        streetQuery = ""
        houseNumberQuery = ""
        viewModel.selectedCityID = nil
        viewModel.selectedStreetID = nil
        viewModel.selectedHouseNumberID = nil

        Task { await viewModel.handleCitySelectionChange(to: nil) }
    }

    private func selectStreet(_ option: AddressOption) {
        streetQuery = option.label
        viewModel.selectedStreetID = option.id
        houseNumberQuery = ""

        Task { await viewModel.handleStreetSelectionChange(to: option.id) }
    }

    private func clearStreet() {
        streetQuery = ""
        houseNumberQuery = ""
        viewModel.selectedStreetID = nil
        viewModel.selectedHouseNumberID = nil

        Task { await viewModel.handleStreetSelectionChange(to: nil) }
    }

    private func selectHouseNumber(_ option: AddressOption) {
        houseNumberQuery = option.label
        viewModel.selectedHouseNumberID = option.id
    }

    private func clearHouseNumber() {
        houseNumberQuery = ""
        viewModel.selectedHouseNumberID = nil
    }
}

struct AddressSettingsSheet_Previews: PreviewProvider {
    static var previews: some View {
        AddressSettingsSheet(viewModel: PreviewFactory.makeHomeViewModel())
    }
}

private struct ProjectInfoView: View {
    private let repositoryURL: URL? = nil

    var body: some View {
        List {
            Section("Über Abfallkalender Börde") {
                Label("Unabhängiges Privatprojekt", systemImage: "person.crop.circle")
                    .font(.headline)
                Text("Diese App ist kein offizielles Angebot des Landkreises Börde oder des kommunalen Entsorgungsdienstleisters. Es besteht keine Verbindung zu diesen Stellen.")
            }
            Section("Abfuhrtermine") {
                Text("Die App liest die öffentlich zugänglichen Termine für deine Adresse aus. Daten können unvollständig oder veraltet sein. Bitte prüfe im Zweifel den offiziellen Kalender.")
                Link(destination: URL(string: "https://www.ks-boerde.de/entsorgungstermine")!) {
                    Label("Offizieller Abfuhrkalender", systemImage: "arrow.up.right.square")
                }
            }
            Section("Rechtliches") {
                NavigationLink("Datenschutzerklärung") {
                    PrivacyNoticeView()
                }
                NavigationLink("Haftungsausschluss") {
                    List {
                        Section("Termine und Erinnerungen") {
                            Text("Die App dient als Orientierung. Abholtermine können sich kurzfristig ändern. Datenabruf, Synchronisierung und Erinnerungen können verspätet sein oder ausfallen. Maßgeblich sind die aktuellen Angaben des Kommunalservice Landkreis Börde AöR.")
                        }
                        Section("Haftung") {
                            Text("Eine Garantie für Richtigkeit, Vollständigkeit, Aktualität oder Verfügbarkeit wird nicht übernommen. Die gesetzliche Haftung, insbesondere bei Vorsatz, grober Fahrlässigkeit und Schäden an Leben, Körper oder Gesundheit, bleibt unberührt.")
                        }
                    }
                    .navigationTitle("Haftungsausschluss")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
            Section("Quellcode") {
                Link("MIT-Lizenz", destination: URL(string: "https://opensource.org/license/mit")!)
                Text("© 2026 Abfallkalender contributors. Die Lizenz für den eigenen Quellcode umfasst keine fremden Kalenderdaten, Marken oder Symbole.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let repositoryURL {
                    Link(destination: repositoryURL) {
                        Label("Projekt auf GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                } else {
                    Label("GitHub · Noch nicht veröffentlicht", systemImage: "chevron.left.forwardslash.chevron.right")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Info")
    }
}

#Preview("Info") {
    NavigationStack { ProjectInfoView() }
}

private extension AddressSettingsSheet {
    func locate() async {
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                try Task.checkCancellation()
                if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted {
                    locationHint = "Standortzugriff nicht erlaubt. Bitte manuell auswählen."
                    return
                }
                guard let location = update.location, location.horizontalAccuracy >= 0,
                      abs(location.timestamp.timeIntervalSinceNow) < 60 else { continue }
                guard let request = MKReverseGeocodingRequest(location: location) else { break }
                request.preferredLocale = Locale(identifier: "de_DE")
                guard let address = try await request.mapItems.first?.addressRepresentations,
                      let city = address.cityName else { break }
                try Task.checkCancellation()
                let line = address.fullAddress(includingRegion: false, singleLine: false)?
                    .components(separatedBy: .newlines).first ?? ""
                let message = await viewModel.suggestAddress(
                    city: city, streetLine: location.horizontalAccuracy <= 50 ? line : ""
                )
                guard !Task.isCancelled else { return }
                locationHint = message
                syncQueriesFromSelection()
                return
            }
        } catch {
            if Task.isCancelled { return }
        }
        locationHint = "Standort nicht verfügbar. Bitte manuell auswählen."
    }
}

#if DEBUG
private struct RefreshHistoryView: View {
    @ObservedObject var model: HomeViewModel

    var body: some View {
        List {
            Section {
                ForEach(model.history) { record in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(record.source.rawValue).font(.headline)
                        Text(record.date.formatted(date: .numeric, time: .standard))
                            .monospacedDigit()
                        Text(record.result).foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
            } footer: {
                Text("Startzeit und Ergebnis der letzten 10 Versuche auf diesem iPhone. iOS entscheidet, wann Hintergrundaufträge ausgeführt werden.")
            }
        }
        .overlay {
            if model.history.isEmpty {
                ContentUnavailableView("Noch keine Abrufe", systemImage: "clock")
            }
        }
        .navigationTitle("Aktualisierungen")
    }
}
#endif

private struct PrivacyNoticeView: View {
    private static let paragraphs: [String] = {
        guard let url = Bundle.main.url(forResource: "Datenschutz", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.components(separatedBy: "\n\n")
    }()

    var body: some View {
        List {
            if Self.paragraphs.isEmpty {
                Text("Datenschutzerklärung konnte nicht geladen werden.")
            }
            ForEach(Self.paragraphs, id: \.self) { paragraph in
                let lines = paragraph.split(separator: "\n", maxSplits: 1)
                if lines.count == 2 {
                    Section(String(lines[0])) {
                        Text(String(lines[1])).textSelection(.enabled)
                    }
                } else {
                    Text(paragraph).textSelection(.enabled)
                }
            }
            Section("Externe Dienste") {
                Link("Kommunalservice · Website und Datenschutz", destination: URL(string: "https://www.ks-boerde.de/entsorgungstermine")!)
                Link("Apple Karten und Datenschutz", destination: URL(string: "https://www.apple.com/de/legal/privacy/data/de/apple-maps/")!)
            }
        }
        .navigationTitle("Datenschutzerklärung")
        .navigationBarTitleDisplayMode(.inline)
    }
}
