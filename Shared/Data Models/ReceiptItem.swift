import Foundation
import SwiftData

extension ReceiptItem {

    var effectiveQuantity: Int {
        max(amount, 1)
    }

    var displayNameWithQuantity: String {
        effectiveQuantity > 1 ? "\(name) ×\(effectiveQuantity)" : name
    }

    func setPurchaser(to person: Person?) {
        self.person = person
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
