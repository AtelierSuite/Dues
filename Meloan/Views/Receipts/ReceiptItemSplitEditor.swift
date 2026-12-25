import SwiftUI

struct ReceiptItemSplitEditor: View {

    @Environment(\.dismiss) var dismiss
    var itemName: String
    var itemPrice: Double
    var participants: [Person]
    var currencyCode: String?
    @State private var selectedIDs: Set<String>
    @State private var splitMode: ItemSplitMode
    @State private var splitValues: [String: Double]
    var onSave: (_ sharedWith: [Person], _ splitMode: ItemSplitMode, _ splitValues: [String: Double]) -> Void

    init(itemName: String, itemPrice: Double, participants: [Person], currencyCode: String?,
         initialSharedWith: [Person], initialSplitMode: ItemSplitMode, initialSplitValues: [String: Double],
         onSave: @escaping (_ sharedWith: [Person], _ splitMode: ItemSplitMode, _ splitValues: [String: Double]) -> Void) {
        self.itemName = itemName
        self.itemPrice = itemPrice
        self.participants = participants
        self.currencyCode = currencyCode
        self.onSave = onSave
        let initialIDs = initialSharedWith.isEmpty
            ? Set(participants.map(\.id))
            : Set(initialSharedWith.map(\.id)).intersection(Set(participants.map(\.id)))
        self._selectedIDs = State(initialValue: initialIDs.isEmpty ? Set(participants.map(\.id)) : initialIDs)
        self._splitMode = State(initialValue: initialSplitMode)
        self._splitValues = State(initialValue: initialSplitValues)
    }

    private var selectedParticipants: [Person] {
        participants.filter { selectedIDs.contains($0.id) }
    }

    private var computedPreviews: [String: Double] {
        let sharers = selectedParticipants
        guard !sharers.isEmpty else { return [:] }
        let places = currencyDecimalPlaces(for: currencyCode)
        let totalMinor = Money.minorUnits(itemPrice, places: places)
        let allocated: [Int64]
        if splitMode == .equal {
            allocated = Money.split(totalMinor, into: sharers.count)
        } else {
            let defaultVal: Double = splitMode == .shares ? 1.0 : 0.0
            let weights = sharers.map { Int64((max(0.0, splitValues[$0.id] ?? defaultVal) * 10_000.0).rounded()) }
            allocated = weights.reduce(0, +) == 0
                ? Money.split(totalMinor, into: sharers.count)
                : Money.allocate(totalMinor, by: weights)
        }
        return Dictionary(uniqueKeysWithValues: zip(sharers.map(\.id), allocated.map { Money.amount($0, places: places) }))
    }

    var body: some View {
        List {
            Section {
                Picker("Receipt.Split.Mode", selection: $splitMode) {
                    ForEach(ItemSplitMode.allCases, id: \.self) { mode in
                        Text(LocalizedStringKey(mode.localizationKey)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4.0, leading: 0.0, bottom: 4.0, trailing: 0.0))
            } header: {
                Text("Receipt.Split.Mode")
            }

            Section {
                ForEach(participants) { person in
                    let isSelected = selectedIDs.contains(person.id)
                    HStack(alignment: .center, spacing: 12.0) {
                        Button {
                            toggleSelection(for: person)
                        } label: {
                            HStack(spacing: 12.0) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                                PersonRow(person: person)
                                    .tint(.primary)
                            }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        if isSelected {
                            if splitMode == .equal {
                                if let preview = computedPreviews[person.id] {
                                    Text(format(preview, currencyCode: currencyCode))
                                        .font(.subheadline)
                                        .monospaced()
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                HStack(spacing: 6.0) {
                                    TextField(valuePlaceholder, value: valueBinding(for: person.id),
                                              format: valueFormatStyle)
                                        .multilineTextAlignment(.trailing)
                                        .keyboardType(.decimalPad)
                                        .font(.subheadline)
                                        .monospaced()
                                        .frame(width: 52.0)
                                    if let unit = unitSuffix {
                                        Text(unit)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    if let preview = computedPreviews[person.id], splitMode != .exact {
                                        Text(format(preview, currencyCode: currencyCode))
                                            .font(.caption)
                                            .monospaced()
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                }
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Receipt.Split.Sharers")
                    Spacer()
                    Button("Receipt.Split.SelectAll") {
                        selectedIDs = Set(participants.map(\.id))
                        seedValuesIfNeeded(for: splitMode)
                    }
                    .font(.caption)
                    .textCase(.none)
                }
            } footer: {
                if let summary = splitValidationFooter {
                    Text(summary)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle(itemName.isEmpty ? NSLocalizedString("Receipt.Split.Title", comment: "") : itemName)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: splitMode) { _, newMode in
            seedValuesIfNeeded(for: newMode)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .cancel) {
                    dismiss()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm) {
                    let chosen = selectedParticipants
                    let filteredValues = splitValues.filter { selectedIDs.contains($0.key) }
                    onSave(chosen, splitMode, filteredValues)
                    dismiss()
                }
                .disabled(selectedIDs.isEmpty)
            }
        }
    }

    private func toggleSelection(for person: Person) {
        if selectedIDs.contains(person.id) {
            if selectedIDs.count > 1 {
                selectedIDs.remove(person.id)
            }
        } else {
            selectedIDs.insert(person.id)
            if splitValues[person.id] == nil && splitMode == .shares {
                splitValues[person.id] = 1.0
            }
        }
    }

    private func seedValuesIfNeeded(for mode: ItemSplitMode) {
        let sharers = selectedParticipants
        guard !sharers.isEmpty else { return }
        switch mode {
        case .equal:
            break
        case .shares:
            for person in sharers where splitValues[person.id] == nil {
                splitValues[person.id] = 1.0
            }
        case .percentage:
            let hasAny = sharers.contains { (splitValues[$0.id] ?? 0) > 0 }
            if !hasAny {
                let even = (100.0 / Double(sharers.count) * 10.0).rounded() / 10.0
                for person in sharers {
                    splitValues[person.id] = even
                }
            }
        case .exact:
            let hasAny = sharers.contains { (splitValues[$0.id] ?? 0) > 0 }
            if !hasAny {
                let places = currencyDecimalPlaces(for: currencyCode)
                let split = Money.split(Money.minorUnits(itemPrice, places: places), into: sharers.count)
                for (person, minor) in zip(sharers, split) {
                    splitValues[person.id] = Money.amount(minor, places: places)
                }
            }
        }
    }

    private func valueBinding(for personID: String) -> Binding<Double> {
        Binding(
            get: { splitValues[personID] ?? (splitMode == .shares ? 1.0 : 0.0) },
            set: { splitValues[personID] = max(0.0, $0) }
        )
    }

    private var valuePlaceholder: LocalizedStringKey {
        switch splitMode {
        case .equal: ""
        case .shares: "1"
        case .percentage: "0"
        case .exact: "0"
        }
    }

    private var unitSuffix: String? {
        switch splitMode {
        case .equal, .exact: nil
        case .shares: "×"
        case .percentage: "%"
        }
    }

    private var valueFormatStyle: FloatingPointFormatStyle<Double> {
        switch splitMode {
        case .equal, .shares: .number.precision(.fractionLength(0...2))
        case .percentage: .number.precision(.fractionLength(0...1))
        case .exact: priceFormatStyle(currencyCode: currencyCode)
        }
    }

    private var splitValidationFooter: String? {
        let sharers = selectedParticipants
        switch splitMode {
        case .equal:
            return nil
        case .shares:
            let totalShares = sharers.reduce(0.0) { $0 + (splitValues[$1.id] ?? 1.0) }
            return NSLocalizedString("Receipt.Split.Footer.Shares", comment: "")
                .replacingOccurrences(of: "%1", with: totalShares.formatted(.number.precision(.fractionLength(0...2))))
        case .percentage:
            let totalPercent = sharers.reduce(0.0) { $0 + (splitValues[$1.id] ?? 0.0) }
            return NSLocalizedString("Receipt.Split.Footer.Percentage", comment: "")
                .replacingOccurrences(of: "%1", with: totalPercent.formatted(.number.precision(.fractionLength(0...1))))
        case .exact:
            let totalExact = sharers.reduce(0.0) { $0 + (splitValues[$1.id] ?? 0.0) }
            return NSLocalizedString("Receipt.Split.Footer.Exact", comment: "")
                .replacingOccurrences(of: "%1", with: format(totalExact, currencyCode: currencyCode))
                .replacingOccurrences(of: "%2", with: format(itemPrice, currencyCode: currencyCode))
        }
    }
}
