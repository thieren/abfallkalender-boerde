import Foundation

public struct AddressInput: Codable, Equatable, Sendable {
    public var city: String
    public var street: String
    public var houseNumber: String

    public init(city: String, street: String, houseNumber: String) {
        self.city = city
        self.street = street
        self.houseNumber = houseNumber
    }

    public var isComplete: Bool {
        !city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !street.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !houseNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var trimmed: AddressInput {
        AddressInput(
            city: city.trimmingCharacters(in: .whitespacesAndNewlines),
            street: street.trimmingCharacters(in: .whitespacesAndNewlines),
            houseNumber: houseNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}

public struct ResolvedAddress: Codable, Equatable, Sendable {
    public var city: String
    public var cityID: Int
    public var street: String
    public var streetID: Int
    public var houseNumber: String
    public var houseNumberID: Int
    public var areaID: Int

    public init(
        city: String,
        cityID: Int,
        street: String,
        streetID: Int,
        houseNumber: String,
        houseNumberID: Int,
        areaID: Int
    ) {
        self.city = city
        self.cityID = cityID
        self.street = street
        self.streetID = streetID
        self.houseNumber = houseNumber
        self.houseNumberID = houseNumberID
        self.areaID = areaID
    }
}

public struct AddressOption: Identifiable, Equatable, Sendable {
    public let id: Int
    public let label: String
    public let areaID: Int

    public init(id: Int, label: String, areaID: Int) {
        self.id = id
        self.label = label
        self.areaID = areaID
    }
}

struct SearchSuggestion: Equatable {
    let id: Int
    let areaID: Int
    let label: String
}
