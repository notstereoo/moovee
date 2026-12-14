import PhotosUI
import SwiftUI

/// Редактирование профиля: аватар, баннер, имя, описание, приватность.
struct ProfileEditorView: View {
    var body: some View {
        ViewModelHost(make: { $0.makeProfileEditorViewModel() }) { ProfileEditorContent(model: $0) }
    }
}

private struct ProfileEditorContent: View {
    @Bindable var model: ProfileEditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var avatarItem: PhotosPickerItem?
    @State private var cropRequest: CropRequest?
    @State private var showPosterPicker = false

    private var shownName: String { model.displayName.isEmpty ? model.username : model.displayName }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ProfilePreviewCard(
                        imagePath: model.posterChoice?.imagePath, name: shownName, username: model.username,
                        avatarData: model.avatarPreview
                    )
                    .overlay(alignment: .bottomTrailing) {
                        PhotosPicker(selection: $avatarItem, matching: .images) {
                            Label("Photo", systemImage: "camera.fill")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(12)
                        .accessibilityLabel("Change profile photo")
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                    Button("Choose poster from a movie…", systemImage: "film") { showPosterPicker = true }
                    if model.hasPoster {
                        Button("Remove poster", role: .destructive) { model.removePoster() }
                    }
                    if model.hasAvatar {
                        Button("Remove profile photo", role: .destructive) {
                            avatarItem = nil
                            model.removeAvatar()
                        }
                    }
                } footer: {
                    Text("The picture from the movie you choose appears at the top of your profile.")
                }

                Section {
                    TextField("Name", text: $model.displayName)
                        .textInputAutocapitalization(.words)
                        .textContentType(.name)
                } header: {
                    Text("Name")
                } footer: {
                    Text(
                        "Shown on your profile. Names don't have to be unique. Your @\(model.username) username can't be changed."
                    )
                        + Text("  \(model.nameRemaining) characters left")
                        .foregroundStyle(model.nameRemaining < 0 ? .red : .secondary)
                }

                Section {
                    TextField("A few words about your taste", text: $model.bio, axis: .vertical).lineLimit(3...6)
                } header: {
                    Text("About me")
                } footer: {
                    Text("\(model.bioRemaining) characters left")
                        .foregroundStyle(model.bioRemaining < 0 ? .red : .secondary)
                }

                Section {
                    Toggle("Private profile", isOn: $model.isPrivate).tint(.green)
                } footer: {
                    Text(
                        "Other users won't see your collections, favorite movies and review list. Reviews on movie pages remain visible to everyone."
                    )
                }
            }
            .navigationTitle("Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if model.save() { dismiss() } }.disabled(!model.canSave)
                }
            }
            .onChange(of: avatarItem) { _, item in pickAvatar(item) }
            .sheet(isPresented: $showPosterPicker) {
                PosterPickerView(name: shownName, username: model.username, avatarData: model.avatarPreview) {
                    model.setPoster($0)
                }
            }
            .fullScreenCover(item: $cropRequest) { request in
                ImageCropView(
                    request: request,
                    onCancel: { cropRequest = nil },
                    onDone: { jpeg in
                        model.applyAvatar(jpeg: jpeg)
                        cropRequest = nil
                    })
            }
            .errorAlert($model.errorMessage)
        }
    }

    /// Загружает выбранное фото и открывает экран выбора области.
    private func pickAvatar(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            defer { avatarItem = nil }
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                model.errorMessage = String(localized: "Could not read this image.")
                return
            }
            cropRequest = CropRequest(kind: .avatar, image: ImageProcessing.normalized(image))
        }
    }
}
