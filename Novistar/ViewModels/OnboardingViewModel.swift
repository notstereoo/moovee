import Foundation
import Observation

/// Опросник о вкусах: любимые фильмы, затем любимые актёры. Всё необязательно.
/// Тот же экран открывается из настроек (`editing`) — тогда в нём уже отмечено выбранное раньше.
@MainActor @Observable
final class OnboardingViewModel {
    enum Step: Int { case movies, actors }
    enum Phase: Equatable { case loading, ready, saving, finished, failed(String) }

    static let limit = FavoritesRules.limit

    private(set) var step: Step = .movies
    private(set) var phase: Phase = .loading
    private(set) var movies: [Movie] = []
    private(set) var actors: [PersonRef] = []
    private(set) var movieResults: [Movie] = []
    private(set) var actorResults: [PersonSummary] = []
    private(set) var isSearching = false
    var query = ""
    let editing: Bool

    @ObservationIgnored private let catalog: any MovieCatalog
    @ObservationIgnored private let preferences: PreferencesStore
    @ObservationIgnored private let onSaved: () async -> Void
    /// Шаг пропущен: прежний список на сервере не трогаем.
    @ObservationIgnored private var skipped: Set<Step> = []

    init(catalog: any MovieCatalog, preferences: PreferencesStore, editing: Bool, onSaved: @escaping () async -> Void = {}) {
        self.catalog = catalog
        self.preferences = preferences
        self.editing = editing
        self.onSaved = onSaved
    }

    var selectedCount: Int { step == .movies ? movies.count : actors.count }

    func start() async {
        phase = .loading
        if editing {
            // Без прежнего выбора редактировать нельзя: «сохранить» стёрло бы его.
            do {
                let current = try await preferences.currentFavorites()
                movies = current.movies.map(\.movie)
                actors = current.actors.map(\.person)
            } catch {
                phase = .failed(userMessage(for: error))
                return
            }
        }
        phase = .ready
        await search()
    }

    /// Пустой запрос — известные фильмы и популярные актёры, чтобы было из чего выбрать сразу.
    func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        let current = step
        isSearching = true
        defer { isSearching = false }
        do {
            if current == .movies {
                let page: MoviePage
                if text.isEmpty {
                    var filter = DiscoverFilter()
                    filter.minVotes = 3000
                    page = try await catalog.discover(filter, page: 1)
                } else {
                    page = try await catalog.search(query: text, page: 1)
                }
                guard text == query.trimmingCharacters(in: .whitespaces), current == step else { return }
                movieResults = page.results.filter { !$0.isSeries }
            } else {
                let page = text.isEmpty
                    ? try await catalog.popularPeople(page: 1) : try await catalog.searchPeople(query: text, page: 1)
                guard text == query.trimmingCharacters(in: .whitespaces), current == step else { return }
                actorResults = page.results.filter { ($0.knownForDepartment ?? "Acting") == "Acting" }
            }
        } catch is CancellationError {
        } catch {
            if current == .movies { movieResults = [] } else { actorResults = [] }
            ToastCenter.shared.show(userMessage(for: error))
        }
    }

    func isSelected(movie: Movie) -> Bool { movies.contains { $0.id == movie.id } }
    func isSelected(actor id: Int) -> Bool { actors.contains { $0.id == id } }

    func toggle(_ movie: Movie) {
        if let index = movies.firstIndex(where: { $0.id == movie.id }) {
            movies.remove(at: index)
        } else if movies.count < Self.limit {
            movies.append(movie)
        } else {
            ToastCenter.shared.show(String(localized: "You can pick up to \(Self.limit)"))
        }
    }

    func toggle(_ person: PersonRef) {
        if let index = actors.firstIndex(where: { $0.id == person.id }) {
            actors.remove(at: index)
        } else if actors.count < Self.limit {
            actors.append(person)
        } else {
            ToastCenter.shared.show(String(localized: "You can pick up to \(Self.limit)"))
        }
    }

    func next() async { await advance(skipping: false) }
    func skipStep() async { await advance(skipping: true) }

    private func advance(skipping: Bool) async {
        if skipping { skipped.insert(step) } else { skipped.remove(step) }
        if step == .movies {
            step = .actors
            query = ""
            await search()
        } else {
            await finish()
        }
    }

    func back() async {
        guard step == .actors else { return }
        step = .movies
        query = ""
        await search()
    }

    func skipAll() async {
        skipped = [.movies, .actors]
        await finish()
    }

    func submission() -> OnboardingSubmission {
        // При первом показе пустой выбор ничего не стирает; в настройках — это «убрать всё».
        let films = skipped.contains(.movies) || (!editing && movies.isEmpty) ? nil : movies.map(FavoriteTitleSeed.init)
        let people = skipped.contains(.actors) || (!editing && actors.isEmpty) ? nil : actors.map(FavoritePersonSeed.init)
        return OnboardingSubmission(status: films == nil && people == nil ? .skipped : .completed, movies: films, actors: people)
    }

    private func finish() async {
        guard phase != .saving, phase != .finished else { return }
        phase = .saving
        let saved = await preferences.submit(submission())
        if saved {
            await onSaved()
        } else {
            ToastCenter.shared.show(String(localized: "Saved on this device. We'll sync when you're back online."))
        }
        phase = .finished
    }
}
