import Foundation
import SwiftData

struct PairNetBalance: Equatable, Identifiable {
    let currencyCode: String
    let owedToSelected: Double
    let selectedOwes: Double
    let net: Double

    var id: String { currencyCode }
}

extension Person {

    func netBalances(with other: Person, rounded: Bool = true) -> [PairNetBalance] {
        guard id != other.id else { return [] }
        let owedToSelf = Dictionary(
            uniqueKeysWithValues: other.sumsOwedByCurrency(to: self, rounded: rounded).map { ($0.currencyCode, $0.amount) }
        )
        let selfOwes = Dictionary(
            uniqueKeysWithValues: sumsOwedByCurrency(to: other, rounded: rounded).map { ($0.currencyCode, $0.amount) }
        )
        let globalCode = resolvedCurrencyCode()
        let allCodes = Set(owedToSelf.keys).union(selfOwes.keys).sorted { lhs, rhs in
            if lhs == globalCode { return true }
            if rhs == globalCode { return false }
            return lhs < rhs
        }
        return allCodes.compactMap { code in
            let places = currencyDecimalPlaces(for: code)
            let incoming = Money.minorUnits(owedToSelf[code] ?? 0.0, places: places)
            let outgoing = Money.minorUnits(selfOwes[code] ?? 0.0, places: places)
            guard incoming > 0 || outgoing > 0 else { return nil }
            let netMinor = incoming - outgoing
            return PairNetBalance(
                currencyCode: code,
                owedToSelected: Money.amount(incoming, places: places),
                selectedOwes: Money.amount(outgoing, places: places),
                net: Money.amount(netMinor, places: places)
            )
        }
    }
}

enum SettlementEngine {

    @discardableResult
    static func settleUp(between selected: Person, and other: Person,
                         in modelContext: ModelContext) -> [SettlementRecord] {
        guard selected.id != other.id else { return [] }
        let netBalances = selected.netBalances(with: other, rounded: true)
        guard !netBalances.isEmpty else { return [] }

        var receiptNamesByCurrency: [String: [String]] = [:]

        for receipt in selected.receiptsPaid ?? [] where receipt.contains(participant: other) {
            if receipt.sumOwed(to: selected, for: other) > 0 {
                receiptNamesByCurrency[receipt.effectiveCurrencyCode, default: []].append(receipt.name)
                receipt.setSettled(paid: true, for: other)
            }
        }
        for receipt in other.receiptsPaid ?? [] where receipt.contains(participant: selected) {
            if receipt.sumOwed(to: other, for: selected) > 0 {
                receiptNamesByCurrency[receipt.effectiveCurrencyCode, default: []].append(receipt.name)
                receipt.setSettled(paid: true, for: selected)
            }
        }

        var records: [SettlementRecord] = []
        for balance in netBalances {
            let names = receiptNamesByCurrency[balance.currencyCode] ?? []
            let fromPerson: Person
            let toPerson: Person
            let amount: Double
            if balance.net >= 0 {
                fromPerson = other
                toPerson = selected
                amount = balance.net
            } else {
                fromPerson = selected
                toPerson = other
                amount = -balance.net
            }
            let record = SettlementRecord(
                from: fromPerson,
                to: toPerson,
                amount: amount,
                currencyCode: balance.currencyCode,
                date: .now,
                receiptNames: names
            )
            modelContext.insert(record)
            records.append(record)
        }
        try? modelContext.save()
        return records
    }
}
