import SwiftData
import SwiftUI

struct ReceiptItemAssignableRow: View {

    @Binding var item: ReceiptDraft.Item
    var peopleWhoParticipated: [Person]
    var placeholderText: String
    var currencyCode: String?
    @State private var isSplitEditorPresented: Bool = false
    @ScaledMetric(relativeTo: .subheadline) var priceFieldWidth: CGFloat = 120.0

    var body: some View {
        VStack(alignment: .leading, spacing: 6.0) {
            HStack(alignment: .center, spacing: 12.0) {
                Menu {
                    Button {
                        item.person = nil
                        item.sharedWith = []
                        item.splitMode = .equal
                        item.splitValues = [:]
                    } label: {
                        Image("Profile.Shared.Circle")
                        Text("Shared.Shared")
                    }
                    if peopleWhoParticipated.count >= 2 {
                        Button {
                            isSplitEditorPresented = true
                        } label: {
                            Label("Receipt.Split.Customize", systemImage: "slider.horizontal.3")
                        }
                    }
                    Divider()
                    ForEach(peopleWhoParticipated) { person in
                        Button {
                            item.person = person
                            item.sharedWith = []
                            item.splitMode = .equal
                            item.splitValues = [:]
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
            if item.hasCustomSplit {
                Button {
                    isSplitEditorPresented = true
                } label: {
                    HStack(spacing: 4.0) {
                        Image(systemName: "slider.horizontal.3")
                        Text(customSplitBadgeText)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 42.0)
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $isSplitEditorPresented) {
            NavigationStack {
                ReceiptItemSplitEditor(
                    itemName: item.name,
                    itemPrice: item.price,
                    participants: peopleWhoParticipated,
                    currencyCode: currencyCode,
                    initialSharedWith: item.sharedWith,
                    initialSplitMode: item.splitMode,
                    initialSplitValues: item.splitValues
                ) { chosen, mode, values in
                    if chosen.count == 1 && mode == .equal {
                        item.person = chosen[0]
                        item.sharedWith = []
                        item.splitMode = .equal
                        item.splitValues = [:]
                    } else {
                        item.person = nil
                        let allIDs = Set(peopleWhoParticipated.map(\.id))
                        item.sharedWith = Set(chosen.map(\.id)) == allIDs ? [] : chosen
                        item.splitMode = mode
                        item.splitValues = mode == .equal ? [:] : values
                    }
                }
            }
        }
        .onChange(of: peopleWhoParticipated, initial: false) { _, _ in
            let participantIDs = Set(peopleWhoParticipated.map(\.id))
            if let personWhoOrdered = item.person, !participantIDs.contains(personWhoOrdered.id) {
                item.person = nil
            }
            item.sharedWith.removeAll { !participantIDs.contains($0.id) }
            item.splitValues = item.splitValues.filter { participantIDs.contains($0.key) }
        }
    }

    private var customSplitBadgeText: String {
        let sharers = item.sharedWith.isEmpty ? peopleWhoParticipated : item.sharedWith
        let peopleText = item.sharedWith.isEmpty
            ? NSLocalizedString("Shared.Shared", comment: "")
            : sharers.map(\.name).joined(separator: ", ")
        if item.splitMode == .equal {
            return peopleText
        }
        let modeText = NSLocalizedString(item.splitMode.localizationKey, comment: "")
        return "\(peopleText) · \(modeText)"
    }
}
