import SwiftData
import SwiftUI

struct SettlementHistoryView: View {

    @Environment(\.modelContext) var modelContext
    @Query(sort: \SettlementRecord.date, order: .reverse) var records: [SettlementRecord]

    var body: some View {
        List {
            ForEach(records) { record in
                VStack(alignment: .leading, spacing: 6.0) {
                    HStack(alignment: .center, spacing: 8.0) {
                        if let from = record.fromPerson {
                            PersonAvatar(person: from, size: 22.0)
                        }
                        Text(directionLabel(for: record))
                            .font(.body)
                            .lineLimit(1)
                        Spacer()
                        if record.amount > 0 {
                            Text(format(record.amount, currencyCode: record.currencyCode.isEmpty ? nil : record.currencyCode))
                                .font(.subheadline)
                                .monospaced()
                                .bold()
                        } else {
                            Text("IOU.Settlement.Offset")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        if !record.receiptNames.isEmpty {
                            Text(record.receiptNames)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Text(record.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2.0)
            }
            .onDelete { offsets in
                for index in offsets {
                    modelContext.delete(records[index])
                }
                try? modelContext.save()
            }
        }
        .overlay {
            if records.isEmpty {
                ContentUnavailableView(
                    "IOU.History.Empty.Title",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("IOU.History.Empty.Message")
                )
            }
        }
        .navigationTitle("IOU.History.Title")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func directionLabel(for record: SettlementRecord) -> String {
        let fromName = record.fromPerson?.name ?? NSLocalizedString("Shared.Unknown", comment: "")
        let toName = record.toPerson?.name ?? NSLocalizedString("Shared.Unknown", comment: "")
        return "\(fromName) → \(toName)"
    }
}
