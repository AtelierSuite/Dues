import AppIntents
import Foundation
import SwiftData

struct ReceiptEntity: AppEntity {
    var id: String

    @Property(title: "Name")
    var name: String

    @Property(title: "Total")
    var total: Double

    @Property(title: "Unpaid Amount")
    var unpaidAmount: Double

    @Property(title: "Fully Paid")
    var isPaid: Bool

    @Property(title: "Paid By")
    var payerName: String?

    @Property(title: "Participants")
    var participantNames: [String]

    /// Each person's share of what's still owed to the payer, as "Name: amount", with rounding applied.
    @Property(title: "Amount Each Person Owes the Payer")
    var shares: [String]

    @Property(title: "Date Added")
    var dateAdded: Date

    var currencyCode: String?

    @Property(title: "Items")
    var items: [ReceiptItemEntity]

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Receipt")
    static var defaultQuery = ReceiptQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)",
                              subtitle: "\(dateAdded.formatted(date: .abbreviated, time: .omitted)) · \(format(total, currencyCode: currencyCode))")
    }

    init(id: String, name: String) {
        self.id = id
        self.name = name
        self.total = .zero
        self.unpaidAmount = .zero
        self.isPaid = false
        self.payerName = nil
        self.participantNames = []
        self.shares = []
        self.dateAdded = .now
        self.items = []
    }

    init(from receipt: Receipt) {
        self.id = receipt.id
        self.name = receipt.name
        self.total = receipt.sum()
        self.unpaidAmount = receipt.sumUnpaid()
        self.isPaid = receipt.isPaid()
        self.payerName = receipt.personWhoPaid?.name
        self.participantNames = receipt.participants().map { $0.name }
        if let payer = receipt.personWhoPaid {
            self.shares = receipt.borrowers().map {
                "\($0.name): \(format(receipt.roundedSumOwed(to: payer, for: $0), currencyCode: receipt.currencyCode))"
            }
        } else {
            self.shares = []
        }
        self.dateAdded = receipt.effectiveDate
        self.currencyCode = receipt.currencyCode
        self.items = receipt.items().map { ReceiptItemEntity(from: $0) }
    }
}

struct ReceiptQuery: EntityStringQuery, Sendable {
    func entities(for identifiers: [ReceiptEntity.ID]) async throws -> [ReceiptEntity] {
        return await all().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [ReceiptEntity] {
        return await all().filter { $0.name.localizedStandardContains(string) }
    }

    func suggestedEntities() async throws -> [ReceiptEntity] {
        return await all()
    }

    func defaultResult() async -> ReceiptEntity? {
        return try? await suggestedEntities().first
    }

    @MainActor
    func all() -> [ReceiptEntity] {
        // Reuse the shared container instead of opening a second, divergent store.
        do {
            var descriptor = FetchDescriptor<Receipt>()
            descriptor.sortBy = [SortDescriptor(\.name, order: .forward)]
            return try sharedModelContainer
                .mainContext.fetch(descriptor)
                .map { ReceiptEntity(from: $0) }
        } catch {
            debugPrint(error.localizedDescription)
            return []
        }
    }
}
