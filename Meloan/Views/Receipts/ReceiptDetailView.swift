import ConfettiSwiftUI
import SwiftUI

struct ReceiptDetailView: View {

    @Environment(\.modelContext) var modelContext
    @AppStorage(wrappedValue: true, "MarkSelfPaid", store: defaults) var markSelfPaid: Bool
    // Observed so shares re-render when the rounding setting changes.
    @AppStorage(wrappedValue: 0, "ShareRounding", store: defaults) var shareRounding: Int
    @State var receipt: Receipt
    @State var confettiCounter: Int = 0
    @State var isSharing: Bool = false
    @State var isReceiptImagePresented: Bool = false
    @State var itemForSplitEditor: ReceiptItem?

    var body: some View {
        List {
            receiptDetails()
        }
        .task {
            if ScreenshotScreen.current == .pdf {
                // Presented once the push has finished animating in.
                try? await Task.sleep(for: .seconds(1))
                isSharing = true
            }
            #if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
            if ScreenshotScreen.current == .receipt, UserDefaults.standard.bool(forKey: "ScreenshotSplit") {
                itemForSplitEditor = receipt.items().first
            }
            #endif
        }
        .confettiCannon(counter: $confettiCounter, num: 60, rainHeight: 1000.0, radius: 500.0)
        .sheet(isPresented: $isSharing, content: {
            PDFExporterView(receipt: receipt)
                .presentationDragIndicator(.visible)
        })
        .sheet(isPresented: $isReceiptImagePresented) {
            if let imageData = receipt.receiptImageData, let uiImage = UIImage(data: imageData) {
                ReceiptImageViewer(image: uiImage, title: receipt.name)
            }
        }
        .sheet(item: $itemForSplitEditor) { item in
            NavigationStack {
                ReceiptItemSplitEditor(
                    itemName: item.name,
                    itemPrice: item.price,
                    participants: receipt.participants(),
                    currencyCode: receipt.currencyCode,
                    initialSharedWith: item.sharedWith ?? [],
                    initialSplitMode: item.effectiveSplitMode,
                    initialSplitValues: item.splitValues
                ) { chosen, mode, values in
                    if chosen.count == 1 && mode == .equal {
                        receipt.reassign(item, to: chosen[0], markSelfPaid: markSelfPaid)
                    } else {
                        receipt.updateCustomSplit(for: item, sharedWith: chosen, splitMode: mode,
                                                  splitValues: values, markSelfPaid: markSelfPaid)
                    }
                    try? modelContext.save()
                    afterSettlementChange()
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        isSharing = true
                    } label: {
                        Label("Receipt.ExportPDF", systemImage: "doc.richtext")
                    }
                    ShareLink(item: ReceiptImageExport(name: receipt.name, render: createImageToShare),
                              preview: SharePreview(receipt.name, image: Image("PDF.Watermark"))) {
                        Label("Receipt.ExportImage", systemImage: "photo")
                    }
                    .disabled(!ReceiptExportView.fitsInImage(receipt))
                    ShareLink(item: receipt.shareText()) {
                        Label("Receipt.ExportText", systemImage: "text.alignleft")
                    }
                } label: {
                    Label("Shared.Share", systemImage: "square.and.arrow.up")
                }
            }
        }
        .navigationTitle(receipt.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    func receiptDetails() -> some View {
        let items = receipt.items()
        let discountItems = receipt.discountItems()
        let taxItems = receipt.taxItems()
        let participants = receipt.participants()
        let totals = receipt.totals()
        Section {
            if let personWhoPaid = receipt.personWhoPaid {
                NavigationLink(value: ViewPath.personDetail(person: personWhoPaid)) {
                    HStack(alignment: .center, spacing: 16.0) {
                        Label("Receipt.Payer", systemImage: "creditcard")
                        Spacer()
                        PersonRow(person: personWhoPaid)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            HStack(alignment: .center, spacing: 16.0) {
                Label("Receipt.Date", systemImage: "calendar")
                Spacer()
                Text(receipt.effectiveDate.formatted(date: .abbreviated, time: .omitted))
                    .foregroundStyle(.secondary)
            }
            if let code = receipt.currencyCode, !code.isEmpty {
                HStack(alignment: .center, spacing: 16.0) {
                    Label("Receipt.Currency", systemImage: "banknote")
                    Spacer()
                    Text(NSLocalizedString("Currency.\(code)", comment: ""))
                        .foregroundStyle(.secondary)
                }
            }
            if !receipt.notes.isEmpty {
                VStack(alignment: .leading, spacing: 6.0) {
                    Label("Receipt.Notes", systemImage: "note.text")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(receipt.notes)
                        .font(.body)
                }
            }
        }
        if let imageData = receipt.receiptImageData, let uiImage = UIImage(data: imageData) {
            Section {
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
                .accessibilityLabel(Text("Receipt.Photo.View"))
            } header: {
                Text("Receipt.Photo")
            }
        }
        Section {
            ForEach(participants.filter { $0.id != receipt.personWhoPaid?.id }) { person in
                NavigationLink(value: ViewPath.personDetail(person: person)) {
                    HStack(alignment: .center, spacing: 16.0) {
                        PersonRow(person: person)
                        if let owed = receipt.personWhoPaid.map({ receipt.roundedSumOwed(to: $0, for: person) }),
                           owed > 0 {
                            Spacer()
                            Text(format(owed, currencyCode: receipt.currencyCode))
                                .font(.subheadline).monospaced().foregroundStyle(.secondary)
                        }
                    }
                }
            }
            RoundingRow(difference: receipt.roundingDifference(), currencyCode: receipt.currencyCode)
        } header: {
            Text("Receipt.Participants")
        }
        if !items.isEmpty {
            Section {
                ForEach(items) { item in
                    HStack(alignment: .center, spacing: 16.0) {
                        Menu {
                            Button {
                                reassign(item, to: nil)
                            } label: {
                                Image("Profile.Shared.Circle")
                                Text("Shared.Shared")
                            }
                            if participants.count >= 2 {
                                Button {
                                    itemForSplitEditor = item
                                } label: {
                                    Label("Receipt.Split.Customize", systemImage: "slider.horizontal.3")
                                }
                            }
                            Divider()
                            ForEach(participants) { person in
                                Button {
                                    reassign(item, to: person)
                                } label: {
                                    PersonRow(person: person)
                                }
                            }
                        } label: {
                            PersonAvatar(person: item.person, size: 32.0)
                        }
                        settlementControl(for: item, participants: participants)
                    }
                }
            } header: {
                Text("Receipt.PurchasedItems")
                    .popoverTip(ReceiptMarkPaidTip())
            } footer: {
                HStack(alignment: .center, spacing: 4.0) {
                    Text("Receipt.Total")
                        .font(.body)
                    Spacer()
                    Text(format(totals.items, currencyCode: receipt.currencyCode))
                        .font(.subheadline)
                        .monospaced()
                }
                .bold()
                .foregroundStyle(.primary)
            }
        }
        if !discountItems.isEmpty {
            Section {
                ForEach(discountItems) { item in
                    ReceiptItemRow(name: item.name, price: item.price, currencyCode: receipt.currencyCode)
                }
            } header: {
                Text("Receipt.Discounts")
            }
        }
        if !taxItems.isEmpty {
            Section {
                ForEach(taxItems) { item in
                    ReceiptItemRow(name: item.name, price: item.price, currencyCode: receipt.currencyCode)
                }
            } header: {
                Text("Receipt.Taxes")
            } footer: {
                HStack(alignment: .center, spacing: 4.0) {
                    Text("Receipt.Tax.Detail")
                        .font(.body)
                    Spacer()
                    Text(totals.taxRate, format: .percent.precision(.fractionLength(0...2)))
                        .font(.subheadline)
                        .monospaced()
                }
                .bold()
                .foregroundStyle(.primary)
            }
        }
    }

    @ViewBuilder
    func settlementControl(for item: ReceiptItem, participants: [Person]) -> some View {
        let sharers = item.sharers(from: participants)
        let sharerIDs = Set(sharers.map { $0.id })
        if item.person != nil {
            Button {
                receipt.toggleSettled(item)
                afterSettlementChange()
            } label: {
                settlementRowLabel(for: item, sharerIDs: sharerIDs)
            }
            .accessibilityHint(Text("Receipt.Item.Settle.Hint"))
        } else {
            Menu {
                Section {
                    ForEach(sharers) { person in
                        Button {
                            receipt.toggleSettled(item, for: person)
                            afterSettlementChange()
                        } label: {
                            Label {
                                Text(verbatim: person.name)
                            } icon: {
                                Image(systemName: item.personHasPaid(person) ?
                                      "checkmark.circle.fill" : "circle")
                            }
                        }
                    }
                } header: {
                    Text("Receipt.Item.Settle.WhoPaid")
                }
                Divider()
                Button {
                    receipt.toggleSettled(item)
                    afterSettlementChange()
                } label: {
                    if item.paid {
                        Label("Receipt.Item.Settle.ClearAll", systemImage: "arrow.uturn.backward")
                    } else {
                        Label("Receipt.Item.Settle.MarkAllPaid", systemImage: "checkmark.circle")
                    }
                }
            } label: {
                settlementRowLabel(for: item, sharerIDs: sharerIDs)
            }
        }
    }

    @ViewBuilder
    func settlementRowLabel(for item: ReceiptItem, sharerIDs: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 2.0) {
            HStack(alignment: .center, spacing: 8.0) {
                ReceiptItemRow(name: item.name, price: item.price,
                               quantity: item.effectiveQuantity, currencyCode: receipt.currencyCode)
                    .strikethrough(item.paid)
                    .multilineTextAlignment(.leading)
                if item.person == nil {
                    let paidCount = sharedPaidCount(for: item, participantIDs: sharerIDs)
                    let total = sharerIDs.count
                    if paidCount > 0 && !item.paid {
                        Text(verbatim: "\(paidCount)/\(total)")
                            .font(.caption2)
                            .monospaced()
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(Text(settledCountAccessibility(paid: paidCount, total: total)))
                    }
                }
            }
            if item.hasCustomSplit {
                Text(item.sharerSummary(in: receipt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    func sharedPaidCount(for item: ReceiptItem, participantIDs: Set<String>) -> Int {
        let paidIDs = Set((item.peopleWhoPaid ?? []).map { $0.id })
        return participantIDs.intersection(paidIDs).count
    }

    func settledCountAccessibility(paid: Int, total: Int) -> String {
        NSLocalizedString("Receipt.Item.SettledCount", comment: "")
            .replacingOccurrences(of: "%1", with: String(paid))
            .replacingOccurrences(of: "%2", with: String(total))
    }

    func reassign(_ item: ReceiptItem, to person: Person?) {
        receipt.reassign(item, to: person, markSelfPaid: markSelfPaid)
        try? modelContext.save()
        afterSettlementChange()
    }

    func afterSettlementChange() {
        DuesApp.reloadWidget()
        if receipt.isPaid() {
            confettiCounter += 1
        }
    }

    @MainActor
    func createImageToShare() -> Data? {
        ReceiptExportView.renderPNG(of: receipt)
    }
}
