import Komponents
import PhotosUI
import SwiftUI

struct PersonCreator: View {

    @Environment(\.modelContext) var modelContext
    @Environment(\.dismiss) var dismiss
    @State var name: String = ""
    @State var selectedPhoto: Data?
    @State var selectedPhotoItem: PhotosPickerItem?

    var body: some View {
        PersonForm(name: $name, selectedPhoto: $selectedPhoto, selectedPhotoItem: $selectedPhotoItem)
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .center, spacing: 0.0) {
                Button {
                    let newPerson = Person(name: name, photo: selectedPhoto)
                    modelContext.insert(newPerson)
                    try? modelContext.save()
                    dismiss()
                } label: {
                    LargeButtonLabel(iconName: "plus.circle.fill", text: "Shared.Create")
                        .bold()
                        .frame(maxWidth: .infinity)
                }
                .disabled(name == "")
                .buttonStyle(.borderedProminent)
                .clipShape(RoundedRectangle(cornerRadius: 99))
                .frame(minHeight: 56.0)
                .padding([.leading, .trailing, .bottom], 16.0)
            }
        }
        .navigationTitle("People.Create.Title")
        .navigationBarTitleDisplayMode(.inline)
    }
}
