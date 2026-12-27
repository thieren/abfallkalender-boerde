import Foundation

public enum WasteServiceError: Error, LocalizedError, Equatable {
    case invalidAddress
    case addressNotFound(field: String)
    case requestFailed

    public var errorDescription: String? {
        switch self {
        case .invalidAddress:
            return "Bitte Ort, Straße und Hausnummer vollständig eingeben."
        case let .addressNotFound(field):
            return "Für \(field) wurden keine Daten gefunden."
        case .requestFailed:
            return "Die Termine konnten aktuell nicht geladen werden."
        }
    }
}

public protocol WasteScheduleService: Sendable {
    func loadCities() async throws -> [AddressOption]
    func loadStreets(cityID: Int) async throws -> [AddressOption]
    func loadHouseNumbers(cityID: Int, streetID: Int) async throws -> [AddressOption]
    func resolveAddress(_ address: AddressInput) async throws -> ResolvedAddress
    func fetchSchedule(for address: ResolvedAddress) async throws -> [WastePickup]
}

public protocol FormPostingClient: Sendable {
    func postForm(to url: URL, fields: [String: String]) async throws -> String
}

public struct URLSessionFormClient: FormPostingClient {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func postForm(to url: URL, fields: [String: String]) async throws -> String {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = encode(fields: fields).data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            throw WasteServiceError.requestFailed
        }

        guard let html = String(data: data, encoding: .utf8) else {
            throw WasteServiceError.requestFailed
        }
        return html
    }

    private func encode(fields: [String: String]) -> String {
        fields
            .sorted(by: { $0.key < $1.key })
            .map { key, value in
                "\(percentEncode(key))=\(percentEncode(value))"
            }
            .joined(separator: "&")
    }

    private func percentEncode(_ text: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(.init(charactersIn: "-._~"))
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
    }
}

public struct KSBWasteScheduleService: WasteScheduleService {
    private let endpoint = URL(string: "https://www.ks-boerde.de/_aturis/eko/proxy.php")!
    private let client: FormPostingClient
    private let parser: KSBHTMLParser

    public init(client: FormPostingClient = URLSessionFormClient()) {
        self.client = client
        self.parser = KSBHTMLParser()
    }

    public func loadCities() async throws -> [AddressOption] {
        try await loadOptions(value: "", urlField: "0", ortID: "0", strID: "0")
    }

    public func loadStreets(cityID: Int) async throws -> [AddressOption] {
        try await loadOptions(value: "", urlField: "2", ortID: String(cityID), strID: "0")
    }

    public func loadHouseNumbers(cityID: Int, streetID: Int) async throws -> [AddressOption] {
        try await loadOptions(value: "", urlField: "3", ortID: String(cityID), strID: String(streetID))
    }

    public func resolveAddress(_ address: AddressInput) async throws -> ResolvedAddress {
        let trimmed = address.trimmed
        guard trimmed.isComplete else { throw WasteServiceError.invalidAddress }

        let city = try await search(
            value: trimmed.city,
            urlField: "0",
            ortID: "0",
            strID: "0",
            fieldName: "Ort"
        )

        let street = try await search(
            value: trimmed.street,
            urlField: "2",
            ortID: String(city.id),
            strID: "0",
            fieldName: "Straße"
        )

        let houseNumber = try await search(
            value: trimmed.houseNumber,
            urlField: "3",
            ortID: String(city.id),
            strID: String(street.id),
            fieldName: "Hausnummer"
        )

        return ResolvedAddress(
            city: city.label,
            cityID: city.id,
            street: street.label,
            streetID: street.id,
            houseNumber: houseNumber.label,
            houseNumberID: houseNumber.id,
            areaID: houseNumber.areaID
        )
    }

    public func fetchSchedule(for address: ResolvedAddress) async throws -> [WastePickup] {
        let fields: [String: String] = [
            "input_ort": address.city,
            "input_ortsteil": address.city,
            "input_str": address.street,
            "input_hnr": address.houseNumber,
            "hidden_id_ort": String(address.cityID),
            "hidden_id_ortsteil": String(address.cityID),
            "hidden_id_str": String(address.streetID),
            "hidden_id_hnr": String(address.houseNumberID),
            "hidden_id_egebiet": String(address.areaID),
            "hidden_kalenderart": "privat",
            "hidden_send_btn": "html",
            "hidden_last_field": "input_zusatz",
            "hidden_checkzusatz": "",
            "hiddenAllOrganicWaste": "0",
            "hiddenCollectablesFraktion": "",
            "hiddenYear": "",
            "hiddenView": "",
            "contentView": "calendar",
            "contentPart": "0",
            "url": "4",
            "server": "0"
        ]

        let html = try await client.postForm(to: endpoint, fields: fields)
        let pickups = parser.parseCalendar(from: html)
        guard !pickups.isEmpty else { throw WasteServiceError.requestFailed }
        return pickups
    }

    private func search(
        value: String,
        urlField: String,
        ortID: String,
        strID: String,
        fieldName: String
    ) async throws -> SearchSuggestion {
        let suggestions = try await searchSuggestions(value: value, urlField: urlField, ortID: ortID, strID: strID)
        guard !suggestions.isEmpty else {
            throw WasteServiceError.addressNotFound(field: fieldName)
        }

        if let exact = suggestions.first(where: { $0.label.compare(value, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            return exact
        }

        throw WasteServiceError.addressNotFound(field: fieldName)
    }

    private func loadOptions(value: String, urlField: String, ortID: String, strID: String) async throws -> [AddressOption] {
        let suggestions = try await searchSuggestions(value: value, urlField: urlField, ortID: ortID, strID: strID)
        return suggestions
            .map { AddressOption(id: $0.id, label: $0.label, areaID: $0.areaID) }
            .sorted {
                $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
            }
    }

    private func searchSuggestions(value: String, urlField: String, ortID: String, strID: String) async throws -> [SearchSuggestion] {
        let fields: [String: String] = [
            "input": value,
            "ort_id": ortID,
            "str_id": strID,
            "hidden_kalenderart": "privat",
            "url": urlField,
            "server": "0"
        ]

        let html = try await client.postForm(to: endpoint, fields: fields)
        return parser.parseSuggestions(from: html)
    }
}
