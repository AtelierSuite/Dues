import SwiftUI

struct ReceiptItemEditableRow: View {

    @Binding var name: String
    @Binding var price: Double
    var placeholderText: String
    var currencyCode: String?
    var isDisabled: Bool
    @ScaledMetric(relativeTo: .subheadline) var priceFieldWidth: CGFloat = 120.0

    init(item: Binding<ReceiptDraft.Adjustment>, placeholderText: String, currencyCode: String? = nil) {
        self._name = item.name
        self._price = item.price
        self.placeholderText = placeholderText
        self.currencyCode = currencyCode
        self.isDisabled = AutoCharges.isAutomatic(taxItemID: item.wrappedValue.id)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16.0) {
            TextField(LocalizedStringKey(placeholderText), text: $name)
                .textInputAutocapitalization(.words)
            Divider()
            TextField("Receipt.Price", value: $price, format: priceFormatStyle(currencyCode: currencyCode))
                .multilineTextAlignment(.trailing)
                .keyboardType(.decimalPad)
                .monospaced()
                .font(.subheadline)
                .frame(maxWidth: priceFieldWidth)
        }
        .disabled(isDisabled)
        .foregroundStyle(isDisabled ? Color.secondary : Color.primary)
    }
}
