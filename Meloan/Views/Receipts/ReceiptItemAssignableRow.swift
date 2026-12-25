import SwiftData
import SwiftUI

struct ReceiptItemAssignableRow: View {

    @Binding var item: ReceiptDraft.Item
    var peopleWhoParticipated: [Person]
    var placeholderText: String
    var currencyCode: String?
    @ScaledMetric(relativeTo: .subheadline) var priceFieldWidth: CGFloat = 120.0

    var body: some View {
        HStack(alignment: .center, spacing: 16.0) {
            Menu {
                Button {
                    item.person = nil
                } label: {
                    Image("Profile.Shared.Circle")
                    Text("Shared.Shared")
                }
                ForEach(peopleWhoParticipated) { person in
                    Button {
                        item.person = person
                    } label: {
                        PersonRow(person: person)
                    }
                }
            } label: {
                PersonAvatar(person: item.person, size: 30.0)
            }
            .fixedSize()
            .accessibilityLabel(Text("Receipt.Item.Assignee"))
            .accessibilityValue(Text(item.person?.name ?? NSLocalizedString("Shared.Shared", comment: "")))
            TextField(LocalizedStringKey(placeholderText), text: $item.name)
                .textInputAutocapitalization(.words)
            Menu {
                Button {
                    item.amount = min(999, max(item.amount, 1) + 1)
                } label: {
                    Label("Receipt.Item.Quantity.Increase", systemImage: "plus")
                }
                Button {
                    item.amount = max(1, item.amount - 1)
                } label: {
                    Label("Receipt.Item.Quantity.Decrease", systemImage: "minus")
                }
                .disabled(item.amount <= 1)
                Divider()
                ForEach(1...10, id: \.self) { qty in
                    Button {
                        item.amount = qty
                    } label: {
                        HStack {
                            Text(verbatim: "×\(qty)")
                            if item.amount == qty {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Text(verbatim: "×\(max(item.amount, 1))")
                    .font(.caption.monospacedDigit())
                    .fontWeight(item.amount > 1 ? .semibold : .regular)
                    .foregroundStyle(item.amount > 1 ? Color.accentColor : Color.secondary)
                    .padding(.horizontal, 6.0)
                    .padding(.vertical, 3.0)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
            }
            .fixedSize()
            .accessibilityLabel(Text("Receipt.Item.Quantity"))
            .accessibilityValue(Text(verbatim: "\(max(item.amount, 1))"))
            Divider()
            TextField("Receipt.Price", value: $item.price, format: priceFormatStyle(currencyCode: currencyCode))
                .multilineTextAlignment(.trailing)
                .keyboardType(.decimalPad)
                .font(.subheadline)
                .monospaced()
                .frame(maxWidth: priceFieldWidth)
        }
        .onChange(of: peopleWhoParticipated, initial: false) { _, _ in
            if let personWhoOrdered = item.person {
                if !peopleWhoParticipated.contains(where: { $0.id == personWhoOrdered.id }) {
                    item.person = nil
                }
            }
        }
    }
}
