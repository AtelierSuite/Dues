import SwiftUI

struct ReceiptItemRow: View {

    var name: String
    var price: Double
    var quantity: Int = 1
    var priceFont: Font = .subheadline
    var currencyCode: String?

    var body: some View {
        HStack(alignment: .center, spacing: 8.0) {
            HStack(alignment: .firstTextBaseline, spacing: 6.0) {
                Text(name)
                if quantity > 1 {
                    Text(verbatim: "×\(quantity)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(format(price, currencyCode: currencyCode))
                .font(priceFont)
                .monospaced()
        }
        .tint(.primary)
    }
}
