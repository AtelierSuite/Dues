import Foundation
import Observation

@Observable
class ReceiptDraft {

    struct Item: Identifiable, Equatable {
        var id: String
        var name: String
        var price: Double
        var amount: Int
        var person: Person?
        var sharedWith: [Person] = []
        var splitMode: ItemSplitMode = .equal
        var splitValues: [String: Double] = [:]
        var dateAdded: Date

        var hasCustomSplit: Bool {
            person == nil && (!sharedWith.isEmpty || splitMode != .equal)
        }
    }

    struct Discount: Identifiable, Equatable {
        var id: String
        var name: String
        var price: Double
        var dateAdded: Date
    }

    struct Tax: Identifiable, Equatable {
        var id: String
        var name: String
        var price: Double
        var dateAdded: Date
    }

    var name: String
    var transactionDate: Date
    var notes: String
    var currencyCode: String?
    var receiptImageData: Data?
    var receiptItems: [Item]
    var discountItems: [Discount]
    var taxItems: [Tax]
    var personWhoPaid: Person?
    var peopleWhoParticipated: [Person]?
    var isApplyingUndoRedo: Bool = false

    init(from receipt: Receipt) {
        self.name = receipt.name
        self.transactionDate = receipt.effectiveDate
        self.notes = receipt.notes
        self.currencyCode = receipt.currencyCode
        self.receiptImageData = receipt.receiptImageData
        self.personWhoPaid = receipt.personWhoPaid
        self.peopleWhoParticipated = receipt.peopleWhoParticipated
        self.receiptItems = receipt.items().map { item in
            Item(id: item.id, name: item.name, price: item.price,
                 amount: item.effectiveQuantity, person: item.person,
                 sharedWith: item.sharedWith ?? [],
                 splitMode: item.effectiveSplitMode,
                 splitValues: item.splitValues,
                 dateAdded: item.dateAdded)
        }
        // Discounts saved before they had IDs all share the store's default ID after migration,
        // so give the extra copies a fresh draft ID; saving replaces just those once.
        var discountIDs = Set<String>()
        self.discountItems = receipt.discountItems().map { item in
            let id = discountIDs.insert(item.id).inserted ? item.id : UUID().uuidString
            return Discount(id: id, name: item.name, price: item.price,
                            dateAdded: item.dateAdded)
        }
        self.taxItems = receipt.taxItems().map { item in
            Tax(id: item.id, name: item.name, price: item.price,
                dateAdded: item.dateAdded)
        }
    }

    func sumOfItems() -> Double {
        receiptItems.reduce(0.0) { $0 + $1.price }
    }

    func sumOfDiscounts() -> Double {
        discountItems.reduce(0.0) { $0 + $1.price }
    }

    func participants() -> [Person] {
        guard let peopleWhoParticipated = peopleWhoParticipated else { return [] }
        var result: [Person] = []
        if let mePerson = peopleWhoParticipated.first(where: { $0.id == "ME" }) {
            result.append(mePerson)
        }
        let remaining = peopleWhoParticipated
            .filter { $0.id != "ME" }
            .sorted { $0.name < $1.name }
        result.append(contentsOf: remaining)
        return result
    }
}
