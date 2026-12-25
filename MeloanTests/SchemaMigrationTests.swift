import Foundation
import SwiftData
import Testing
@testable import Meloan

struct SchemaMigrationTests {

    @Test func migrationPlanOpensV1StoreOnDisk() throws {
        let storeURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("dues-schema-test-\(UUID().uuidString).store")
        defer {
            try? FileManager.default.removeItem(at: storeURL)
            try? FileManager.default.removeItem(at: storeURL.appendingPathExtension("shm"))
            try? FileManager.default.removeItem(at: storeURL.appendingPathExtension("wal"))
        }

        let v1Schema = Schema(versionedSchema: DuesSchemaV1.self)
        let v1Config = ModelConfiguration(schema: v1Schema, url: storeURL, cloudKitDatabase: .none)
        do {
            let v1Container = try ModelContainer(for: v1Schema, configurations: [v1Config])
            let context = ModelContext(v1Container)
            let person = DuesSchemaV1.Person(name: "Alice")
            let receipt = DuesSchemaV1.Receipt(name: "Cafe")
            let item = DuesSchemaV1.ReceiptItem(name: "Latte", price: 5.5, amount: 2)
            item.person = person
            receipt.personWhoPaid = person
            receipt.peopleWhoParticipated = [person]
            receipt.receiptItems = [item]
            context.insert(person)
            context.insert(receipt)
            try context.save()
        }

        let currentSchema = Schema(versionedSchema: CurrentSchema.self)
        let currentConfig = ModelConfiguration(schema: currentSchema, url: storeURL, cloudKitDatabase: .none)
        let migratedContainer = try ModelContainer(for: currentSchema,
                                                   migrationPlan: DuesMigrationPlan.self,
                                                   configurations: [currentConfig])
        let context = ModelContext(migratedContainer)
        let receipts = try context.fetch(FetchDescriptor<Receipt>())
        #expect(receipts.count == 1)
        #expect(receipts.first?.name == "Cafe")
        #expect(receipts.first?.items().first?.name == "Latte")
        #expect(receipts.first?.items().first?.amount == 2)
    }

    @MainActor
    @Test func containerManagerReloadsContainerAndUpdatesGeneration() throws {
        var buildCount = 0
        let manager = ModelContainerManager {
            buildCount += 1
            let schema = Schema(versionedSchema: CurrentSchema.self)
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            return try! ModelContainer(for: schema, migrationPlan: DuesMigrationPlan.self, configurations: [config])
        }
        let initialContainer = manager.container
        let initialGeneration = manager.generation
        #expect(buildCount == 1)

        manager.reload()
        #expect(buildCount == 2)
        #expect(manager.container !== initialContainer)
        #expect(manager.generation != initialGeneration)
    }
}
