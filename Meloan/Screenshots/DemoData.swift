#if DEBUG && targetEnvironment(simulator)
import Foundation
import SwiftData
import UIKit

/// The people and receipts shown in the App Store screenshots, in English or Japanese to match
/// the language the app runs in.
enum DemoData {

    static let dinnerWithAliceID = "demo-dinner-with-alice"
    static let teamDinnerID = "demo-team-dinner"

    static let inMemoryContainer: ModelContainer = {
        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true,
                                               cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema,
                                      migrationPlan: DuesMigrationPlan.self,
                                      configurations: [configuration])
        } catch {
            fatalError("Could not create the demo ModelContainer: \(error)")
        }
    }()

    static var peopleSearchTerm: String { localized("Yuuka", "ユウカ") }
    static var itemsSearchTerm: String { localized("Steak", "ステーキ") }

    private static var isJapanese: Bool {
        Locale.preferredLanguages.first?.hasPrefix("ja") ?? false
    }

    private static func localized(_ english: String, _ japanese: String) -> String {
        isJapanese ? japanese : english
    }

    // MARK: - Seeding

    @MainActor
    static func seed(in modelContext: ModelContext) {
        guard modelContext.container === inMemoryContainer,
              (try? modelContext.fetchCount(FetchDescriptor<Receipt>())) == 0 else { return }

        let mePerson = Person(name: NSLocalizedString("People.Me", comment: ""))
        mePerson.id = "ME"
        mePerson.photo = UIImage(named: "Profile.Me.Circle")?.pngData()
        let alice = Person(name: localized("Yuuka", "ユウカ"))
        let kris = Person(name: localized("Serika", "セリカ"))
        let mark = Person(name: localized("Fuuka", "フウカ"))
        for person in [mePerson, alice, kris, mark] {
            modelContext.insert(person)
        }

        // Newest first on the Receipts tab.
        let now = Date(timeIntervalSince1970: 1791014400)
        var receipts = [
            dinnerWithAlice(payer: mePerson, alice: alice),
            teamDinner(payer: mePerson, alice: alice, kris: kris, mark: mark),
            groupOrder(payer: mePerson, kris: kris, mark: mark),
            drinks(payer: alice, mePerson: mePerson, kris: kris, mark: mark)
        ]
        let outings = [
            ("Abydos Picnic", "アビドスの遠足", "Steak Sandwich", "ステーキサンド", 9.50),
            ("Festival Stall", "お祭りの屋台", "Steak Skewers", "串焼きステーキ", 6.00),
            ("Seminar Lunch", "セミナーの昼食会", "Steak Bowl", "ステーキ丼", 12.80),
            ("Campus Café", "学園カフェ", "Hamburg Steak", "ハンバーグステーキ", 14.20),
            ("Engineering Club", "エンジニア部の懇親会", "Pepper Steak", "ペッパーステーキ", 16.50),
            ("After Practice", "練習帰り", "Steak Salad", "ステーキサラダ", 10.90),
            ("Tea Party", "ティーパーティー", "Steak Pie", "ステーキパイ", 8.40)
        ]
        for (index, outing) in outings.enumerated() {
            let guest = [alice, kris, mark][index % 3]
            let meal = makeReceipt("demo-meal-\(index)", name: localized(outing.0, outing.1),
                                   payer: guest, participants: [mePerson, guest],
                                   items: [Item(localized(outing.2, outing.3), outing.4, mePerson),
                                           Item(localized("Lemon Tea", "レモンティー"), 3.50, guest)],
                                   taxes: [])
            receipts.append(meal)
        }
        for (index, receipt) in receipts.enumerated() {
            receipt.dateAdded = now.addingTimeInterval(-Double(index) * 86400)
            modelContext.insert(receipt)
        }
        try? modelContext.save()
    }

    /// A purchased item, assigned to `person` or shared when there is none.
    private struct Item {
        let name: String
        let price: Double
        let person: Person?

        init(_ name: String, _ price: Double, _ person: Person?) {
            self.name = name
            self.price = price
            self.person = person
        }
    }

    // Items are spaced a second apart so that they keep their order.
    private static func makeReceipt(_ id: String, name: String, payer: Person, participants: [Person],
                                    items: [Item], taxes: [(name: String, price: Double)]) -> Receipt {
        let receipt = Receipt(name: name)
        receipt.id = id
        receipt.currencyCode = isJapanese ? "JPY" : "USD"
        let unit = isJapanese ? 100.0 : 1.0
        let start = Date(timeIntervalSince1970: 1791014400 - Double(id.utf8.reduce(0) { $0 + Int($1) }) * 30)
        receipt.addReceiptItems(from: items.enumerated().map { index, item in
            let receiptItem = ReceiptItem(name: item.name, price: item.price * unit, amount: 1)
            receiptItem.person = item.person
            receiptItem.dateAdded = start.addingTimeInterval(Double(index))
            return receiptItem
        })
        receipt.addTaxItems(from: taxes.enumerated().map { index, tax in
            let taxItem = TaxItem(name: tax.name, price: tax.price * unit)
            taxItem.dateAdded = start.addingTimeInterval(Double(index))
            return taxItem
        })
        receipt.personWhoPaid = payer
        receipt.addPeopleWhoParticipated(from: participants)
        receipt.setLenderItemsPaid()
        return receipt
    }

    /// Marks a shared item paid by some of the participants, or an assigned item as paid.
    private static func settle(_ itemName: String, in receipt: Receipt, by people: [Person] = []) {
        guard let item = receipt.items().first(where: { $0.name == itemName }) else { return }
        if item.person != nil {
            item.paid = true
        } else {
            for person in people {
                receipt.toggleSettled(item, for: person)
            }
        }
    }

    // MARK: - Receipts

    private static func dinnerWithAlice(payer: Person, alice: Person) -> Receipt {
        makeReceipt(dinnerWithAliceID, name: localized("Dinner with Yuuka", "ユウカと夕食"),
                    payer: payer, participants: [payer, alice],
                    items: [
                        Item(localized("Appetizers", "前菜"), 10.0, nil),
                        Item(localized("Spaghetti Bolognese", "スパゲッティ・ボロネーゼ"), 14.0, payer),
                        Item(localized("Steak and Mash", "ステーキ＆マッシュポテト"), 21.0, alice),
                        Item(localized("Iced Tea", "アイスティー"), 4.90, nil)
                    ],
                    taxes: [
                        (localized("Goods and Services Tax", "消費税"), 3.99),
                        (localized("Service Charge", "サービス料"), 4.99)
                    ])
    }

    private static func teamDinner(payer: Person, alice: Person, kris: Person, mark: Person) -> Receipt {
        let steakPlatter = localized("Steak Platter", "ステーキプラッター")
        let carbonara = localized("Spaghetti Carbonara (Extra Sauce, Extra Cheese)",
                                  "カルボナーラ（ソース・チーズ増量）")
        let sirloin = localized("Sirloin Steak (Black Pepper Sauce)", "サーロインステーキ（黒胡椒ソース）")
        let iceWater = localized("Ice Water", "お冷や")
        let receipt = makeReceipt(teamDinnerID, name: localized("Game Club Dinner",
                                                                "ゲーム開発部の夕食会"),
                                  payer: payer, participants: [payer, alice, kris, mark],
                                  items: [
                                    Item(steakPlatter, 42.0, nil),
                                    Item(carbonara, 12.0, alice),
                                    Item(localized("Fish & Chips", "フィッシュ＆チップス"), 11.0, mark),
                                    Item(sirloin, 16.0, kris),
                                    Item(localized("Grilled Chicken Salad", "グリルチキンサラダ"), 13.0, payer),
                                    Item(iceWater, 1.0, nil)
                                  ],
                                  taxes: [
                                    (localized("Service Charge", "サービス料"), 9.50),
                                    (localized("Goods and Services Tax", "消費税"), 9.41)
                                  ])
        settle(steakPlatter, in: receipt, by: [mark])
        settle(carbonara, in: receipt)
        settle(sirloin, in: receipt)
        settle(iceWater, in: receipt, by: [alice, kris, mark])
        return receipt
    }

    private static func groupOrder(payer: Person, kris: Person, mark: Person) -> Receipt {
        let pizza = localized("Margherita Pizza", "マルゲリータピザ")
        let fries = localized("Truffle Fries", "トリュフフライ")
        let receipt = makeReceipt("demo-group-order", name: localized("Abydos Lunch Order", "アビドスのお弁当代"),
                                  payer: payer, participants: [payer, kris, mark],
                                  items: [
                                    Item(localized("Tomato Basil Pasta", "トマトバジルパスタ"), 12.80, kris),
                                    Item(pizza, 18.50, nil),
                                    Item(fries, 8.90, mark),
                                    Item(localized("Iced Lemon Tea", "アイスレモンティー"), 3.20, payer),
                                    Item(localized("Delivery Fee", "配達料"), 4.99, nil)
                                  ],
                                  taxes: [
                                    (localized("Goods and Services Tax", "消費税"), 4.36)
                                  ])
        settle(pizza, in: receipt, by: [mark])
        settle(fries, in: receipt)
        return receipt
    }

    /// Paid by someone else and settled in full, so it stays out of the IOUs owed to me.
    private static func drinks(payer: Person, mePerson: Person, kris: Person, mark: Person) -> Receipt {
        let receipt = makeReceipt("demo-drinks", name: localized("Trinity Tea Party", "トリニティのお茶会"),
                                  payer: payer, participants: [mePerson, payer, kris, mark],
                                  items: [
                                    Item(localized("Jasmine Tea", "ジャスミン茶"), 38.0, nil),
                                    Item(localized("Ginger Ale", "ジンジャーエール"), 9.0, mePerson),
                                    Item(localized("Lemon Soda", "レモンソーダ"), 8.0, kris),
                                    Item(localized("Cola", "コーラ"), 4.0, mark),
                                    Item(localized("Edamame", "枝豆"), 6.0, nil)
                                  ],
                                  taxes: [
                                    (localized("Service Charge", "サービス料"), 6.50)
                                  ])
        for item in receipt.items() where !item.paid {
            if item.person != nil {
                item.paid = true
            } else {
                receipt.toggleSettled(item)
            }
        }
        return receipt
    }
}
#endif
