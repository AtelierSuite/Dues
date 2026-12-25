import Foundation
import SwiftData
import Testing
@testable import Meloan

struct PersonDeduplicationTests {

    @Test func deduplicateMeMergesRelationshipsIntoOldestRecord() throws {
        let store = try InMemoryStore()
        let olderMe = Person(name: "Me")
        olderMe.id = "ME"
        olderMe.dateAdded = Date(timeIntervalSince1970: 1000)

        let newerMe = Person(name: "Me")
        newerMe.id = "ME"
        newerMe.dateAdded = Date(timeIntervalSince1970: 2000)
        newerMe.photo = Data([1, 2, 3])

        let alice = Person(name: "Alice")
        store.context.insert(olderMe)
        store.context.insert(newerMe)
        store.context.insert(alice)

        let receipt1 = Receipt(name: "Lunch")
        receipt1.setPersonWhoPaid(to: newerMe)
        receipt1.addPeopleWhoParticipated(from: [olderMe, newerMe, alice])
        let item1 = ReceiptItem(name: "Ramen", price: 15.0, amount: 1)
        item1.setPurchaser(to: newerMe)
        let shared = ReceiptItem(name: "Gyoza", price: 9.0, amount: 1)
        shared.addPersonWhoPaid(from: [newerMe])
        receipt1.addReceiptItems(from: [item1, shared])
        store.context.insert(receipt1)

        let receipt2 = Receipt(name: "Coffee")
        receipt2.setPersonWhoPaid(to: alice)
        receipt2.addPeopleWhoParticipated(from: [newerMe, alice])
        store.context.insert(receipt2)
        try store.context.save()

        let kept = Person.deduplicateMe(in: store.context)
        #expect(kept === olderMe)
        #expect(kept?.photo == Data([1, 2, 3]))

        let meRecords = try store.context.fetch(FetchDescriptor<Person>(predicate: #Predicate { $0.id == "ME" }))
        #expect(meRecords.count == 1)
        #expect(receipt1.personWhoPaid === olderMe)
        #expect(receipt1.peopleWhoParticipated?.filter { $0.id == "ME" }.count == 1)
        #expect(item1.person === olderMe)
        #expect(shared.peopleWhoPaid?.filter { $0 === olderMe }.count == 1)
        #expect(receipt2.peopleWhoParticipated?.contains { $0 === olderMe } == true)
    }

    @Test func deduplicateMeIsNoOpForSingleRecord() throws {
        let dinner = try DinnerFixture()
        let kept = Person.deduplicateMe(in: dinner.store.context)
        #expect(kept === dinner.mePerson)
        let meRecords = try dinner.store.context.fetch(
            FetchDescriptor<Person>(predicate: #Predicate { $0.id == "ME" })
        )
        #expect(meRecords.count == 1)
    }
}
