import Foundation
import SwiftData
import UIKit

extension Receipt {

    var effectiveDate: Date {
        transactionDate ?? dateAdded
    }

    var effectiveCurrencyCode: String {
        resolvedCurrencyCode(for: currencyCode)
    }

    var decimalPlaces: Int {
        currencyDecimalPlaces(for: currencyCode)
    }

    static func compressScannedImages(_ images: [UIImage]) -> Data? {
        let pages = Array(images.prefix(4))
        guard !pages.isEmpty else { return nil }
        let maxWidth: CGFloat = 1200.0
        let maxSingleHeight: CGFloat = 1600.0
        let scaledSizes: [CGSize] = pages.map { image in
            let size = image.size
            guard size.width > 0, size.height > 0 else { return .zero }
            let widthScale = min(1.0, maxWidth / size.width)
            let heightScale = pages.count == 1 ? min(1.0, maxSingleHeight / size.height) : 1.0
            let scale = min(widthScale, heightScale)
            return CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        }
        let validPairs = zip(pages, scaledSizes).filter { $0.1.width > 0 && $0.1.height > 0 }
        guard !validPairs.isEmpty else { return nil }
        let canvasWidth = validPairs.map(\.1.width).max() ?? 0
        let canvasHeight = validPairs.reduce(CGFloat(0)) { $0 + $1.1.height }
        guard canvasWidth > 0, canvasHeight > 0 else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasWidth, height: canvasHeight), format: format)
        let stitched = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: CGSize(width: canvasWidth, height: canvasHeight)))
            var yOffset: CGFloat = 0
            for (image, size) in validPairs {
                let xOffset = (canvasWidth - size.width) / 2.0
                image.draw(in: CGRect(x: xOffset, y: yOffset, width: size.width, height: size.height))
                yOffset += size.height
            }
        }
        return stitched.jpegData(compressionQuality: 0.65)
    }

    func items(sorted: Bool = true) -> [ReceiptItem] {
        if let receiptItems = receiptItems {
            if sorted {
                return receiptItems.sorted(by: { $0.dateAdded < $1.dateAdded })
            } else {
                return receiptItems
            }
        }
        return []
    }

    func discountItems(sorted: Bool = true) -> [DiscountItem] {
        if let discountItems = discountItems {
            if sorted {
                return discountItems.sorted(by: { $0.dateAdded < $1.dateAdded })
            } else {
                return discountItems
            }
        }
        return []
    }

    func taxItems(sorted: Bool = true) -> [TaxItem] {
        if let taxItems = taxItems {
            if sorted {
                return taxItems.sorted(by: { $0.dateAdded < $1.dateAdded })
            } else {
                return taxItems
            }
        }
        return []
    }

    /// Every receipt-level total, computed in one pass. Prefer this over calling the
    /// individual helpers repeatedly while rendering.
    func totals() -> ReceiptTotals {
        ReceiptTotals(items: sumOfItems(), tax: sumOfTax(), discount: sumOfDiscount())
    }

    func sum() -> Double {
        let places = decimalPlaces
        return Money.amount(totalMinorUnits(places: places), places: places)
    }

    func sumUnpaid() -> Double {
        let places = decimalPlaces
        return Money.amount(itemCosts(places: places)
            .filter { !$0.item.paid }
            .reduce(0) { $0 + $1.cost }, places: places)
    }

    func sumPaid() -> Double {
        return sum() - sumUnpaid()
    }

    func sumOfItems() -> Double {
        let places = decimalPlaces
        return Money.amount(minorUnits(of: (receiptItems ?? []).map { $0.price }, places: places), places: places)
    }

    func sumOfTax() -> Double {
        let places = decimalPlaces
        return Money.amount(minorUnits(of: (taxItems ?? []).map { $0.price }, places: places), places: places)
    }

    func sumOfDiscount() -> Double {
        let places = decimalPlaces
        return Money.amount(minorUnits(of: (discountItems ?? []).map { $0.price }, places: places), places: places)
    }

    func taxRate() -> Double {
        return totals().taxRate
    }

    func sumOwed(to lender: Person, for borrower: Person) -> Double {
        let places = decimalPlaces
        return Money.amount(minorUnitsOwed(to: lender, for: borrower, places: places), places: places)
    }

    func minorUnitsOwed(to lender: Person, for borrower: Person,
                        places: Int? = nil) -> Int64 {
        let resolvedPlaces = places ?? decimalPlaces
        guard (personWhoPaid?.id ?? "") == lender.id && contains(participant: borrower) else { return .zero }
        let splitters = splitOrder()
        return itemCosts(places: resolvedPlaces).reduce(into: Int64.zero) { partialResult, entry in
            if let itemPerson = entry.item.person {
                if itemPerson.id == borrower.id, !entry.item.paid {
                    partialResult += entry.cost
                }
            } else if !entry.item.personHasPaid(borrower) {
                if let share = entry.item.allocatedCosts(for: entry.cost, orderedParticipants: splitters)
                    .first(where: { $0.person.id == borrower.id }) {
                    partialResult += share.cost
                }
            }
        }
    }

    private func minorUnits(of prices: [Double], places: Int) -> Int64 {
        return prices.reduce(0) { $0 + Money.minorUnits($1, places: places) }
    }

    private func totalMinorUnits(places: Int) -> Int64 {
        return minorUnits(of: (receiptItems ?? []).map { $0.price }, places: places) +
            minorUnits(of: (taxItems ?? []).map { $0.price }, places: places) -
            minorUnits(of: (discountItems ?? []).map { $0.price }, places: places)
    }

    /// Each item's share of the receipt total (with tax and discounts applied), in minor units.
    /// The shares add up to exactly the total.
    private func itemCosts(places: Int) -> [(item: ReceiptItem, cost: Int64)] {
        let items = (receiptItems ?? []).sorted { $0.dateAdded != $1.dateAdded ?
            $0.dateAdded < $1.dateAdded : $0.id < $1.id }
        let prices = items.map { Money.minorUnits($0.price, places: places) }
        let itemsTotal = prices.reduce(0, +)
        let total = itemsTotal > 0 ? max(0, totalMinorUnits(places: places)) : 0
        return Array(zip(items, Money.allocate(total, by: prices)))
    }

    /// The order shared items are split in. The person who paid comes first, so they absorb
    /// any leftover minor units instead of the borrowers.
    private func splitOrder() -> [Person] {
        let participants = participants()
        guard let payerIndex = participants.firstIndex(where: { $0.id == personWhoPaid?.id }) else {
            return participants
        }
        var ordered = participants
        ordered.insert(ordered.remove(at: payerIndex), at: 0)
        return ordered
    }

    func contains(participant person: Person) -> Bool {
        return peopleWhoParticipated?.contains(where: { $0.id == person.id }) ?? false
    }

    func participants() -> [Person] {
        if let peopleWhoParticipated = peopleWhoParticipated {
            var participants: [Person] = []
            if let mePerson = peopleWhoParticipated.first(where: { $0.id == "ME" }) {
                participants.append(mePerson)
            }
            let remainingPeopleSorted = peopleWhoParticipated
                .filter({ $0.id != "ME" })
                .sorted(by: { $0.name != $1.name ? $0.name < $1.name : $0.id < $1.id })
            participants.append(contentsOf: remainingPeopleSorted)
            return participants
        }
        return []
    }

    func borrowers() -> [Person] {
        if let personWhoPaid = personWhoPaid {
            return participants().filter({ $0.id != personWhoPaid.id })
        }
        return participants()
    }

    func isPaid() -> Bool {
        let items = receiptItems ?? []
        return !items.isEmpty && !items.contains(where: { $0.paid == false })
    }

    func addReceiptItems(from receiptItems: [ReceiptItem]) {
        self.receiptItems?.append(contentsOf: receiptItems)
    }

    func addDiscountItems(from discountItems: [DiscountItem]) {
        self.discountItems?.append(contentsOf: discountItems)
    }

    func addTaxItems(from taxItems: [TaxItem]) {
        self.taxItems?.append(contentsOf: taxItems)
    }

    func setPersonWhoPaid(to personWhoPaid: Person?) {
        self.personWhoPaid = personWhoPaid
    }

    func addPeopleWhoParticipated(from peopleWhoParticipated: [Person]) {
        self.peopleWhoParticipated?.append(contentsOf: peopleWhoParticipated)
    }

    func setLenderItemsPaid() {
        guard let personWhoPaid = personWhoPaid else { return }
        let allParticipants = participants()
        for item in receiptItems ?? [] where item.person?.id == personWhoPaid.id {
            item.paid = true
        }
        for item in receiptItems ?? [] where item.person == nil {
            let itemSharers = item.sharers(from: allParticipants)
            let sharerIDs = Set(itemSharers.map { $0.id })
            if sharerIDs.contains(personWhoPaid.id), !item.personHasPaid(personWhoPaid) {
                item.addPersonWhoPaid(from: [personWhoPaid])
            }
            item.refreshSharedPaidState(participantIDs: sharerIDs)
        }
    }

    func reassign(_ item: ReceiptItem, to person: Person?, markSelfPaid: Bool) {
        guard item.person?.id != person?.id || (person == nil && item.hasCustomSplit) else { return }
        item.person = person
        item.sharedWith?.removeAll()
        item.splitMode = ""
        item.splitValuesJSON = ""
        item.peopleWhoPaid?.removeAll()
        if let person = person {
            item.paid = markSelfPaid && person.id == personWhoPaid?.id
        } else {
            let sharerIDs = Set(item.sharers(from: participants()).map { $0.id })
            if markSelfPaid, let personWhoPaid = personWhoPaid, sharerIDs.contains(personWhoPaid.id) {
                item.addPersonWhoPaid(from: [personWhoPaid])
            }
            item.refreshSharedPaidState(participantIDs: sharerIDs)
        }
    }

    func updateCustomSplit(for item: ReceiptItem, sharedWith: [Person],
                           splitMode: ItemSplitMode, splitValues: [String: Double],
                           markSelfPaid: Bool) {
        item.person = nil
        let allParticipants = participants()
        let allIDs = Set(allParticipants.map { $0.id })
        let chosen = sharedWith.filter { allIDs.contains($0.id) }
        if chosen.isEmpty || Set(chosen.map { $0.id }) == allIDs {
            item.sharedWith = []
        } else {
            item.sharedWith = chosen
        }
        item.splitMode = splitMode == .equal ? "" : splitMode.rawValue
        item.splitValues = splitMode == .equal ? [:] : splitValues
        let sharerIDs = Set(item.sharers(from: allParticipants).map { $0.id })
        item.peopleWhoPaid?.removeAll { !sharerIDs.contains($0.id) }
        if markSelfPaid, let personWhoPaid, sharerIDs.contains(personWhoPaid.id),
           !item.personHasPaid(personWhoPaid) {
            item.addPersonWhoPaid(from: [personWhoPaid])
        }
        item.refreshSharedPaidState(participantIDs: sharerIDs)
    }

    func toggleSettled(_ item: ReceiptItem) {
        if item.person != nil {
            item.paid.toggle()
            return
        }
        let sharerList = item.sharers(from: participants())
        let sharerIDs = Set(sharerList.map { $0.id })
        let paidIDs = Set((item.peopleWhoPaid ?? []).map { $0.id })
        let allPaid = !sharerIDs.isEmpty && sharerIDs.isSubset(of: paidIDs)
        if allPaid {
            item.peopleWhoPaid?.removeAll()
            if let personWhoPaid = personWhoPaid, sharerIDs.contains(personWhoPaid.id) {
                item.addPersonWhoPaid(from: [personWhoPaid])
            }
        } else {
            item.addPersonWhoPaid(from: sharerList)
        }
        item.refreshSharedPaidState(participantIDs: sharerIDs)
    }

    func setSettled(_ item: ReceiptItem, paid: Bool, for person: Person? = nil) {
        if item.person != nil {
            if person == nil || person?.id == item.person?.id {
                item.paid = paid
            }
            return
        }
        let sharerList = item.sharers(from: participants())
        let sharerIDs = Set(sharerList.map { $0.id })
        if let person {
            guard sharerIDs.contains(person.id) else { return }
            if paid {
                item.addPersonWhoPaid(from: [person])
            } else {
                item.removePersonWhoPaid(withID: person.id)
            }
        } else if paid {
            item.addPersonWhoPaid(from: sharerList)
        } else {
            item.peopleWhoPaid?.removeAll()
            if let personWhoPaid, sharerIDs.contains(personWhoPaid.id) {
                item.addPersonWhoPaid(from: [personWhoPaid])
            }
        }
        item.refreshSharedPaidState(participantIDs: sharerIDs)
    }

    func setSettled(paid: Bool, for person: Person? = nil) {
        let allParticipants = participants()
        for item in receiptItems ?? [] {
            if let person {
                if let itemPerson = item.person {
                    if itemPerson.id != person.id { continue }
                } else {
                    let sharerIDs = Set(item.sharers(from: allParticipants).map { $0.id })
                    if !sharerIDs.contains(person.id) { continue }
                }
            }
            setSettled(item, paid: paid, for: person)
        }
    }

    func toggleSettled(_ item: ReceiptItem, for person: Person) {
        if item.person != nil {
            item.paid.toggle()
            return
        }
        let sharerIDs = Set(item.sharers(from: participants()).map { $0.id })
        guard sharerIDs.contains(person.id) else { return }
        if item.personHasPaid(person) {
            item.removePersonWhoPaid(withID: person.id)
        } else {
            item.addPersonWhoPaid(from: [person])
        }
        item.refreshSharedPaidState(participantIDs: sharerIDs)
    }
}

struct ReceiptTotals {
    let items: Double
    let tax: Double
    let discount: Double

    var total: Double {
        items + tax - discount
    }

    var taxRate: Double {
        items > 0 ? tax / items : .zero
    }
}
