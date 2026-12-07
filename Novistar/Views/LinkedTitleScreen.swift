import SwiftUI

struct LinkedTitle: Identifiable, Hashable {
    let id: Int
}

/// Страница фильма, открытая по ссылке: поверх вкладок, со своей навигацией и кнопкой закрытия.
struct LinkedTitleScreen: View {
    let title: LinkedTitle
    @Environment(\.catalog) private var catalog
    @Environment(\.dismiss) private var dismiss
    @State private var movie: Movie?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if let movie {
                    MovieDetailView(movie: movie)
                } else if let errorMessage {
                    ContentUnavailableView {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("Retry") { Task { await load() } }
                    }
                } else {
                    ProgressView("Loading details…")
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .appDestinations()
        }
        .task { await load() }
    }

    private func load() async {
        errorMessage = nil
        do { movie = try await catalog.details(id: title.id) } catch is CancellationError {} catch {
            errorMessage = userMessage(for: error)
        }
    }
}
