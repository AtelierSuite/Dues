import PhotosUI
import SwiftUI

struct PersonForm: View {

    @Binding var name: String
    @Binding var selectedPhoto: Data?
    @Binding var selectedPhotoItem: PhotosPickerItem?

    var body: some View {
        List {
            Section {
                HStack {
                    Spacer()
                    PhotosPicker(selection: $selectedPhotoItem,
                                 matching: .images,
                                 photoLibrary: .shared()) {
                        Group {
                            if let selectedPhoto = selectedPhoto,
                               let image = UIImage(data: selectedPhoto) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                Image("Profile.Generic")
                                    .resizable()
                            }
                        }
                        .frame(width: 144, height: 144)
                        .clipShape(Circle())
                    }
                                 .buttonStyle(.plain)
                    Spacer()
                }
                .listRowBackground(Color.clear)
            }
            Section {
                TextField("Person.Name", text: $name)
            }
        }
        .onChange(of: selectedPhotoItem) { _, _ in
            Task {
                if let selectedPhotoItem = selectedPhotoItem,
                    let data = try? await selectedPhotoItem.loadTransferable(type: Data.self) {
                    selectedPhoto = data
                }
            }
        }
    }
}
