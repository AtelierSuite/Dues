import Foundation
import SwiftData

// CloudKit schema constraints for every VersionedSchema:
// - Never use @Attribute(.unique).
// - Every stored property must be optional or have a default value.
// - Every relationship must be optional with an explicit inverse.
// - Changes across versions must be additive only (lightweight migrations).

typealias CurrentSchema = DuesSchemaV1
typealias Receipt = CurrentSchema.Receipt
typealias Person = CurrentSchema.Person
typealias ReceiptItem = CurrentSchema.ReceiptItem
typealias DiscountItem = CurrentSchema.DiscountItem
typealias TaxItem = CurrentSchema.TaxItem

enum DuesSchemaV1: VersionedSchema {
    static var versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Receipt.self, Person.self, ReceiptItem.self, DiscountItem.self, TaxItem.self]
    }

    @Model
    final class Receipt: Identifiable {
        var id: String = UUID().uuidString
        var name: String = ""
        @Relationship(deleteRule: .cascade) var receiptItems: [ReceiptItem]? = []
        @Relationship(deleteRule: .cascade) var discountItems: [DiscountItem]? = []
        @Relationship(deleteRule: .cascade) var taxItems: [TaxItem]? = []
        @Relationship(deleteRule: .nullify) var personWhoPaid: Person?
        @Relationship(deleteRule: .nullify) var peopleWhoParticipated: [Person]? = []
        var dateAdded: Date = Date.now

        init(name: String) {
            self.name = name
        }
    }

    @Model
    final class Person {
        var id: String = UUID().uuidString
        var name: String = ""
        @Attribute(.externalStorage) var photo: Data?
        @Relationship(inverse: \Receipt.personWhoPaid) var receiptsPaid: [Receipt]? = []
        @Relationship(inverse: \Receipt.peopleWhoParticipated) var receiptsParticipated: [Receipt]? = []
        @Relationship(inverse: \ReceiptItem.person) var receiptItemsOwned: [ReceiptItem]? = []
        @Relationship(inverse: \ReceiptItem.peopleWhoPaid) var receiptItemsPaid: [ReceiptItem]? = []
        var dateAdded: Date = Date.now

        init(name: String) {
            self.name = name
            self.photo = nil
        }

        init(name: String, photo: Data?) {
            self.name = name
            self.photo = Person.cropPhoto(photo: photo)
        }
    }

    @Model
    final class ReceiptItem {
        var id: String = UUID().uuidString
        var name: String = ""
        var price: Double = 0.0
        var amount: Int = 0
        var paid: Bool = false
        @Relationship(deleteRule: .nullify) var person: Person?
        @Relationship(deleteRule: .nullify) var peopleWhoPaid: [Person]? = []
        @Relationship(inverse: \Receipt.receiptItems) var receipts: [Receipt]? = []
        var dateAdded: Date = Date.now

        init(name: String, price: Double, amount: Int) {
            self.name = name
            self.price = price
            self.amount = amount
        }
    }

    @Model
    final class DiscountItem {
        var id: String = UUID().uuidString
        var name: String = ""
        var price: Double = 0.0
        @Relationship(inverse: \Receipt.discountItems) var receipts: [Receipt]? = []
        var dateAdded: Date = Date.now

        init(name: String, price: Double) {
            self.name = name
            self.price = price
        }
    }

    @Model
    final class TaxItem {
        var id: String = UUID().uuidString
        var name: String = ""
        var price: Double = 0.0
        @Relationship(inverse: \Receipt.taxItems) var receipts: [Receipt]? = []
        var dateAdded: Date = Date.now

        init(name: String, price: Double) {
            self.name = name
            self.price = price
        }
    }
}

enum DuesMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [DuesSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}
