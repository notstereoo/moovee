import SwiftData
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
        // Свои подсказки: общие лежат под этим окном.
        .overlay(alignment: .bottom) { ToastHost() }
        .task { await load() }
    }

    private func load() async {
        errorMessage = nil
        do { movie = try await catalog.details(id: title.id) } catch is CancellationError {} catch {
            errorMessage = userMessage(for: error)
        }
    }
}

struct LinkedUser: Identifiable, Hashable {
    let id: UUID
}

/// Профиль, открытый по ссылке.
struct LinkedUserScreen: View {
    let link: LinkedUser
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            UserLoaderView(route: UserRoute(id: link.id))
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                    }
                }
                .appDestinations()
        }
        .overlay(alignment: .bottom) { ToastHost() }
    }
}

/// Подборка, открытая по ссылке.
struct LinkedCollectionScreen: View {
    let link: LinkedCollection
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var collection: MovieCollection?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Group {
                if let collection {
                    CollectionDetailView(collection: collection)
                } else if let failure {
                    ContentUnavailableView {
                        Label(failure, systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("Retry") { Task { await load() } }
                    }
                } else {
                    ProgressView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .appDestinations()
        }
        .overlay(alignment: .bottom) { ToastHost() }
        .task { await load() }
    }

    private func load() async {
        failure = nil
        do {
            if let owner = link.ownerID { _ = try await dependencies.directory?.sync(userID: owner) }
            else if link.editorialKey.isEmpty { try? await dependencies.directory?.mirrorCollections([link.id]) }
            let all = try modelContext.fetch(FetchDescriptor<MovieCollection>())
            let found = all.first {
                link.editorialKey.isEmpty ? $0.id == link.id : $0.editorialKey == link.editorialKey
            }
            if let found, found.isPublic || session.currentUser.map({ found.canEdit($0.id) }) == true {
                collection = found
            } else {
                failure = String(localized: "This collection is private or no longer exists.")
            }
        } catch is CancellationError {
        } catch {
            failure = userMessage(for: error)
        }
    }
}
