import AppIntents
import SwiftData
import SwiftUI
import WidgetKit

struct ReceiptProgressWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.tsubuzaki.Meloan.ReceiptWidget",
                               intent: ReceiptIntent.self,
                               provider: Provider()) { entry in
            ReceiptProgressWidgetView(entry: entry)
                .containerBackground(.widgetBackground, for: .widget)
        }
        .configurationDisplayName("Widget.Receipt.Title")
        .description("Widget.Receipt.Description")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ReceiptProgressWidgetView: View {

    @Environment(\.widgetFamily) var family
    var entry: Provider.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 8.0) {
            if let receipt = entry.receipt {
                switch family {
                case .systemSmall:
                    Text(receipt.name)
                        .font(.system(size: 12.0))
                        .bold()
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Divider()
                    Spacer(minLength: 0)
                    Group {
                        if receipt.isPaid() {
                            Text(LocalizedStringKey("Widget.Paid.Yes"))
                                .foregroundStyle(Color.secondary)
                        } else {
                            Text(NSLocalizedString("Widget.Total.Unpaid", comment: "")
                                .replacingOccurrences(of: "%1", with: format(receipt.sumUnpaid(),
                                                                             currencyCode: receipt.currencyCode)))
                            .foregroundStyle(.red)
                        }
                        Text(NSLocalizedString("Widget.Total", comment: "")
                            .replacingOccurrences(of: "%1", with: format(receipt.sum(),
                                                                         currencyCode: receipt.currencyCode)))
                    }
                    .font(.system(size: 19.0))
                    .minimumScaleFactor(0.6)
                    .bold()
                default:
                    ReceiptWidgetHeader(receipt: receipt)
                    Spacer(minLength: 0)
                    VStack(alignment: .center, spacing: 8.0) {
                        VStack(alignment: .center, spacing: 4.0) {
                            HStack(alignment: .center, spacing: 8.0) {
                                Text("Widget.Total.Paid.Large")
                                Spacer()
                                Text("Widget.Total.Unpaid.Large")
                            }
                            .font(.system(size: 12.0))
                            .foregroundStyle(.secondary)
                            HStack(alignment: .center, spacing: 8.0) {
                                Text(format(receipt.sumPaid(), currencyCode: receipt.currencyCode))
                                    .font(.system(size: 15.0))
                                Spacer()
                                Text(format(receipt.sumUnpaid(), currencyCode: receipt.currencyCode))
                                    .font(.system(size: 15.0))
                            }
                            .bold()
                        }
                        ProgressView(value: receipt.sumPaid(), total: receipt.sum())
                            .progressViewStyle(.linear)
                            .tint(receipt.isPaid() ? .green : .accent)
                        Text(NSLocalizedString("Widget.Total", comment: "")
                            .replacingOccurrences(of: "%1", with: format(receipt.sum(),
                                                                         currencyCode: receipt.currencyCode)))
                        .font(.system(size: 12.0))
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxHeight: .infinity)
                    Spacer(minLength: 0)
                }
            } else {
                NoReceiptHintView()
            }
        }
    }
}
