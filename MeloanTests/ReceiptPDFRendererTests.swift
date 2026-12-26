import Foundation
import PDFKit
import Testing
@testable import Meloan

struct ReceiptPDFRendererTests {

    @Test(arguments: 1...16)
    func headingsAndTotalsAreNeverCutOff(itemCount: Int) throws {
        let dinner = try DinnerFixture()
        for index in 0..<itemCount {
            dinner.receipt.addReceiptItems(from: [ReceiptItem(name: "Item \(index)", price: 1.0, amount: 1)])
        }
        let document = try #require(PDFDocument(data: ReceiptPDFRenderer(receipt: dinner.receipt).render()))
        for key in ["Receipt.Discounts", "Receipt.Taxes", "Receipt.Total.BeforeTax",
                    "Receipt.Total.AfterTax", "Receipt.IOUSummary"] {
            let text = NSLocalizedString(key, comment: "")
            let match = try #require(document.findString(text, withOptions: []).first, "\(text)")
            let page = try #require(match.pages.first)
            #expect(match.bounds(for: page).minY >= 0.0, "\(text)")
        }
    }
}
