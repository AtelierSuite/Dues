import Foundation
import SwiftData
import Testing
@testable import Meloan

struct DataBackupTests {

    @Test func jsonExportAndImportRoundTripPreservesAllData() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.transactionDate = Date(timeIntervalSince1970: 1_750_000_000)
        dinner.receipt.notes = "Team outing, \"downtown\""
        dinner.receipt.currencyCode = "JPY"
        dinner.receipt.receiptImageData = Data([0xFF, 0xD8, 0xFF])
        dinner.steak.amount = 2
        dinner.receipt.updateCustomSplit(
            for: dinner.wine,
            sharedWith: [dinner.alice, dinner.bob],
            splitMode: .shares,
            splitValues: [dinner.alice.id: 2, dinner.bob.id: 1],
            markSelfPaid: false
        )
        let record = SettlementRecord(from: dinner.alice, to: dinner.mePerson, amount: 1500,
                                      currencyCode: "JPY", receiptNames: ["Dinner"])
        dinner.store.context.insert(record)
        try dinner.store.context.save()

        let jsonData = try DataBackupService.exportJSON(from: dinner.store.context)

        let targetStore = try InMemoryStore()
        let summary = try DataBackupService.importJSON(jsonData, into: targetStore.context, replaceExisting: true)
        #expect(summary.receiptsCount == 1)
        #expect(summary.settlementsCount == 1)

        let importedReceipt = try #require(try targetStore.context.fetch(FetchDescriptor<Receipt>()).first)
        #expect(importedReceipt.name == "Dinner")
        #expect(importedReceipt.notes == "Team outing, \"downtown\"")
        #expect(importedReceipt.currencyCode == "JPY")
        #expect(importedReceipt.receiptImageData == Data([0xFF, 0xD8, 0xFF]))
        #expect(importedReceipt.personWhoPaid?.id == "ME")
        #expect(importedReceipt.participants().count == 3)

        let importedSteak = try #require(importedReceipt.items().first { $0.name == "Steak" })
        #expect(importedSteak.effectiveQuantity == 2)

        let importedWine = try #require(importedReceipt.items().first { $0.name == "Wine" })
        #expect(importedWine.effectiveSplitMode == .shares)
        #expect((importedWine.sharedWith ?? []).count == 2)
        #expect(importedWine.splitValues[dinner.alice.id] == 2)

        let importedRecords = try targetStore.context.fetch(FetchDescriptor<SettlementRecord>())
        #expect(importedRecords.count == 1)
        #expect(importedRecords.first?.amount == 1500)
    }

    @Test func csvExportFormatsAndEscapesFields() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.notes = "Notes, with \"quotes\""
        dinner.receipt.currencyCode = "USD"
        try dinner.store.context.save()

        let csvData = try DataBackupService.exportCSV(from: dinner.store.context)
        #expect(csvData.starts(with: [0xEF, 0xBB, 0xBF]))
        let csv = try #require(String(data: csvData, encoding: .utf8))
        #expect(csv.hasPrefix("Receipt,Date,Currency,Payer,Type,Item,Quantity,Price,AssignedTo,Paid,Notes"))
        #expect(csv.contains("\"Notes, with \"\"quotes\"\"\""))
        #expect(csv.contains("Steak"))
        #expect(csv.contains("Coupon"))
        #expect(csv.contains("Tax"))
    }

    @Test func deleteAllDataRemovesEverythingExceptMe() throws {
        let dinner = try DinnerFixture()
        let record = SettlementRecord(from: dinner.alice, to: dinner.mePerson, amount: 10.0)
        dinner.store.context.insert(record)
        try dinner.store.context.save()

        DataBackupService.deleteAllData(in: dinner.store.context)

        #expect(try dinner.store.context.fetchCount(FetchDescriptor<Receipt>()) == 0)
        #expect(try dinner.store.context.fetchCount(FetchDescriptor<SettlementRecord>()) == 0)
        let remainingPeople = try dinner.store.context.fetch(FetchDescriptor<Person>())
        #expect(remainingPeople.map(\.id) == ["ME"])
    }
}
