import Foundation
import Testing
@testable import Meloan

struct ReceiptSumTests {

    @Test func sumIsItemsPlusTaxMinusDiscount() throws {
        let dinner = try DinnerFixture()
        #expect(isClose(dinner.receipt.sumOfItems(), 80.0))
        #expect(isClose(dinner.receipt.sumOfTax(), 8.0))
        #expect(isClose(dinner.receipt.sumOfDiscount(), 4.0))
        #expect(isClose(dinner.receipt.sum(), 84.0))
    }

    @Test func emptyReceiptSumsToZero() throws {
        let store = try InMemoryStore()
        let receipt = Receipt(name: "Empty")
        store.context.insert(receipt)
        #expect(receipt.sum() == 0.0)
        #expect(receipt.sumUnpaid() == 0.0)
    }

    @Test func unpaidSumSpreadsTaxAndDiscountOverItems() throws {
        let dinner = try DinnerFixture()
        #expect(isClose(dinner.receipt.sumUnpaid(), 84.0))
        // Pasta: 20 x 1.05
        dinner.pasta.paid = true
        #expect(isClose(dinner.receipt.sumUnpaid(), 63.0))
        #expect(isClose(dinner.receipt.sumPaid(), 21.0))
    }

    @Test func nothingIsUnpaidWithoutItems() throws {
        let store = try InMemoryStore()
        let receipt = Receipt(name: "Only Tax")
        store.context.insert(receipt)
        receipt.addTaxItems(from: [TaxItem(name: "Tax", price: 5.0)])
        #expect(receipt.sumUnpaid() == 0.0)
    }

    @Test func unpaidSumNeverGoesNegative() throws {
        let store = try InMemoryStore()
        let receipt = Receipt(name: "Free Lunch")
        store.context.insert(receipt)
        receipt.addReceiptItems(from: [ReceiptItem(name: "Lunch", price: 10.0, amount: 1)])
        receipt.addDiscountItems(from: [DiscountItem(name: "Voucher", price: 15.0)])
        #expect(isClose(receipt.sum(), -5.0))
        #expect(receipt.sumUnpaid() == 0.0)
    }
}

struct ReceiptSettlementTests {

    // MARK: - Shared items

    @Test func sharedItemCostIsSplitEvenlyBetweenParticipants() throws {
        let dinner = try DinnerFixture()
        // Bob only shares the wine: (30 / 3) x 1.05
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.bob), 10.5))
    }

    @Test func sharedItemCostExcludesItemsThePersonHasPaid() throws {
        let dinner = try DinnerFixture()
        dinner.wine.addPersonWhoPaid(from: [dinner.alice])
        // Alice now only owes her steak: 30 x 1.05
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice), 31.5))
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.bob), 10.5))
    }

    // MARK: - sumOwed(to:for:)

    @Test func borrowerOwesTheirItemsAndShareScaledByOverallRate() throws {
        let dinner = try DinnerFixture()
        // Alice: (30 steak + 10 wine share) x 1.05
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice), 42.0))
        // Bob: 10 wine share x 1.05
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.bob), 10.5))
    }

    @Test func nothingIsOwedToSomeoneWhoDidNotPay() throws {
        let dinner = try DinnerFixture()
        #expect(dinner.receipt.sumOwed(to: dinner.alice, for: dinner.bob) == 0.0)
    }

    @Test func nonParticipantOwesNothing() throws {
        let dinner = try DinnerFixture()
        let carol = Person(name: "Carol")
        dinner.store.context.insert(carol)
        #expect(dinner.receipt.sumOwed(to: dinner.mePerson, for: carol) == 0.0)
    }

    @Test func paidItemsAreNoLongerOwed() throws {
        let dinner = try DinnerFixture()
        dinner.steak.paid = true
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice), 10.5))
        dinner.wine.addPersonWhoPaid(from: [dinner.alice])
        #expect(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice) == 0.0)
    }

    @Test func personSumOwedAddsUpReceiptsPaidByLender() throws {
        let dinner = try DinnerFixture()
        #expect(isClose(dinner.alice.sumOwed(to: dinner.mePerson), 42.0))
        #expect(dinner.alice.sumOwed(to: dinner.bob) == 0.0)
        #expect(dinner.alice.sumOwed(to: nil) == 0.0)
    }

    // MARK: - isPaid

    @Test func receiptWithoutItemsIsNotPaid() throws {
        let store = try InMemoryStore()
        let receipt = Receipt(name: "Empty")
        store.context.insert(receipt)
        #expect(!receipt.isPaid())
    }

    @Test func receiptIsPaidOnlyWhenEveryItemIsPaid() throws {
        let dinner = try DinnerFixture()
        #expect(!dinner.receipt.isPaid())
        dinner.steak.paid = true
        dinner.pasta.paid = true
        #expect(!dinner.receipt.isPaid())
        dinner.wine.paid = true
        #expect(dinner.receipt.isPaid())
    }

    // MARK: - setLenderItemsPaid

    @Test func setLenderItemsPaidSettlesThePayersShare() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setLenderItemsPaid()
        #expect(dinner.pasta.paid)
        #expect(!dinner.steak.paid)
        #expect(dinner.wine.personHasPaid(dinner.mePerson))
        #expect(!dinner.wine.personHasPaid(dinner.alice))
        #expect(!dinner.wine.paid)
        // Running it again must not add the payer twice.
        dinner.receipt.setLenderItemsPaid()
        #expect(dinner.wine.peopleWhoPaid?.count == 1)
    }

    @Test func setLenderItemsPaidMarksSharedItemPaidWhenPayerIsOnlyParticipant() throws {
        let store = try InMemoryStore()
        let mePerson = Person(name: "Me")
        let receipt = Receipt(name: "Solo")
        let snack = ReceiptItem(name: "Snack", price: 5.0, amount: 1)
        store.context.insert(mePerson)
        store.context.insert(receipt)
        receipt.setPersonWhoPaid(to: mePerson)
        receipt.addPeopleWhoParticipated(from: [mePerson])
        receipt.addReceiptItems(from: [snack])
        receipt.setLenderItemsPaid()
        #expect(snack.paid)
        #expect(receipt.isPaid())
    }

    @Test func setLenderItemsPaidWithoutPayerDoesNothing() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setPersonWhoPaid(to: nil)
        dinner.receipt.setLenderItemsPaid()
        #expect(!dinner.pasta.paid)
        #expect(dinner.wine.peopleWhoPaid?.isEmpty ?? true)
    }

    // MARK: - toggleSettled(_:)

    @Test func toggleSettledFlipsAnOwnedItem() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.toggleSettled(dinner.steak)
        #expect(dinner.steak.paid)
        dinner.receipt.toggleSettled(dinner.steak)
        #expect(!dinner.steak.paid)
    }

    @Test func toggleSettledSettlesASharedItemForEveryone() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.toggleSettled(dinner.wine)
        #expect(dinner.wine.paid)
        for person in [dinner.mePerson, dinner.alice, dinner.bob] {
            #expect(dinner.wine.personHasPaid(person))
        }
        #expect(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.bob) == 0.0)
    }

    @Test func toggleSettledUnsettlesASharedItemButKeepsThePayer() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.toggleSettled(dinner.wine)
        dinner.receipt.toggleSettled(dinner.wine)
        #expect(!dinner.wine.paid)
        #expect(dinner.wine.personHasPaid(dinner.mePerson))
        #expect(!dinner.wine.personHasPaid(dinner.alice))
        #expect(!dinner.wine.personHasPaid(dinner.bob))
    }

    @Test func toggleSettledCompletesAPartiallyPaidSharedItem() throws {
        let dinner = try DinnerFixture()
        dinner.wine.addPersonWhoPaid(from: [dinner.alice])
        dinner.receipt.toggleSettled(dinner.wine)
        #expect(dinner.wine.paid)
        #expect(dinner.wine.peopleWhoPaid?.count == 3)
    }

    // MARK: - toggleSettled(_:for:)

    @Test func toggleSettledForPersonFlipsAnOwnedItem() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.toggleSettled(dinner.steak, for: dinner.alice)
        #expect(dinner.steak.paid)
        dinner.receipt.toggleSettled(dinner.steak, for: dinner.alice)
        #expect(!dinner.steak.paid)
    }

    @Test func toggleSettledForPersonTracksEachShareSeparately() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.toggleSettled(dinner.wine, for: dinner.alice)
        #expect(dinner.wine.personHasPaid(dinner.alice))
        #expect(!dinner.wine.paid)
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice), 31.5))

        dinner.receipt.toggleSettled(dinner.wine, for: dinner.bob)
        dinner.receipt.toggleSettled(dinner.wine, for: dinner.mePerson)
        #expect(dinner.wine.paid)

        dinner.receipt.toggleSettled(dinner.wine, for: dinner.alice)
        #expect(!dinner.wine.personHasPaid(dinner.alice))
        #expect(!dinner.wine.paid)
    }
}

struct ReceiptSetSettledTests {

    @Test func setSettledMarksAnOwnedItemAndIsRepeatable() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setSettled(dinner.steak, paid: true)
        dinner.receipt.setSettled(dinner.steak, paid: true)
        #expect(dinner.steak.paid)
        dinner.receipt.setSettled(dinner.steak, paid: false)
        #expect(!dinner.steak.paid)
    }

    @Test func setSettledForSomeoneElseLeavesAnOwnedItemAlone() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setSettled(dinner.steak, paid: true, for: dinner.bob)
        #expect(!dinner.steak.paid)
        dinner.receipt.setSettled(dinner.steak, paid: true, for: dinner.alice)
        #expect(dinner.steak.paid)
    }

    @Test func setSettledSettlesASharedItemForEveryone() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setSettled(dinner.wine, paid: true)
        dinner.receipt.setSettled(dinner.wine, paid: true)
        #expect(dinner.wine.paid)
        #expect(dinner.wine.peopleWhoPaid?.count == 3)
    }

    @Test func setSettledUnpaidKeepsThePayersShare() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setSettled(dinner.wine, paid: true)
        dinner.receipt.setSettled(dinner.wine, paid: false)
        #expect(!dinner.wine.paid)
        #expect(dinner.wine.personHasPaid(dinner.mePerson))
        #expect(!dinner.wine.personHasPaid(dinner.alice))
    }

    @Test func setSettledForPersonSettlesOnlyTheirShare() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setSettled(dinner.wine, paid: true, for: dinner.alice)
        #expect(dinner.wine.personHasPaid(dinner.alice))
        #expect(!dinner.wine.paid)
        dinner.receipt.setSettled(dinner.wine, paid: true, for: dinner.bob)
        dinner.receipt.setSettled(dinner.wine, paid: true, for: dinner.mePerson)
        #expect(dinner.wine.paid)
    }

    @Test func setSettledReceiptMarksEveryItem() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setSettled(paid: true)
        #expect(dinner.receipt.isPaid())
        #expect(dinner.receipt.sumUnpaid() == 0.0)
        dinner.receipt.setSettled(paid: false)
        #expect(!dinner.steak.paid && !dinner.pasta.paid && !dinner.wine.paid)
    }

    @Test func setSettledReceiptForPersonClearsWhatTheyOwe() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setSettled(paid: true, for: dinner.alice)
        #expect(dinner.steak.paid)
        #expect(!dinner.pasta.paid)
        #expect(dinner.wine.personHasPaid(dinner.alice))
        #expect(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice) == 0.0)
        #expect(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.bob) > 0.0)
    }

    @Test func setSettledReceiptIgnoresSharedItemsForNonParticipants() throws {
        let dinner = try DinnerFixture()
        let carol = Person(name: "Carol")
        dinner.store.context.insert(carol)
        dinner.receipt.setSettled(paid: true, for: carol)
        #expect(!dinner.wine.personHasPaid(carol))
    }

    @Test func perReceiptCurrencyGroupsIOUTotalsByCurrency() throws {
        let store = try InMemoryStore()
        defaults.set("USD", forKey: "CurrencySymbol")
        let mePerson = Person(name: "Me")
        mePerson.id = "ME"
        let alice = Person(name: "Alice")
        store.context.insert(mePerson)
        store.context.insert(alice)

        let usdReceipt = Receipt(name: "NY Dinner")
        usdReceipt.currencyCode = "USD"
        usdReceipt.setPersonWhoPaid(to: mePerson)
        usdReceipt.addPeopleWhoParticipated(from: [mePerson, alice])
        let burger = ReceiptItem(name: "Burger", price: 20.0, amount: 1)
        burger.setPurchaser(to: alice)
        usdReceipt.addReceiptItems(from: [burger])
        store.context.insert(usdReceipt)

        let jpyReceipt = Receipt(name: "Tokyo Ramen")
        jpyReceipt.currencyCode = "JPY"
        jpyReceipt.setPersonWhoPaid(to: mePerson)
        jpyReceipt.addPeopleWhoParticipated(from: [mePerson, alice])
        let ramen = ReceiptItem(name: "Ramen", price: 1500.0, amount: 1)
        ramen.setPurchaser(to: alice)
        jpyReceipt.addReceiptItems(from: [ramen])
        store.context.insert(jpyReceipt)

        try store.context.save()

        let balances = alice.sumsOwedByCurrency(to: mePerson, rounded: false)
        #expect(balances == [
            CurrencyAmount(currencyCode: "USD", amount: 20.0),
            CurrencyAmount(currencyCode: "JPY", amount: 1500.0)
        ])
        #expect(jpyReceipt.decimalPlaces == 0)
        #expect(usdReceipt.decimalPlaces == 2)
    }
}
