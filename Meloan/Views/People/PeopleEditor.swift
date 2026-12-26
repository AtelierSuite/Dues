import Komponents
import PhotosUI
import SwiftUI

struct PersonEditor: View {

    @Environment(\.dismiss) var dismiss
    @State var person: Person
    @State var name: String = ""
    @State var selectedPhoto: Data?
    @State var selectedPhotoItem: PhotosPickerItem?

    var body: some View {
        PersonForm(name: $name, selectedPhoto: $selectedPhoto, selectedPhotoItem: $selectedPhotoItem)
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .center, spacing: 0.0) {
                Button {
                    person.name = name
                    // Only re-crop when a new photo was picked — person.photo is
                    // already cropped, and re-cropping it degrades it on every save.
                    if selectedPhotoItem != nil {
                        person.setPhoto(photo: selectedPhoto)
                    }
                    dismiss()
                } label: {
                    LargeButtonLabel(iconName: "square.and.arrow.down.fill", text: "Shared.Save")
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
        .navigationTitle("People.Edit.Title")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            name = person.name
            selectedPhoto = person.photo
        }
    }
}
