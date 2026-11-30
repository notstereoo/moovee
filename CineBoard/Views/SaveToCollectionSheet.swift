import SwiftUI

/// Выбор одной или нескольких собственных подборок для фильма.
struct SaveToCollectionSheet: View {
    let movie: Movie

    var body: some View {
        ViewModelHost(make: { $0.makeSaveViewModel(movie: movie) }) { SaveToCollectionContent(model: $0) }
    }
}

private struct SaveToCollectionContent: View {
    @Bindable var model: SaveToCollectionViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showNew = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let later = model.watchLater { row(later, systemImage: "clock.fill") }
                    if let seen = model.watched { row(seen, systemImage: "eye.fill") }
                }
                Section("Collections") {
                    let mine = model.mine
                    ForEach(mine) { row($0, systemImage: nil) }
                    Button("Create collection", systemImage: "plus") { showNew = true }
                }
            }
            .navigationTitle("Save to collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .secondaryAction) {
                    Button("New collection", systemImage: "plus") { showNew = true }
                }
            }
            .sheet(isPresented: $showNew) {
                CollectionEditorView(onSaved: {
                    model.addToNew($0)
                    finish(String(localized: "Saved to \($0.title)"), added: true)
                })
            }
            .errorAlert($model.errorMessage)
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ c: MovieCollection, systemImage: String?) -> some View {
        Button {
            choose(c)
        } label: {
            HStack(spacing: 12) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.title3).foregroundStyle(Color.accentColor)
                        .frame(width: 48, height: 48)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    PosterImage(path: c.coverPath, title: c.title, size: .w185, ratio: 1.0).frame(width: 48)
                }
                VStack(alignment: .leading) {
                    Text(c.title).foregroundStyle(.primary)
                    Text(
                        c.isSystem
                            ? filmsText(c.items.count)
                            : "\(filmsText(c.items.count)) · \(c.isPublic ? "public" : "private")"
                    )
                    .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: model.contains(c) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(model.contains(c) ? Color.accentColor : .secondary)
            }
        }
        .accessibilityValue(model.contains(c) ? "Added" : "Not added")
    }

    /// Выбор подборки: отклик, подсказка внизу и автоматическое закрытие окна.
    private func choose(_ c: MovieCollection) {
        guard let added = model.toggle(c) else { return }
        finish(
            added
                ? (c.isWatchLater
                    ? String(localized: "Added to Watch later")
                    : c.isWatched ? String(localized: "Added to Watched") : String(localized: "Saved to \(c.title)"))
                : (c.isWatched ? String(localized: "Removed from Watched") : String(localized: "Removed from \(c.title)")),
            added: added)
    }

    private func finish(_ message: String, added: Bool) {
        if added {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        ToastCenter.shared.show(message)
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            dismiss()
        }
    }
}
