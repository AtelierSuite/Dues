import Komponents
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

struct ReceiptEditor: View {

    @Environment(\.modelContext) var modelContext
    @Environment(\.undoManager) var undoManager
    @Environment(\.dismiss) var dismiss
    @AppStorage(wrappedValue: true, "MarkSelfPaid", store: defaults) var markSelfPaid: Bool
    @State var isPersonPickerPresented: Bool = false
    @State var isSaveConfirmed: Bool = false
    @State private var isSaveErrorPresented: Bool = false
    @State private var saveErrorMessage: String = ""
    @State private var selectedReceiptPhotoItem: PhotosPickerItem?
    @State private var isReceiptImagePresented: Bool = false
    @State private var canUndo: Bool = false
    @State private var canRedo: Bool = false
    @State var draft: ReceiptDraft
    var receipt: Receipt
    var isNewReceipt: Bool = false
    let autoChargeSettings = AutoCharges.Settings.current

    init(receipt: Receipt, isNewReceipt: Bool = false) {
        self.receipt = receipt
        self.isNewReceipt = isNewReceipt
        self._draft = State(initialValue: ReceiptDraft(from: receipt))
    }

    var body: some View {
        let participants = draft.participants()
        List {
            Section {
                TextField("Receipt.Name", text: $draft.name)
                    .textInputAutocapitalization(.words)
                DatePicker("Receipt.Date", selection: $draft.transactionDate, displayedComponents: .date)
                Menu {
                    Button {
                        draft.currencyCode = nil
                    } label: {
                        HStack {
                            Text("Receipt.Currency.Default")
                            if draft.currencyCode == nil || draft.currencyCode == "" {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    Divider()
                    ForEach(currencies.sorted(), id: \.self) { code in
                        Button {
                            draft.currencyCode = code
                        } label: {
                            HStack {
                                Text(NSLocalizedString("Currency.\(code)", comment: ""))
                                if draft.currencyCode == code {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(alignment: .center, spacing: 8.0) {
                        Text("Receipt.Currency")
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Group {
                            if let code = draft.currencyCode, !code.isEmpty {
                                Text(NSLocalizedString("Currency.\(code)", comment: ""))
                            } else {
                                Text("Receipt.Currency.Default")
                            }
                        }
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.footnote.weight(.medium))
                            .foregroundColor(.secondary)
                    }
                    .tint(.primary)
                }
            }
            Section {
                Button {
                    isPersonPickerPresented = true
                } label: {
                    HStack {
                        Text("Receipt.Participants")
                            .bold()
                            .tint(.primary)
                        Spacer()
                        Text(NSLocalizedString("Receipt.Participants.Label", comment: "")
                            .replacingOccurrences(of: "%1", with: String(participants.count)))
                        .lineLimit(1)
                        .truncationMode(.head)
                    }
                }
                .sheet(isPresented: $isPersonPickerPresented) {
                    NavigationStack {
                        PeoplePicker(title: "Receipt.Participants", selection: $draft.peopleWhoParticipated)
                            .navigationBarTitleDisplayMode(.inline)
                    }
                    .presentationDetents([.medium])
                }
                Picker(selection: $draft.personWhoPaid) {
                    Text("Shared.NoSelection")
                        .tag(nil as Person?)
                    ForEach(participants) { person in
                        PersonRow(person: person)
                            .tag(person as Person?)
                    }
                } label: {
                    Text("Receipt.Payer")
                        .bold()
                }
                .pickerStyle(.navigationLink)
            } footer: {
                Text("Receipt.Participants.Description")
                    .font(.subheadline)
            }
            Section {
                ForEach($draft.receiptItems) { $item in
                    ReceiptItemAssignableRow(item: $item,
                                             peopleWhoParticipated: participants,
                                             placeholderText: "Receipt.ProductName",
                                             currencyCode: draft.currencyCode)
                }
                .onDelete { indexSet in
                    draft.receiptItems.remove(atOffsets: indexSet)
                }
            } header: {
                HStack(alignment: .center, spacing: 4.0) {
                    ListSectionHeader(text: "Receipt.PurchasedItems")
                        .font(.body)
                    Spacer()
                    Button {
                        draft.receiptItems.append(
                            ReceiptDraft.Item(id: UUID().uuidString, name: "", price: 0.0,
                                              amount: 1, person: nil, dateAdded: Date.now))
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                }
            }
            Section {
                ForEach($draft.discountItems) { $item in
                    ReceiptItemEditableRow(item: $item,
                                           placeholderText: "Receipt.ItemName",
                                           currencyCode: draft.currencyCode)
                }
                .onDelete { indexSet in
                    draft.discountItems.remove(atOffsets: indexSet)
                }
            } header: {
                HStack(alignment: .center, spacing: 4.0) {
                    ListSectionHeader(text: "Receipt.Discounts")
                        .font(.body)
                    Spacer()
                    Button {
                        draft.discountItems.append(
                            ReceiptDraft.Adjustment(id: UUID().uuidString, name: "", price: 0.0,
                                                    dateAdded: Date.now))
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                }
            }
            if draft.taxItems.isEmpty && autoChargeSettings.taxRateCountry != "" {
                Section {
                    Text("Receipt.Tax.AutomaticallyCalculatedHint")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .listRowBackground(Color.clear)
                } header: {
                    HStack(alignment: .center, spacing: 4.0) {
                        ListSectionHeader(text: "Receipt.Taxes")
                            .font(.body)
                        Spacer()
                        tipMenu
                    }
                }
            } else {
                Section {
                    ForEach($draft.taxItems) { $item in
                        ReceiptItemEditableRow(item: $item,
                                               placeholderText: "Receipt.ItemName",
                                               currencyCode: draft.currencyCode)
                    }
                    .onDelete { indexSet in
                        draft.taxItems.remove(atOffsets: indexSet)
                    }
                } header: {
                    HStack(alignment: .center, spacing: 4.0) {
                        ListSectionHeader(text: "Receipt.Taxes")
                            .font(.body)
                        Spacer()
                        tipMenu
                        Button {
                            draft.taxItems.append(
                                ReceiptDraft.Adjustment(id: UUID().uuidString, name: "", price: 0.0,
                                                        dateAdded: Date.now))
                        } label: {
                            Image(systemName: "plus.circle")
                        }
                    }
                } footer: {
                    if draftHasManualTax && autoChargeSettings.isConfigured {
                        Text("Receipt.Tax.ManualOverridesAutoHint")
                            .font(.subheadline)
                    } else if autoChargeSettings.taxRateCountry != "" &&
                                draft.taxItems.allSatisfy({ Gratuity.isTip(id: $0.id) }) {
                        // Only a tip so far: the automatic tax is still added on save.
                        Text("Receipt.Tax.AutomaticallyCalculatedHint")
                            .font(.subheadline)
                    }
                }
            }
            Section {
                TextField("Receipt.Notes.Placeholder", text: $draft.notes, axis: .vertical)
                    .lineLimit(3...6)
            } header: {
                ListSectionHeader(text: "Receipt.Notes")
                    .font(.body)
            }
            Section {
                if let imageData = draft.receiptImageData, let uiImage = UIImage(data: imageData) {
                    Button {
                        isReceiptImagePresented = true
                    } label: {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 180.0)
                            .clipShape(RoundedRectangle(cornerRadius: 10.0))
                    }
                    .buttonStyle(.plain)
                    PhotosPicker(selection: $selectedReceiptPhotoItem, matching: .images) {
                        Label("Receipt.Photo.Replace", systemImage: "photo")
                    }
                    Button(role: .destructive) {
                        draft.receiptImageData = nil
                    } label: {
                        Label("Receipt.Photo.Remove", systemImage: "trash")
                    }
                } else {
                    PhotosPicker(selection: $selectedReceiptPhotoItem, matching: .images) {
                        Label("Receipt.Photo.Attach", systemImage: "photo.badge.plus")
                    }
                }
            } header: {
                ListSectionHeader(text: "Receipt.Photo")
                    .font(.body)
            }
        }
        .navigationTitle(draft.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                cancelButton
            }
            ToolbarSpacer(.fixed, placement: .topBarLeading)
            ToolbarItemGroup(placement: .topBarLeading) {
                Button {
                    undoManager?.undo()
                    refreshUndoState()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .disabled(!canUndo)
                Button {
                    undoManager?.redo()
                    refreshUndoState()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                }
                .disabled(!canRedo)
            }
            ToolbarItem(placement: .confirmationAction) {
                saveButton
            }
        }
        .sensoryFeedback(.success, trigger: isSaveConfirmed)
        .interactiveDismissDisabled()
        .alert("Alert.SaveFailed.Title", isPresented: $isSaveErrorPresented) {
            Button("Shared.OK", role: .cancel) { }
        } message: {
            Text(saveErrorMessage.isEmpty ?
                 NSLocalizedString("Alert.SaveFailed.Message", comment: "") : saveErrorMessage)
        }
        .onChange(of: draft.name) { oldValue, newValue in
            registerUndo(\.name, from: oldValue, to: newValue)
        }
        .onChange(of: draft.transactionDate) { oldValue, newValue in
            registerUndo(\.transactionDate, from: oldValue, to: newValue)
        }
        .onChange(of: draft.notes) { oldValue, newValue in
            registerUndo(\.notes, from: oldValue, to: newValue)
        }
        .onChange(of: draft.currencyCode) { oldValue, newValue in
            registerUndo(\.currencyCode, from: oldValue, to: newValue)
        }
        .onChange(of: selectedReceiptPhotoItem) { _, item in
            guard let item else { return }
            selectedReceiptPhotoItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data),
                   let compressed = Receipt.compressScannedImages([image]) {
                    await MainActor.run {
                        draft.receiptImageData = compressed
                    }
                }
            }
        }
        .sheet(isPresented: $isReceiptImagePresented) {
            if let imageData = draft.receiptImageData, let uiImage = UIImage(data: imageData) {
                ReceiptImageViewer(image: uiImage, title: draft.name)
            }
        }
        .onChange(of: draft.personWhoPaid) { oldValue, newValue in
            registerUndo(\.personWhoPaid, from: oldValue, to: newValue)
        }
        .onChange(of: draft.peopleWhoParticipated) { oldValue, newValue in
            registerUndo(\.peopleWhoParticipated, from: oldValue, to: newValue)
            if !draft.isApplyingUndoRedo {
                draft.removeNonParticipants()
            }
        }
        .onChange(of: draft.receiptItems) { oldValue, newValue in
            registerUndo(\.receiptItems, from: oldValue, to: newValue)
        }
        .onChange(of: draft.discountItems) { oldValue, newValue in
            registerUndo(\.discountItems, from: oldValue, to: newValue)
        }
        .onChange(of: draft.taxItems) { oldValue, newValue in
            registerUndo(\.taxItems, from: oldValue, to: newValue)
        }
    }

    var tipMenu: some View {
        ReceiptTipMenu(taxItems: $draft.taxItems,
                       subtotal: draft.sumOfItems() - draft.sumOfDiscounts(),
                       totalBeforeTip: totalBeforeTip,
                       receiptCurrencyCode: draft.currencyCode)
    }

    /// What the receipt will total once saved, before any tip: items less discounts plus
    /// the user's own tax lines, or else the automatic charges `saveEditing()` will add.
    var totalBeforeTip: Double {
        let manualTax = draft.taxItems
            .filter { AutoCharges.isManual(taxItemID: $0.id) }
            .reduce(0.0) { $0 + $1.price }
        var total = draft.sumOfItems() - draft.sumOfDiscounts() + manualTax
        if !draftHasManualTax {
            let autoCharges = AutoCharges(settings: autoChargeSettings, sumOfItems: draft.sumOfItems(),
                                          hasManualTax: false)
            total += (autoCharges.serviceCharge ?? 0.0) + (autoCharges.tax ?? 0.0)
        }
        return total
    }

    /// Registers an undo that restores `keyPath` to `oldValue`, unless the change
    /// itself came from an undo/redo (which would corrupt the undo stack).
    func registerUndo<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<ReceiptDraft, T>,
                                    from oldValue: T, to newValue: T) {
        if oldValue != newValue, !draft.isApplyingUndoRedo {
            draft.registerUndo(keyPath, restoring: oldValue, in: undoManager)
        }
        refreshUndoState()
    }

    // UndoManager isn't observable, so its state is copied for the toolbar buttons.
    func refreshUndoState() {
        canUndo = undoManager?.canUndo ?? false
        canRedo = undoManager?.canRedo ?? false
    }

    var cancelButton: some View {
        Button(role: .cancel) {
            cancelEditing()
        }
    }

    var saveButton: some View {
        Button(role: .confirm) {
            saveEditing()
        }
    }

    func cancelEditing() {
        if isNewReceipt {
            modelContext.delete(receipt)
            try? modelContext.save()
        } else {
            // Discard unsaved edits from a failed save attempt.
            modelContext.rollback()
        }
        dismiss()
    }

    func saveEditing() {
        // Re-insert if a previous failed save rolled the context back.
        if isNewReceipt && receipt.modelContext == nil {
            modelContext.insert(receipt)
        }
        let payerChanged = receipt.personWhoPaid?.id != draft.personWhoPaid?.id
        if markSelfPaid && payerChanged {
            receipt.clearLenderItemsPaid()
        }
        receipt.name = draft.name
        receipt.transactionDate = draft.transactionDate
        receipt.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        receipt.currencyCode = draft.currencyCode
        receipt.receiptImageData = draft.receiptImageData
        receipt.personWhoPaid = draft.personWhoPaid
        receipt.peopleWhoParticipated = draft.peopleWhoParticipated

        let existingItems = receipt.items(sorted: false)
        let draftItemIDs = Set(draft.receiptItems.map { $0.id })
        for existingItem in existingItems where !draftItemIDs.contains(existingItem.id) {
            receipt.receiptItems?.removeAll { $0.id == existingItem.id }
            modelContext.delete(existingItem)
        }
        let allParticipants = receipt.participants()
        let allParticipantIDs = Set(allParticipants.map { $0.id })
        for draftItem in draft.receiptItems {
            let targetItem: ReceiptItem
            if let existingItem = existingItems.first(where: { $0.id == draftItem.id }) {
                existingItem.name = draftItem.name
                existingItem.price = draftItem.price
                existingItem.amount = max(draftItem.amount, 1)
                if existingItem.person?.id != draftItem.person?.id {
                    receipt.reassign(existingItem, to: draftItem.person, markSelfPaid: markSelfPaid)
                }
                targetItem = existingItem
            } else {
                let newItem = ReceiptItem(name: draftItem.name, price: draftItem.price,
                                          amount: max(draftItem.amount, 1))
                newItem.id = draftItem.id
                newItem.person = draftItem.person
                receipt.addReceiptItems(from: [newItem])
                targetItem = newItem
            }
            if draftItem.person == nil {
                let validSharers = draftItem.sharedWith.filter { allParticipantIDs.contains($0.id) }
                if validSharers.isEmpty || Set(validSharers.map { $0.id }) == allParticipantIDs {
                    targetItem.sharedWith = []
                } else {
                    targetItem.sharedWith = validSharers
                }
                targetItem.splitMode = draftItem.splitMode == .equal ? "" : draftItem.splitMode.rawValue
                targetItem.splitValues = draftItem.splitMode == .equal ? [:] : draftItem.splitValues
            } else {
                targetItem.sharedWith = []
                targetItem.splitMode = ""
                targetItem.splitValuesJSON = ""
            }
        }

        var existingDiscounts: [String: DiscountItem] = [:]
        for existingDiscount in receipt.discountItems(sorted: false) {
            if existingDiscounts[existingDiscount.id] == nil {
                existingDiscounts[existingDiscount.id] = existingDiscount
            } else {
                // A legacy duplicate ID (see ReceiptDraft); its draft row is re-added below.
                receipt.discountItems?.removeAll { $0 === existingDiscount }
                modelContext.delete(existingDiscount)
            }
        }
        let draftDiscountIDs = Set(draft.discountItems.map { $0.id })
        for (id, existingDiscount) in existingDiscounts where !draftDiscountIDs.contains(id) {
            receipt.discountItems?.removeAll { $0 === existingDiscount }
            modelContext.delete(existingDiscount)
        }
        for draftDiscount in draft.discountItems {
            if let existingDiscount = existingDiscounts[draftDiscount.id] {
                existingDiscount.name = draftDiscount.name
                existingDiscount.price = draftDiscount.price
            } else {
                let newDiscount = DiscountItem(name: draftDiscount.name, price: draftDiscount.price)
                newDiscount.id = draftDiscount.id
                newDiscount.dateAdded = draftDiscount.dateAdded
                receipt.addDiscountItems(from: [newDiscount])
            }
        }

        let existingTaxes = receipt.taxItems(sorted: false)
        let draftTaxIDs = Set(draft.taxItems.map { $0.id })
        for existingTax in existingTaxes where !draftTaxIDs.contains(existingTax.id) {
            receipt.taxItems?.removeAll { $0.id == existingTax.id }
            modelContext.delete(existingTax)
        }
        for draftTax in draft.taxItems {
            if let existingTax = existingTaxes.first(where: { $0.id == draftTax.id }) {
                existingTax.name = draftTax.name
                existingTax.price = draftTax.price
            } else {
                let newTax = TaxItem(name: draftTax.name, price: draftTax.price)
                newTax.id = draftTax.id
                receipt.addTaxItems(from: [newTax])
            }
        }

        // Honor the MarkSelfPaid setting on first creation or whenever the payer
        // changes, but skip it when the payer is unchanged so manual paid/unpaid
        // toggles made on an existing receipt are never silently overwritten.
        if markSelfPaid && (isNewReceipt || payerChanged) {
            receipt.setLenderItemsPaid()
        }
        let currentParticipants = receipt.participants()
        for item in receipt.receiptItems ?? [] where item.person == nil {
            let sharerIDs = Set(item.sharers(from: currentParticipants).map { $0.id })
            item.peopleWhoPaid?.removeAll { !sharerIDs.contains($0.id) }
            item.refreshSharedPaidState(participantIDs: sharerIDs)
        }
        receipt.applyAutoCharges(autoChargeSettings, in: modelContext)
        do {
            try modelContext.save()
        } catch {
            // Discard the unsaved mutations so autosave can't persist abandoned changes.
            saveErrorMessage = error.localizedDescription
            modelContext.rollback()
            isSaveErrorPresented = true
            return
        }
        isSaveConfirmed = true
        DuesApp.reloadWidget()
        dismiss()
    }

    /// The draft carries at least one user-supplied (non-auto, non-tip) tax/charge line.
    /// When true, `saveEditing()` suppresses the automatic tax and service charge to
    /// avoid double-charging — surfaced to the user via a section footer.
    var draftHasManualTax: Bool {
        draft.taxItems.contains { AutoCharges.isManual(taxItemID: $0.id) }
    }
}
