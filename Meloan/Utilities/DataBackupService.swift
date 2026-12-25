import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct DuesBackup: Codable {

    struct BackupPerson: Codable {
        var id: String
        var name: String
        var photoBase64: String?
        var dateAdded: Date
    }

    struct BackupReceiptItem: Codable {
        var id: String
        var name: String
        var price: Double
        var amount: Int
        var paid: Bool
        var personID: String?
        var paidByIDs: [String]
        var sharedWithIDs: [String]
        var splitMode: String
        var splitValuesJSON: String
        var dateAdded: Date
    }

    struct BackupTaxItem: Codable {
        var id: String
        var name: String
        var price: Double
        var dateAdded: Date
    }

    struct BackupDiscountItem: Codable {
        var id: String
        var name: String
        var price: Double
        var dateAdded: Date
    }

    struct BackupReceipt: Codable {
        var id: String
        var name: String
        var dateAdded: Date
        var transactionDate: Date?
        var notes: String
        var currencyCode: String?
        var receiptImageBase64: String?
        var payerID: String?
        var participantIDs: [String]
        var items: [BackupReceiptItem]
        var taxes: [BackupTaxItem]
        var discounts: [BackupDiscountItem]
    }

    struct BackupSettlement: Codable {
        var id: String
        var fromPersonID: String?
        var toPersonID: String?
        var amount: Double
        var currencyCode: String
        var date: Date
        var receiptNames: String
        var note: String
    }

    var schemaVersion: Int = 2
    var exportedAt: Date = .now
    var people: [BackupPerson]
    var receipts: [BackupReceipt]
    var settlements: [BackupSettlement]
}

struct DataImportSummary: Equatable {
    let peopleCount: Int
    let receiptsCount: Int
    let settlementsCount: Int
}

enum DataBackupService {

    static func exportJSON(from modelContext: ModelContext) throws -> Data {
        let people = try modelContext.fetch(FetchDescriptor<Person>(sortBy: [SortDescriptor(\.dateAdded)]))
        let receipts = try modelContext.fetch(FetchDescriptor<Receipt>(sortBy: [SortDescriptor(\.dateAdded)]))
        let settlements = try modelContext.fetch(FetchDescriptor<SettlementRecord>(sortBy: [SortDescriptor(\.date)]))

        let backup = DuesBackup(
            people: people.map { person in
                DuesBackup.BackupPerson(
                    id: person.id,
                    name: person.name,
                    photoBase64: person.photo?.base64EncodedString(),
                    dateAdded: person.dateAdded
                )
            },
            receipts: receipts.map { receipt in
                DuesBackup.BackupReceipt(
                    id: receipt.id,
                    name: receipt.name,
                    dateAdded: receipt.dateAdded,
                    transactionDate: receipt.transactionDate,
                    notes: receipt.notes,
                    currencyCode: receipt.currencyCode,
                    receiptImageBase64: receipt.receiptImageData?.base64EncodedString(),
                    payerID: receipt.personWhoPaid?.id,
                    participantIDs: (receipt.peopleWhoParticipated ?? []).map(\.id),
                    items: receipt.items(sorted: false).map { item in
                        DuesBackup.BackupReceiptItem(
                            id: item.id,
                            name: item.name,
                            price: item.price,
                            amount: item.effectiveQuantity,
                            paid: item.paid,
                            personID: item.person?.id,
                            paidByIDs: (item.peopleWhoPaid ?? []).map(\.id),
                            sharedWithIDs: (item.sharedWith ?? []).map(\.id),
                            splitMode: item.splitMode,
                            splitValuesJSON: item.splitValuesJSON,
                            dateAdded: item.dateAdded
                        )
                    },
                    taxes: receipt.taxItems(sorted: false).map { tax in
                        DuesBackup.BackupTaxItem(id: tax.id, name: tax.name, price: tax.price, dateAdded: tax.dateAdded)
                    },
                    discounts: receipt.discountItems(sorted: false).map { discount in
                        DuesBackup.BackupDiscountItem(id: discount.id, name: discount.name,
                                                      price: discount.price, dateAdded: discount.dateAdded)
                    }
                )
            },
            settlements: settlements.map { record in
                DuesBackup.BackupSettlement(
                    id: record.id,
                    fromPersonID: record.fromPerson?.id,
                    toPersonID: record.toPerson?.id,
                    amount: record.amount,
                    currencyCode: record.currencyCode,
                    date: record.date,
                    receiptNames: record.receiptNames,
                    note: record.note
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    @discardableResult
    static func importJSON(_ data: Data, into modelContext: ModelContext,
                           replaceExisting: Bool) throws -> DataImportSummary {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(DuesBackup.self, from: data)

        if replaceExisting {
            deleteAllData(in: modelContext)
        }

        var existingPeople = try modelContext.fetch(FetchDescriptor<Person>())
        var peopleByID: [String: Person] = [:]
        for person in existingPeople {
            if peopleByID[person.id] == nil {
                peopleByID[person.id] = person
            }
        }

        var importedPeopleCount = 0
        for bp in backup.people {
            if let existing = peopleByID[bp.id] {
                if bp.id != "ME" {
                    existing.name = bp.name
                }
                if existing.photo == nil, let b64 = bp.photoBase64, let photoData = Data(base64Encoded: b64) {
                    existing.photo = photoData
                }
            } else {
                let person = Person(name: bp.name)
                person.id = bp.id
                person.dateAdded = bp.dateAdded
                if let b64 = bp.photoBase64 {
                    person.photo = Data(base64Encoded: b64)
                }
                modelContext.insert(person)
                peopleByID[bp.id] = person
                existingPeople.append(person)
                importedPeopleCount += 1
            }
        }

        let existingReceiptIDs = Set((try modelContext.fetch(FetchDescriptor<Receipt>())).map(\.id))
        var importedReceiptsCount = 0
        for br in backup.receipts {
            if !replaceExisting && existingReceiptIDs.contains(br.id) {
                continue
            }
            let receipt = Receipt(name: br.name)
            receipt.id = br.id
            receipt.dateAdded = br.dateAdded
            receipt.transactionDate = br.transactionDate
            receipt.notes = br.notes
            receipt.currencyCode = br.currencyCode
            if let b64 = br.receiptImageBase64 {
                receipt.receiptImageData = Data(base64Encoded: b64)
            }
            receipt.personWhoPaid = br.payerID.flatMap { peopleByID[$0] }
            receipt.peopleWhoParticipated = br.participantIDs.compactMap { peopleByID[$0] }
            for bi in br.items {
                let item = ReceiptItem(name: bi.name, price: bi.price, amount: max(bi.amount, 1))
                item.id = bi.id
                item.dateAdded = bi.dateAdded
                item.paid = bi.paid
                item.person = bi.personID.flatMap { peopleByID[$0] }
                item.peopleWhoPaid = bi.paidByIDs.compactMap { peopleByID[$0] }
                item.sharedWith = bi.sharedWithIDs.compactMap { peopleByID[$0] }
                item.splitMode = bi.splitMode
                item.splitValuesJSON = bi.splitValuesJSON
                receipt.addReceiptItems(from: [item])
            }
            for bt in br.taxes {
                let tax = TaxItem(name: bt.name, price: bt.price)
                tax.id = bt.id
                tax.dateAdded = bt.dateAdded
                receipt.addTaxItems(from: [tax])
            }
            for bd in br.discounts {
                let discount = DiscountItem(name: bd.name, price: bd.price)
                discount.id = bd.id
                discount.dateAdded = bd.dateAdded
                receipt.addDiscountItems(from: [discount])
            }
            modelContext.insert(receipt)
            importedReceiptsCount += 1
        }

        let existingSettlementIDs = Set((try modelContext.fetch(FetchDescriptor<SettlementRecord>())).map(\.id))
        var importedSettlementsCount = 0
        for bs in backup.settlements {
            if !replaceExisting && existingSettlementIDs.contains(bs.id) {
                continue
            }
            let record = SettlementRecord(
                from: bs.fromPersonID.flatMap { peopleByID[$0] },
                to: bs.toPersonID.flatMap { peopleByID[$0] },
                amount: bs.amount,
                currencyCode: bs.currencyCode,
                date: bs.date,
                note: bs.note
            )
            record.id = bs.id
            record.receiptNames = bs.receiptNames
            modelContext.insert(record)
            importedSettlementsCount += 1
        }

        try modelContext.save()
        Person.deduplicateMe(in: modelContext)
        DiscountItem.repairDuplicateIDs(in: modelContext)
        return DataImportSummary(
            peopleCount: importedPeopleCount,
            receiptsCount: importedReceiptsCount,
            settlementsCount: importedSettlementsCount
        )
    }

    static func exportCSV(from modelContext: ModelContext) throws -> Data {
        let receipts = try modelContext.fetch(
            FetchDescriptor<Receipt>(sortBy: [SortDescriptor(\.dateAdded, order: .reverse)])
        )
        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withFullDate]

        var rows: [[String]] = [[
            "Receipt", "Date", "Currency", "Payer", "Type", "Item", "Quantity", "Price", "AssignedTo", "Paid", "Notes"
        ]]

        for receipt in receipts {
            let dateStr = dateFormatter.string(from: receipt.effectiveDate)
            let currency = receipt.effectiveCurrencyCode
            let payer = receipt.personWhoPaid?.name ?? ""
            let notes = receipt.notes
            let items = receipt.items()
            let discounts = receipt.discountItems()
            let taxes = receipt.taxItems()

            if items.isEmpty && discounts.isEmpty && taxes.isEmpty {
                rows.append([receipt.name, dateStr, currency, payer, "Receipt", "", "", "0", "", "", notes])
            } else {
                for item in items {
                    rows.append([
                        receipt.name,
                        dateStr,
                        currency,
                        payer,
                        "Item",
                        item.name,
                        String(item.effectiveQuantity),
                        String(item.price),
                        item.sharerSummary(in: receipt),
                        item.paid ? "Yes" : "No",
                        notes
                    ])
                }
                for discount in discounts {
                    rows.append([
                        receipt.name,
                        dateStr,
                        currency,
                        payer,
                        "Discount",
                        discount.name,
                        "1",
                        String(-discount.price),
                        "",
                        "",
                        notes
                    ])
                }
                for tax in taxes {
                    rows.append([
                        receipt.name,
                        dateStr,
                        currency,
                        payer,
                        "Tax",
                        tax.name,
                        "1",
                        String(tax.price),
                        "",
                        "",
                        notes
                    ])
                }
            }
        }

        let csvText = "\u{FEFF}" + rows.map { row in
            row.map(csvEscape).joined(separator: ",")
        }.joined(separator: "\r\n")
        return Data(csvText.utf8)
    }

    static func deleteAllData(in modelContext: ModelContext) {
        if let receipts = try? modelContext.fetch(FetchDescriptor<Receipt>()) {
            for receipt in receipts {
                modelContext.delete(receipt)
            }
        }
        try? modelContext.delete(model: SettlementRecord.self)
        if let people = try? modelContext.fetch(FetchDescriptor<Person>()) {
            for person in people where person.id != "ME" {
                modelContext.delete(person)
            }
        }
        try? modelContext.save()
        defaults.set(false, forKey: "SampleDataCreated")
        defaults.removeObject(forKey: "SearchHistory")
    }

    private static func csvEscape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }
}

struct ExportFileDocument: FileDocument {

    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
