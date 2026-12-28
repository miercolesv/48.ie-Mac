import Foundation

/// Extra plan details from `GetFlexiData`: the Data Vault, add-ons, a queued plan and the
/// minute and text allowances. The legacy API mixes numbers and numeric strings and may send
/// a single object where a list is expected, so every field is optional and decoded leniently.
struct PlanExtras: Decodable {
    let current: Current?
    let vault: Vault?

    enum CodingKeys: String, CodingKey {
        case current = "currentBalance"
        case vault = "vaultBalance"
    }

    struct Vault: Decodable {
        let balance: Lenient?
    }

    struct Current: Decodable {
        let maxMinutes: Lenient?
        let maxText: Lenient?
        let haveQueuedMembership: Bool?
        let queuedMembershipStartDate: String?
        let goodybagsSummary: Summary?
    }

    struct Summary: Decodable {
        let goodyBags: OneOrMany<AddOn>?
    }

    struct AddOn: Decodable {
        let productName: String?
        let data: Lenient?
        let maxData: Lenient?
        let expiryDate: String?
        let daysLeftForExpiry: Lenient?
    }

    /// Data stored in the Vault, in the same unit as the balance's data fields.
    var vaultData: Double? {
        vault?.balance?.value.flatMap { $0 > 0 ? $0 : nil }
    }

    var maxMinutes: Double? { current?.maxMinutes?.value }
    var maxTexts: Double? { current?.maxText?.value }

    /// Start date of a plan that's queued to follow the current one.
    var nextPlanStart: String? {
        guard current?.haveQueuedMembership == true,
              let raw = current?.queuedMembershipStartDate, !raw.isEmpty else { return nil }
        return apiDate(raw)?.formatted(date: .abbreviated, time: .omitted) ?? raw
    }

    /// Active add-ons, leaving out the main plan and anything already expired.
    func addOns(excluding plan: String?) -> [AddOn] {
        (current?.goodybagsSummary?.goodyBags?.items ?? []).filter { addOn in
            guard let name = addOn.productName, !name.isEmpty, name != plan else { return false }
            return (addOn.daysLeftForExpiry?.value ?? 0) >= 0
        }
    }
}

extension PlanExtras.AddOn {
    /// "2.5 GB of 5 GB", or just the amount left when there's no maximum.
    var dataSummary: String? {
        guard let left = data?.value else { return nil }
        if let max = maxData?.value, max > 0 {
            return String(localized: "\(dataSize(left)) of \(dataSize(max))")
        }
        return dataSize(left)
    }

    var expirySummary: String? {
        if let days = daysLeftForExpiry?.value.map(Int.init) {
            return days == 0 ? String(localized: "Expires today") : String(localized: "Expires in \(days) days")
        }
        guard let raw = expiryDate, !raw.isEmpty else { return nil }
        let date = apiDate(raw)?.formatted(date: .abbreviated, time: .omitted) ?? raw
        return String(localized: "Expires \(date)")
    }
}

/// Parses the ISO 8601 dates the API sends, with or without fractional seconds.
func apiDate(_ raw: String) -> Date? {
    (try? Date(raw, strategy: .iso8601.time(includingFractionalSeconds: true)))
        ?? (try? Date(raw, strategy: .iso8601))
}

/// A number sent either as a JSON number or as a numeric string.
struct Lenient: Decodable {
    let value: Double?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number
        } else if let text = try? container.decode(String.self) {
            value = Double(text.trimmingCharacters(in: .whitespaces))
        } else {
            value = nil
        }
    }
}

/// A list that the API may send as an array or, when it has one entry, as a bare object.
struct OneOrMany<Element: Decodable>: Decodable {
    let items: [Element]

    init(from decoder: Decoder) throws {
        if let list = try? [Element](from: decoder) {
            items = list
        } else if let single = try? Element(from: decoder) {
            items = [single]
        } else {
            items = []
        }
    }
}
