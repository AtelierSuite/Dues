import Foundation
import SwiftData

enum ItemSplitMode: String, CaseIterable, Codable, Equatable {
    case equal
    case shares
    case percentage
    case exact

    var localizationKey: String {
        switch self {
        case .equal: "Receipt.Split.Mode.Equal"
        case .shares: "Receipt.Split.Mode.Shares"
        case .percentage: "Receipt.Split.Mode.Percentage"
        case .exact: "Receipt.Split.Mode.Exact"
        }
    }
}

extension ReceiptItem {

    var effectiveQuantity: Int {
        max(amount, 1)
    }

    var displayNameWithQuantity: String {
        effectiveQuantity > 1 ? "\(name) ×\(effectiveQuantity)" : name
    }

    var effectiveSplitMode: ItemSplitMode {
        ItemSplitMode(rawValue: splitMode) ?? .equal
    }

    var splitValues: [String: Double] {
        get {
            guard !splitValuesJSON.isEmpty,
                  let data = splitValuesJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([String: Double].self, from: data) else {
                return [:]
            }
            return decoded
        }
        set {
            if newValue.isEmpty {
                splitValuesJSON = ""
            } else if let data = try? JSONEncoder().encode(newValue),
                      let text = String(data: data, encoding: .utf8) {
                splitValuesJSON = text
            }
        }
    }

    var hasCustomSplit: Bool {
        person == nil && (!(sharedWith ?? []).isEmpty || effectiveSplitMode != .equal)
    }

    func sharers(from orderedParticipants: [Person]) -> [Person] {
        if let person {
            return [person]
        }
        if let custom = sharedWith, !custom.isEmpty {
            let customIDs = Set(custom.map { $0.id })
            let filtered = orderedParticipants.filter { customIDs.contains($0.id) }
            if !filtered.isEmpty {
                return filtered
            }
        }
        return orderedParticipants
    }

    func allocatedCosts(for itemCost: Int64, orderedParticipants: [Person]) -> [(person: Person, cost: Int64)] {
        let activeSharers = sharers(from: orderedParticipants)
        guard !activeSharers.isEmpty else { return [] }
        let mode = effectiveSplitMode
        if mode == .equal {
            let shares = Money.split(itemCost, into: activeSharers.count)
            return Array(zip(activeSharers, shares))
        }
        let values = splitValues
        let defaultValue: Double = mode == .shares ? 1.0 : 0.0
        let weights: [Int64] = activeSharers.map { person in
            let raw = max(0.0, values[person.id] ?? defaultValue)
            return Int64((raw * 10_000.0).rounded())
        }
        if weights.reduce(0, +) == 0 {
            let shares = Money.split(itemCost, into: activeSharers.count)
            return Array(zip(activeSharers, shares))
        }
        let allocated = Money.allocate(itemCost, by: weights)
        return Array(zip(activeSharers, allocated))
    }

    func sharerSummary(in receipt: Receipt) -> String {
        if let person {
            return person.name
        }
        let allParticipants = receipt.participants()
        let activeSharers = sharers(from: allParticipants)
        let isSubset = !(sharedWith ?? []).isEmpty && activeSharers.count < allParticipants.count
        let peoplePart: String
        if isSubset {
            peoplePart = activeSharers.map(\.name).joined(separator: ", ")
        } else {
            peoplePart = NSLocalizedString("Shared.Shared", comment: "")
        }
        if effectiveSplitMode == .equal {
            return peoplePart
        }
        let modeLabel = NSLocalizedString(effectiveSplitMode.localizationKey, comment: "")
        return "\(peoplePart) · \(modeLabel)"
    }

    func setPurchaser(to person: Person?) {
        self.person = person
        if person != nil {
            self.sharedWith?.removeAll()
            self.splitMode = ""
            self.splitValuesJSON = ""
        }
    }

    func personHasPaid(_ person: Person) -> Bool {
        return peopleWhoPaid?.contains(where: { $0.id == person.id }) ?? false
    }

    func addPersonWhoPaid(from people: [Person]) {
        for person in people where !personHasPaid(person) {
            peopleWhoPaid?.append(person)
        }
    }

    func removePersonWhoPaid(withID id: String) {
        peopleWhoPaid?.removeAll(where: { $0.id == id })
    }

    func refreshSharedPaidState(participantIDs: Set<String>) {
        let paidIDs = Set((peopleWhoPaid ?? []).map { $0.id })
        paid = !participantIDs.isEmpty && participantIDs.isSubset(of: paidIDs)
    }
}
