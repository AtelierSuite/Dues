import AppIntents
import SwiftData
import SwiftUI
import WidgetKit

struct ReceiptIOUWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.tsubuzaki.Meloan.ReceiptIOUWidget",
                               intent: ReceiptIntent.self,
                               provider: Provider()) { entry in
            ReceiptIOUWidgetView(entry: entry)
                .containerBackground(.widgetBackground, for: .widget)
        }
        .configurationDisplayName("Widget.ReceiptIOU.Title")
        .description("Widget.ReceiptIOU.Description")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct ReceiptIOUWidgetView: View {

    @Environment(\.widgetFamily) var family
    var entry: Provider.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 8.0) {
            if let receipt = entry.receipt {
                switch family {
                case .systemLarge:
                    ReceiptWidgetHeader(receipt: receipt)
                    if let personWhoPaid = receipt.personWhoPaid {
                        VStack(alignment: .leading, spacing: 8.0) {
                            ForEach(receipt.borrowers().prefix(7)) { person in
                                ReceiptItemWidgetRow(isShared: false,
                                                     photoData: person.photo,
                                                     name: person.name,
                                                     price: receipt.roundedSumOwed(to: personWhoPaid, for: person),
                                                     currencyCode: receipt.currencyCode)
                            }
                        }
                    }
                    if receipt.borrowers().count == 0 {
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                    Divider()
                    HStack(alignment: .center, spacing: 8.0) {
                        Text("Widget.Total.Large")
                        Spacer()
                        Text(format(receipt.sum(), currencyCode: receipt.currencyCode))
                    }
                    .font(.system(size: 14.0))
                    .monospaced()
                default:
                    ReceiptWidgetHeader(receipt: receipt)
                    if let personWhoPaid = receipt.personWhoPaid {
                        HStack(alignment: .center, spacing: 8.0) {
                            ForEach(receipt.borrowers().prefix(4)) { person in
                                ReceiptIOUPersonView(photoData: person.photo,
                                                     name: person.name,
                                                     amount: receipt.roundedSumOwed(to: personWhoPaid, for: person),
                                                     currencyCode: receipt.currencyCode)
                                if person != receipt.borrowers().prefix(4).last {
                                    Divider()
                                }
                            }
                        }
                    }
                    if receipt.borrowers().count == 0 {
                        Spacer(minLength: 0)
                    }
                }
            } else {
                NoReceiptHintView()
            }
        }
    }
}

struct ReceiptIOUPersonView: View {

    var photoData: Data?
    var name: String
    var amount: Double
    var currencyCode: String?

    var body: some View {
        HStack(alignment: .top, spacing: 8.0) {
            VStack(alignment: .center, spacing: 8.0) {
                WidgetAvatar(photoData: photoData)
                    .frame(width: 40.0, height: 40.0)
                    .clipShape(Circle())
                Text(name)
                    .font(.system(size: 17.0))
                Text(format(amount, currencyCode: currencyCode))
                    .foregroundStyle(.secondary)
                    .font(.system(size: 14.0))
                    .monospaced()
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
        }
    }
}
