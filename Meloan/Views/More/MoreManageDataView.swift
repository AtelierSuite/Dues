import CloudKit
import CloudKitSyncMonitor
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct MoreManageDataView: View {

    @Environment(\.modelContext) var modelContext
    @EnvironmentObject var navigationManager: NavigationManager
    @EnvironmentObject var containerManager: ModelContainerManager
    @EnvironmentObject var toastManager: ToastManager
    @ObservedObject var syncMonitor = SyncMonitor.shared
    @AppStorage(wrappedValue: true, "EnableCloudSync", store: defaults) var enableCloudSync: Bool
    @AppStorage(wrappedValue: false, "SampleDataCreated", store: defaults) var sampleDataCreated: Bool

    @State private var exportDocument = ExportFileDocument()
    @State private var exportContentType: UTType = .json
    @State private var exportFilename: String = ""
    @State private var isExporterPresented: Bool = false
    @State private var isImporterPresented: Bool = false
    @State private var pendingImportData: Data?
    @State private var isImportModeDialogPresented: Bool = false
    @State private var isDeleteConfirming: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                if enableCloudSync {
                    VStack(alignment: .center, spacing: 16.0) {
                        Group {
                            if syncMonitor.syncStateSummary.isBroken {
                                Image(systemName: "xmark.icloud.fill")
                                    .resizable()
                                    .foregroundStyle(.red)
                            } else if syncMonitor.syncStateSummary.inProgress {
                                Image(systemName: "arrow.triangle.2.circlepath.icloud.fill")
                                    .resizable()
                                    .foregroundStyle(.primary)
                            } else {
                                switch syncMonitor.syncStateSummary {
                                case .notStarted, .succeeded:
                                    Image(systemName: "checkmark.icloud.fill")
                                        .resizable()
                                        .foregroundStyle(.green)
                                case .noNetwork:
                                    Image(systemName: "bolt.horizontal.icloud.fill")
                                        .resizable()
                                        .foregroundStyle(.orange)
                                default:
                                    Image(systemName: "exclamationmark.icloud.fill")
                                        .resizable()
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                        .symbolRenderingMode(.multicolor)
                        .scaledToFit()
                        .frame(width: 64.0, height: 64.0)
                        Group {
                            if syncMonitor.syncStateSummary.isBroken {
                                Text("More.Data.Sync.State.Error")
                            } else if syncMonitor.syncStateSummary.inProgress {
                                Text("More.Data.Sync.State.InProgress")
                            } else {
                                switch syncMonitor.syncStateSummary {
                                case .notStarted, .succeeded:
                                    Text("More.Data.Sync.State.Synced")
                                case .noNetwork:
                                    Text("More.Data.Sync.State.NoNetwork")
                                default:
                                    Text("More.Data.Sync.State.NotSyncing")
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding()
                    .alignmentGuide(.listRowSeparatorLeading, computeValue: { _ in
                        0
                    })
                } else {
                    VStack(alignment: .center, spacing: 16.0) {
                        Image(systemName: "icloud.slash.fill")
                            .resizable()
                            .symbolRenderingMode(.multicolor)
                            .scaledToFit()
                            .frame(width: 64.0, height: 64.0)
                            .foregroundStyle(.secondary)
                        Text("More.Data.Sync.State.Disabled")
                            .frame(maxWidth: .infinity)
                    }
                    .padding()
                    .alignmentGuide(.listRowSeparatorLeading, computeValue: { _ in
                        0
                    })
                }
                Toggle("More.Data.Sync", isOn: $enableCloudSync)
            } header: {
                Text("More.Data.Sync")
            } footer: {
                Text("More.Data.Sync.Description")
                    .font(.body)
            }

            Section {
                Button {
                    prepareExport(asCSV: false)
                } label: {
                    Label("More.Data.Export.JSON", systemImage: "square.and.arrow.up")
                }
                Button {
                    prepareExport(asCSV: true)
                } label: {
                    Label("More.Data.Export.CSV", systemImage: "tablecells")
                }
                Button {
                    isImporterPresented = true
                } label: {
                    Label("More.Data.Import.JSON", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("More.Data.Backup")
            } footer: {
                Text("More.Data.Backup.Description")
                    .font(.subheadline)
            }

            if !sampleDataCreated {
                Section {
                    Button {
                        createSampleData()
                    } label: {
                        Text("More.Data.SampleData.Create")
                    }
                } header: {
                    Text("More.Data.SampleData")
                } footer: {
                    Text("More.Data.SampleData.Description")
                        .font(.body)
                }
            }

            Section {
                Button(role: .destructive) {
                    isDeleteConfirming = true
                } label: {
                    Label("More.Data.DeleteAll", systemImage: "trash")
                        .foregroundStyle(.red)
                }
            }
        }
        .onChange(of: enableCloudSync) { _, _ in
            try? modelContext.save()
            navigationManager.popAll()
            containerManager.reload()
            navigationManager.push(.moreData, for: .more)
            DuesApp.reloadWidget()
        }
        .fileExporter(
            isPresented: $isExporterPresented,
            document: exportDocument,
            contentType: exportContentType,
            defaultFilename: exportFilename
        ) { result in
            if case .failure(let error) = result {
                errorMessage = error.localizedDescription
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.json]
        ) { result in
            switch result {
            case .success(let url):
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    pendingImportData = try Data(contentsOf: url)
                    isImportModeDialogPresented = true
                } catch {
                    errorMessage = error.localizedDescription
                }
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
        .confirmationDialog("More.Data.Import.Mode.Title",
                            isPresented: $isImportModeDialogPresented,
                            titleVisibility: .visible) {
            Button("More.Data.Import.Merge") {
                performImport(replaceExisting: false)
            }
            Button("More.Data.Import.Replace", role: .destructive) {
                performImport(replaceExisting: true)
            }
            Button(role: .cancel) {
                pendingImportData = nil
            }
        } message: {
            Text("More.Data.Import.Mode.Message")
        }
        .alert("Alert.DeleteAll.Title", isPresented: $isDeleteConfirming) {
            Button(role: .destructive) {
                DataBackupService.deleteAllData(in: modelContext)
                sampleDataCreated = false
                DuesApp.reloadWidget()
                navigationManager.popAll()
                navigationManager.push(.moreData, for: .more)
            } label: {
                Text("Shared.Yes")
            }
            Button(role: .cancel) { }
        } message: {
            Text("Alert.DeleteAll.Text")
        }
        .alert("More.Data.Backup.Error.Title",
               isPresented: Binding(get: { errorMessage != nil },
                                    set: { if !$0 { errorMessage = nil } })) {
            Button("Shared.OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .navigationTitle("ViewTitle.Data")
    }

    private func prepareExport(asCSV: Bool) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let dateStamp = formatter.string(from: .now)
        do {
            if asCSV {
                let data = try DataBackupService.exportCSV(from: modelContext)
                exportDocument = ExportFileDocument(data: data)
                exportContentType = .commaSeparatedText
                exportFilename = "Dues-Export-\(dateStamp)"
            } else {
                let data = try DataBackupService.exportJSON(from: modelContext)
                exportDocument = ExportFileDocument(data: data)
                exportContentType = .json
                exportFilename = "Dues-Backup-\(dateStamp)"
            }
            isExporterPresented = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func performImport(replaceExisting: Bool) {
        guard let data = pendingImportData else { return }
        pendingImportData = nil
        do {
            let summary = try DataBackupService.importJSON(data, into: modelContext,
                                                           replaceExisting: replaceExisting)
            DuesApp.reloadWidget()
            let msg = NSLocalizedString("More.Data.Import.Success", comment: "")
                .replacingOccurrences(of: "%1", with: String(summary.receiptsCount))
            toastManager.show(message: msg)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createSampleData() {
        let person1 = Person(name: NSLocalizedString("SampleData.Akagi", comment: ""),
                             photo: UIImage(named: "Akagi")!.pngData())
        let person2 = Person(name: NSLocalizedString("SampleData.Muramoto", comment: ""),
                             photo: UIImage(named: "Muramoto")!.pngData())
        let person3 = Person(name: NSLocalizedString("SampleData.Kuroko", comment: ""),
                             photo: UIImage(named: "Kuroko")!.pngData())
        let receiptItem1 = ReceiptItem(name: NSLocalizedString("SampleData.Item1", comment: ""),
                                       price: 42.00, amount: 1)
        let receiptItem2 = ReceiptItem(name: NSLocalizedString("SampleData.Item2", comment: ""),
                                       price: 12.00, amount: 1)
        let receiptItem3 = ReceiptItem(name: NSLocalizedString("SampleData.Item3", comment: ""),
                                       price: 11.00, amount: 1)
        let receiptItem4 = ReceiptItem(name: NSLocalizedString("SampleData.Item4", comment: ""),
                                       price: 16.00, amount: 1)
        let receiptItem5 = ReceiptItem(name: NSLocalizedString("SampleData.Item5", comment: ""),
                                       price: 1.00, amount: 3)
        let discountItem = DiscountItem(name: NSLocalizedString("SampleData.Discount", comment: ""),
                                        price: 6.00)
        let taxItem1 = TaxItem(name: NSLocalizedString("SampleData.TaxItem1", comment: ""),
                               price: 8.10)
        let taxItem2 = TaxItem(name: NSLocalizedString("SampleData.TaxItem2", comment: ""),
                               price: 6.48)
        let receipt = Receipt(name: NSLocalizedString("SampleData.ReceiptName", comment: ""))
        person1.id = "SAMPLE-PERSON-1"
        person2.id = "SAMPLE-PERSON-2"
        person3.id = "SAMPLE-PERSON-3"
        modelContext.insert(person1)
        modelContext.insert(person2)
        modelContext.insert(person3)
        receiptItem2.setPurchaser(to: person1)
        receiptItem3.setPurchaser(to: person2)
        receiptItem4.setPurchaser(to: person3)
        receipt.id = "SAMPLE-RECEIPT"
        receipt.addReceiptItems(from: [receiptItem1, receiptItem2, receiptItem3,
                                       receiptItem4, receiptItem5])
        receipt.addDiscountItems(from: [discountItem])
        receipt.addTaxItems(from: [taxItem1, taxItem2])
        receipt.setPersonWhoPaid(to: person1)
        receipt.addPeopleWhoParticipated(from: [person1, person2, person3])
        modelContext.insert(receipt)
        withAnimation {
            sampleDataCreated = true
        }
    }
}
