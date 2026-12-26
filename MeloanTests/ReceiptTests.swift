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
        receipt.personWhoPaid = mePerson
        receipt.addPeopleWhoParticipated(from: [mePerson])
        receipt.addReceiptItems(from: [snack])
        receipt.setLenderItemsPaid()
        #expect(snack.paid)
        #expect(receipt.isPaid())
    }

    @Test func setLenderItemsPaidWithoutPayerDoesNothing() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.personWhoPaid = nil
        dinner.receipt.setLenderItemsPaid()
        #expect(!dinner.pasta.paid)
        #expect(dinner.wine.peopleWhoPaid?.isEmpty ?? true)
    }

    @Test func clearLenderItemsPaidMakesTheOldPayerOweTheirShareAgain() throws {
        let dinner = try DinnerFixture()
        dinner.receipt.setLenderItemsPaid()
        dinner.wine.addPersonWhoPaid(from: [dinner.bob])
        dinner.receipt.clearLenderItemsPaid()
        dinner.receipt.personWhoPaid = dinner.alice
        dinner.receipt.setLenderItemsPaid()
        // Me: (20 pasta + 10 wine share) x 1.05
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.alice, for: dinner.mePerson), 31.5))
        #expect(dinner.receipt.sumOwed(to: dinner.alice, for: dinner.bob) == 0.0)
        #expect(dinner.steak.paid)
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
        #expect(!dinner.receipt.setSettled(dinner.steak, paid: true, for: dinner.bob))
        #expect(!dinner.steak.paid)
        #expect(dinner.receipt.setSettled(dinner.steak, paid: true, for: dinner.alice))
        #expect(dinner.steak.paid)
    }

    @Test func setSettledReportsWhenThePersonIsNotASharer() throws {
        let dinner = try DinnerFixture()
        dinner.wine.sharedWith = [dinner.mePerson, dinner.alice]
        #expect(!dinner.receipt.setSettled(dinner.wine, paid: true, for: dinner.bob))
        #expect(!dinner.wine.personHasPaid(dinner.bob))
        #expect(dinner.receipt.setSettled(dinner.wine, paid: true, for: dinner.alice))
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
        usdReceipt.personWhoPaid = mePerson
        usdReceipt.addPeopleWhoParticipated(from: [mePerson, alice])
        let burger = ReceiptItem(name: "Burger", price: 20.0, amount: 1)
        burger.setPurchaser(to: alice)
        usdReceipt.addReceiptItems(from: [burger])
        store.context.insert(usdReceipt)

        let jpyReceipt = Receipt(name: "Tokyo Ramen")
        jpyReceipt.currencyCode = "JPY"
        jpyReceipt.personWhoPaid = mePerson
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

    @Test func subsetSharedItemChargesOnlySelectedSharers() throws {
        let dinner = try DinnerFixture()
        // Wine (30.00 x 1.05 = 31.50) shared only between Alice and Bob (Me excluded).
        dinner.receipt.updateCustomSplit(for: dinner.wine,
                                         sharedWith: [dinner.alice, dinner.bob],
                                         splitMode: .equal,
                                         splitValues: [:],
                                         markSelfPaid: true)
        // Alice: steak 31.50 + half of wine 15.75 = 47.25
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice), 47.25))
        // Bob: half of wine 15.75
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.bob), 15.75))
        // Me is not a sharer, so settling Alice + Bob marks wine paid.
        dinner.receipt.toggleSettled(dinner.wine, for: dinner.alice)
        #expect(!dinner.wine.paid)
        dinner.receipt.toggleSettled(dinner.wine, for: dinner.bob)
        #expect(dinner.wine.paid)
    }

    @Test func unevenSplitsBySharesPercentageAndExactAmount() throws {
        let dinner = try DinnerFixture()
        // Shares: Alice 2, Bob 1 on Wine (31.50 after tax/discount) -> Alice 21.00, Bob 10.50
        dinner.receipt.updateCustomSplit(for: dinner.wine,
                                         sharedWith: [dinner.alice, dinner.bob],
                                         splitMode: .shares,
                                         splitValues: [dinner.alice.id: 2, dinner.bob.id: 1],
                                         markSelfPaid: false)
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice), 31.5 + 21.0))
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.bob), 10.5))

        // Percentage: Alice 75%, Bob 25% -> 23.63 / 7.87 (exact sum 31.50)
        dinner.receipt.updateCustomSplit(for: dinner.wine,
                                         sharedWith: [dinner.alice, dinner.bob],
                                         splitMode: .percentage,
                                         splitValues: [dinner.alice.id: 75, dinner.bob.id: 25],
                                         markSelfPaid: false)
        let aliceWine = dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice) - 31.5
        let bobWine = dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.bob)
        #expect(isClose(aliceWine + bobWine, 31.5))
        #expect(aliceWine > bobWine * 2.5)

        // Exact: Alice 20, Bob 10 on 30 wine -> scaled by 1.05 -> Alice 21.00, Bob 10.50
        dinner.receipt.updateCustomSplit(for: dinner.wine,
                                         sharedWith: [dinner.alice, dinner.bob],
                                         splitMode: .exact,
                                         splitValues: [dinner.alice.id: 20, dinner.bob.id: 10],
                                         markSelfPaid: false)
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.alice), 31.5 + 21.0))
        #expect(isClose(dinner.receipt.sumOwed(to: dinner.mePerson, for: dinner.bob), 10.5))
    }

    @Test func receiptSortOptionsSortByDateNameTotalAndUnpaid() throws {
        let store = try InMemoryStore()
        let r1 = Receipt(name: "Beta")
        r1.transactionDate = Date(timeIntervalSince1970: 2000)
        r1.addReceiptItems(from: [ReceiptItem(name: "A", price: 50.0, amount: 1)])
        let r2 = Receipt(name: "Alpha")
        r2.transactionDate = Date(timeIntervalSince1970: 3000)
        let paidItem = ReceiptItem(name: "B", price: 100.0, amount: 1)
        paidItem.paid = true
        r2.addReceiptItems(from: [paidItem])
        let r3 = Receipt(name: "Gamma")
        r3.transactionDate = Date(timeIntervalSince1970: 1000)
        r3.addReceiptItems(from: [ReceiptItem(name: "C", price: 20.0, amount: 1)])
        for receipt in [r1, r2, r3] { store.context.insert(receipt) }
        try store.context.save()

        let list = [r1, r2, r3]
        #expect(ReceiptSortOption.date.sort(list, ascending: false).map(\.name) == ["Alpha", "Beta", "Gamma"])
        #expect(ReceiptSortOption.date.sort(list, ascending: true).map(\.name) == ["Gamma", "Beta", "Alpha"])
        #expect(ReceiptSortOption.name.sort(list, ascending: true).map(\.name) == ["Alpha", "Beta", "Gamma"])
        #expect(ReceiptSortOption.total.sort(list, ascending: false).map(\.name) == ["Alpha", "Beta", "Gamma"])
        #expect(ReceiptSortOption.unpaid.sort(list, ascending: false).map(\.name) == ["Beta", "Gamma", "Alpha"])
    }
}
