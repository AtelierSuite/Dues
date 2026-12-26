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

    struct Adjustment: Identifiable, Equatable {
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
    var discountItems: [Adjustment]
    var taxItems: [Adjustment]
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
            return Adjustment(id: id, name: item.name, price: item.price,
                              dateAdded: item.dateAdded)
        }
        self.taxItems = receipt.taxItems().map { item in
            Adjustment(id: item.id, name: item.name, price: item.price,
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
        (peopleWhoParticipated ?? []).sortedMeFirst()
    }

    func removeNonParticipants() {
        let participantIDs = Set((peopleWhoParticipated ?? []).map(\.id))
        if let personWhoPaid, !participantIDs.contains(personWhoPaid.id) {
            self.personWhoPaid = nil
        }
        receiptItems = receiptItems.map { item in
            var item = item
            if let person = item.person, !participantIDs.contains(person.id) {
                item.person = nil
            }
            item.sharedWith.removeAll { !participantIDs.contains($0.id) }
            item.splitValues = item.splitValues.filter { participantIDs.contains($0.key) }
            return item
        }
    }

    /// Registers an undo that restores `keyPath` to `value`; undoing it registers the matching redo.
    @MainActor
    func registerUndo<T>(_ keyPath: ReferenceWritableKeyPath<ReceiptDraft, T>, restoring value: T,
                         in undoManager: UndoManager?) {
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] draft in
            draft.registerUndo(keyPath, restoring: draft[keyPath: keyPath], in: undoManager)
            draft.isApplyingUndoRedo = true
            draft[keyPath: keyPath] = value
            DispatchQueue.main.async { draft.isApplyingUndoRedo = false }
        }
    }
}
