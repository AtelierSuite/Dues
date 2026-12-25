import Foundation
import SwiftData
import Testing
@testable import Meloan

struct SettlementTests {

    @Test func netBalanceOffsetsMutualDebtsAndSettlesBothDirections() throws {
        let store = try InMemoryStore()
        defaults.set("USD", forKey: "CurrencySymbol")
        defaults.set(0, forKey: "ShareRounding")

        let mePerson = Person(name: "Me")
        mePerson.id = "ME"
        let alice = Person(name: "Alice")
        let bob = Person(name: "Bob")
        for person in [mePerson, alice, bob] { store.context.insert(person) }

        // Me paid $40 for Alice, $10 for Bob
        let dinner = Receipt(name: "Dinner")
        dinner.setPersonWhoPaid(to: mePerson)
        dinner.addPeopleWhoParticipated(from: [mePerson, alice, bob])
        let aliceMeal = ReceiptItem(name: "Steak", price: 40.0, amount: 1)
        aliceMeal.setPurchaser(to: alice)
        let bobMeal = ReceiptItem(name: "Salad", price: 10.0, amount: 1)
        bobMeal.setPurchaser(to: bob)
        dinner.addReceiptItems(from: [aliceMeal, bobMeal])
        store.context.insert(dinner)

        // Alice paid $15 for Me
        let coffee = Receipt(name: "Coffee")
        coffee.setPersonWhoPaid(to: alice)
        coffee.addPeopleWhoParticipated(from: [mePerson, alice])
        let myCoffee = ReceiptItem(name: "Latte", price: 15.0, amount: 1)
        myCoffee.setPurchaser(to: mePerson)
        coffee.addReceiptItems(from: [myCoffee])
        store.context.insert(coffee)
        try store.context.save()

        let net = mePerson.netBalances(with: alice, rounded: false)
        #expect(net.count == 1)
        #expect(isClose(net[0].owedToSelected, 40.0))
        #expect(isClose(net[0].selectedOwes, 15.0))
        #expect(isClose(net[0].net, 25.0))

        let records = SettlementEngine.settleUp(between: mePerson, and: alice, in: store.context)
        #expect(records.count == 1)
        #expect(records[0].fromPerson === alice)
        #expect(records[0].toPerson === mePerson)
        #expect(isClose(records[0].amount, 25.0))
        #expect(records[0].receiptNames.contains("Dinner"))
        #expect(records[0].receiptNames.contains("Coffee"))

        #expect(mePerson.netBalances(with: alice, rounded: false).isEmpty)
        // Bob's unpaid item must remain untouched.
        #expect(isClose(bob.sumOwed(to: mePerson), 10.0))
    }

    @Test func exactMutualOffsetProducesZeroNetAndSettlesCleanly() throws {
        let store = try InMemoryStore()
        defaults.set("USD", forKey: "CurrencySymbol")
        defaults.set(0, forKey: "ShareRounding")

        let mePerson = Person(name: "Me")
        mePerson.id = "ME"
        let alice = Person(name: "Alice")
        store.context.insert(mePerson)
        store.context.insert(alice)

        let r1 = Receipt(name: "Lunch")
        r1.setPersonWhoPaid(to: mePerson)
        r1.addPeopleWhoParticipated(from: [mePerson, alice])
        let i1 = ReceiptItem(name: "Ramen", price: 20.0, amount: 1)
        i1.setPurchaser(to: alice)
        r1.addReceiptItems(from: [i1])
        store.context.insert(r1)

        let r2 = Receipt(name: "Drinks")
        r2.setPersonWhoPaid(to: alice)
        r2.addPeopleWhoParticipated(from: [mePerson, alice])
        let i2 = ReceiptItem(name: "Beer", price: 20.0, amount: 1)
        i2.setPurchaser(to: mePerson)
        r2.addReceiptItems(from: [i2])
        store.context.insert(r2)
        try store.context.save()

        let net = mePerson.netBalances(with: alice, rounded: false)
        #expect(net.count == 1)
        #expect(isClose(net[0].net, 0.0))

        let records = SettlementEngine.settleUp(between: mePerson, and: alice, in: store.context)
        #expect(records.count == 1)
        #expect(isClose(records[0].amount, 0.0))
        #expect(mePerson.netBalances(with: alice, rounded: false).isEmpty)
    }
}
