import SwiftUI

struct ReceiptWidgetHeader: View {

    var receipt: Receipt

    var body: some View {
        HStack(alignment: .center, spacing: 8.0) {
            Text(receipt.name)
                .font(.system(size: 17.0))
                .bold()
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            PaidBadge(isPaid: receipt.isPaid())
        }
        Divider()
    }
}

struct PaidBadge: View {

    var isPaid: Bool

    var body: some View {
        Text(isPaid ? LocalizedStringKey("Widget.Paid.Yes") : LocalizedStringKey("Widget.Paid.No"))
            .textCase(.uppercase)
            .foregroundStyle(.white)
            .font(.system(size: 15.0))
            .bold()
            .padding([.leading, .trailing], 4.0)
            .padding([.top, .bottom], 2.0)
            .background(isPaid ? Color.green : Color.red)
            .clipShape(RoundedRectangle(cornerRadius: 8.0))
    }
}

struct WidgetAvatar: View {

    var photoData: Data?

    var body: some View {
        if let photoData, let image = UIImage(data: photoData) {
            Image(uiImage: image)
                .resizable()
        } else {
            Image("Profile.Generic.Circle")
                .resizable()
        }
    }
}
