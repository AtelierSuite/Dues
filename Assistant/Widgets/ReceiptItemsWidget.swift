import AppIntents
import SwiftData
import SwiftUI
import WidgetKit

struct ReceiptItemsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.tsubuzaki.Meloan.ReceiptItemsWidget",
                               intent: ReceiptIntent.self,
                               provider: Provider()) { entry in
            ReceiptItemsWidgetView(entry: entry)
                .containerBackground(.widgetBackground, for: .widget)
        }
        .configurationDisplayName("Widget.ReceiptItems.Title")
        .description("Widget.ReceiptItems.Description")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct ReceiptItemsWidgetView: View {

    @Environment(\.widgetFamily) var family
    var entry: Provider.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 8.0) {
            if let receipt = entry.receipt {
                switch family {
                case .systemLarge:
                    ReceiptWidgetHeader(receipt: receipt)
                    VStack(alignment: .leading, spacing: 8.0) {
                        ForEach((receipt.receiptItems ?? [])
                            .sorted(by: { $0.dateAdded < $1.dateAdded })
                            .prefix(7)) { item in
                            Button(intent: TogglePaidIntent(id: item.id)) {
                                ReceiptItemWidgetRow(isShared: item.person == nil,
                                                     photoData: item.person?.photo,
                                                     name: item.displayNameWithQuantity,
                                                     price: item.price,
                                                     currencyCode: receipt.currencyCode)
                                    .strikethrough(item.paid)
                            }
                            .buttonStyle(.plain)
                        }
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
                    GeometryReader { metrics in
                        HStack(alignment: .top, spacing: 8.0) {
                            VStack(alignment: .leading, spacing: 4.0) {
                                Text(receipt.name)
                                    .font(.system(size: 17.0))
                                    .bold()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Spacer()
                                PaidBadge(isPaid: receipt.isPaid())
                            }
                            .compositingGroup()
                            .frame(width: metrics.size.width / 3)
                            Divider()
                            VStack(alignment: .leading, spacing: 8.0) {
                                ForEach(receipt.items()
                                    .prefix(4)) { item in
                                        Button(intent: TogglePaidIntent(id: item.id)) {
                                            ReceiptItemWidgetRow(isShared: item.person == nil,
                                                                 photoData: item.person?.photo,
                                                                 name: item.displayNameWithQuantity,
                                                                 price: item.price,
                                                                 currencyCode: receipt.currencyCode)
                                            .strikethrough(item.paid)
                                        }
                                        .buttonStyle(.plain)
                                    }
                            }
                        }
                    }
                }
            } else {
                NoReceiptHintView()
            }
        }
    }
}

struct ReceiptItemWidgetRow: View {

    var isShared: Bool
    var photoData: Data?
    var name: String
    var price: Double
    var currencyCode: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8.0) {
            HStack(alignment: .center, spacing: 8.0) {
                Group {
                    if isShared {
                        Image("Profile.Shared.Circle")
                            .resizable()
                    } else {
                        WidgetAvatar(photoData: photoData)
                    }
                }
                .frame(width: 16.0, height: 16.0)
                .clipShape(Circle())
                Text(name)
                Spacer()
                Text(format(price, currencyCode: currencyCode))
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 14.0))
            .monospaced()
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            Divider()
        }
    }
}
