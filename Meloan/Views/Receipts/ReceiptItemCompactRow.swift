import SwiftUI

struct ReceiptItemCompactRow: View {

    // Not read directly, but keeps the row re-rendering when the currency changes.
    @AppStorage(wrappedValue: "", "CurrencySymbol", store: defaults) var currencySymbol: String
    @AppStorage(wrappedValue: false, "UseCurrencyGlyph", store: defaults) var useCurrencyGlyph: Bool
    var name: String
    var price: Double
    var quantity: Int = 1
    var isPaid: Bool = false
    var person: Person?
    var hidesPhoto: Bool = false
    var currencyCode: String?

    var body: some View {
        HStack(alignment: .top, spacing: 8.0) {
            PersonAvatar(person: person, size: 16.0)
                .opacity(hidesPhoto ? 0 : 1)
            Group {
                Text(quantity > 1 ? "\(name) ×\(quantity)" : name)
                Spacer()
                Text(format(price, currencyCode: currencyCode))
            }
            .strikethrough(isPaid)
        }
        .font(.subheadline)
        .monospaced()
    }
}
