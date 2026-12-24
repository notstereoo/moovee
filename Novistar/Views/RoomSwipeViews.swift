import SwiftUI
import UIKit

/// Колода комнаты для того же экрана, что и обычный Discovery: порядок и голоса хранит сервер,
/// описание, оценку и трейлер карточки каждый клиент догружает сам.
@MainActor @Observable
final class RoomSwipeModel: SwipeDeckModel {
    private(set) var facts: [Int: DiscoverViewModel.Facts] = [:]
    private(set) var browseMilestoneTick = 0
    /// Фильмы по этим фильтрам кончились.
    private(set) var exhausted = false
    private(set) var failed = false
    private var details: [Int: Movie] = [:]
    /// Последний свайп — для «Отменить».
    private var last: (movie: RoomMovie, saved: Bool)?
    private var swipes = 0

    @ObservationIgnored private let center: RoomCenter
    @ObservationIgnored private let dependencies: AppDependencies
    @ObservationIgnored private var requested: Set<Int> = []

    init(center: RoomCenter, dependencies: AppDependencies) {
        self.center = center
        self.dependencies = dependencies
    }

    private var deck: [RoomMovie] { center.room?.deck ?? [] }
    var queue: [Movie] { deck.map { details[$0.id] ?? $0.movie } }
    var canUndo: Bool { last != nil }

    func communityRating(for movie: Movie) -> CommunityRating? {
        dependencies.reviews.communityRating(forMovie: movie.id)
    }

    // MARK: Свайпы

    /// Вправо — «нравится» только внутри комнаты.
    func save() { swipe(liked: true, saved: false) }
    func skip() { swipe(liked: false, saved: false) }

    /// «+» — то же «нравится», и фильм остаётся у меня в Saved.
    func plus() {
        guard let movie = current else { return }
        SaveFlow.shared.quickSave(movie, scheme: .dark)
        swipe(liked: true, saved: true)
    }

    private func swipe(liked: Bool, saved: Bool) {
        guard let movie = deck.first else { return }
        last = (movie, saved)
        swipes += 1
        if [10, 25, 50].contains(swipes) { browseMilestoneTick += 1 }
        center.vote(movie, liked: liked)
    }

    func undo() {
        guard let item = last else { return }
        last = nil
        swipes = max(0, swipes - 1)
        ToastCenter.shared.dismiss()
        if item.saved, let me = dependencies.session.currentUser {
            let collections = dependencies.collections
            try? collections.remove(movieID: item.movie.id, from: collections.watchLater(of: me), as: me)
        }
        center.unvote(item.movie)
    }

    // MARK: Подробности и постеры

    func prefetchPosters() {
        let paths = deck.prefix(4).map(\.posterPath)
        ImageCache.shared.prefetchPosters(paths, size: .w780)
        ImageCache.shared.prefetchPosters(paths, size: .w342)
        for movie in deck.prefix(4) where requested.insert(movie.id).inserted {
            Task { await load(movie) }
        }
    }

    private func load(_ movie: RoomMovie) async {
        async let detail = try? dependencies.catalog.details(id: movie.id)
        async let extras = try? dependencies.catalog.extras(id: movie.id, region: Locale.current.region?.identifier ?? "US")
        let (d, e) = await (detail, extras)
        guard let d else {
            requested.remove(movie.id)
            return
        }
        details[movie.id] = Movie(
            id: movie.id, title: d.title, overview: d.overview, posterPath: movie.posterPath ?? d.posterPath,
            backdropPath: d.backdropPath, releaseDate: d.releaseDate ?? movie.year, voteAverage: d.voteAverage,
            runtime: d.runtime, genres: d.genres)
        facts[movie.id] = .init(
            runtime: d.runtime, certification: e?.certification, genres: (d.genres ?? []).map(\.name),
            trailerKey: e?.trailer?.key)
    }

    // MARK: Общая лента

    private var needsMore: Bool {
        guard let room = center.room, room.status == .swiping, deck.count < 10 else { return false }
        // Раунд с лимитом: дальше него лента не нужна.
        return room.cardLimit.map { (room.deckSize ?? 0) < $0 } ?? true
    }

    /// Пока карточек мало, достраиваем ленту следующими страницами.
    func refill() async {
        while !Task.isCancelled, !exhausted, needsMore {
            let page = center.room?.nextPage
            do {
                if try await !center.extendDeck(catalog: dependencies.catalog) { exhausted = true }
                failed = false
            } catch {
                failed = true
            }
            // Страница не сменилась (нет сети или сервер не ответил): не долбим без паузы.
            if center.room?.nextPage == page { try? await Task.sleep(for: .seconds(3)) }
        }
    }
}

/// Свайпы в комнате: экран обычного Discovery, сверху — выход, отмена, «Поделиться фильмом» и «Finish».
struct RoomSwipeScreen: View {
    let center: RoomCenter
    let room: RoomState

    @Environment(AppDependencies.self) private var dependencies
    @State private var model: RoomSwipeModel?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let model {
                if model.queue.isEmpty {
                    waiting(model)
                } else {
                    DiscoverDeck(model: model)
                }
            }
        }
        .overlay(alignment: .topLeading) {
            RoomExitButton(center: center, room: room)
                .padding(.leading, 16)
        }
        .overlay(alignment: .topTrailing) { actions }
        .safeAreaPadding(.top, 16)
        .background(Color.black.ignoresSafeArea())
        .onAppear {
            if model == nil { model = RoomSwipeModel(center: center, dependencies: dependencies) }
        }
        .task(id: "\(model != nil) \(room.nextPage ?? 0) \(room.deck.count < 10) \(room.cardLimit ?? 0)") { await model?.refill() }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            if let model, let movie = model.current {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.2)) { model.undo() }
                } label: {
                    RoomTopIcon(name: "arrow.uturn.backward").opacity(model.canUndo ? 1 : 0.35)
                }
                .disabled(!model.canUndo)
                .accessibilityLabel("Undo")
                ShareLink(item: TitleLink.shareText(for: movie), preview: SharePreview(movie.title)) {
                    RoomTopIcon(name: "square.and.arrow.up")
                }
                .accessibilityLabel("Share")
            }
            // Подтверждение раскрывается из самой кнопки; передумал — нажми мимо.
            Menu {
                Section("You won’t be able to swipe more.") {
                    Button("I’m done", systemImage: "checkmark") { Task { await center.finish() } }
                }
            } label: {
                Text("Finish").font(.headline).foregroundStyle(Color.primary)
                    .padding(.horizontal, 16).frame(height: 44)
                    .glassCapsule()
            }
        }
        .padding(.trailing, 16)
    }

    @ViewBuilder
    private func waiting(_ model: RoomSwipeModel) -> some View {
        ZStack {
            DiscoverBackdrop(path: nil)
            if model.exhausted {
                VStack(spacing: 8) {
                    Text("That’s all").font(.title3.bold())
                    Text("No more movies for these filters. Tap Finish to see the results.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(32)
            } else {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.large).tint(Color.primary)
                    if model.failed {
                        Text("Couldn’t load more movies. Trying again…")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
