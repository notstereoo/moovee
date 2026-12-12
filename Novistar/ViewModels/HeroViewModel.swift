import Observation
import UIKit

/// Слайды большого блока Trending на главной.
@MainActor @Observable
final class HeroViewModel {
    struct Slide: Identifiable, Sendable {
        let movie: Movie
        /// Место в списке «в тренде», начиная с 1.
        let rank: Int
        let art: HeroArt
        let backdrop: HeroImages.Backdrop
        let logo: UIImage?
        var id: Int { movie.id }
    }

    private(set) var slides: [Slide] = []
    /// Загрузка закончилась: если слайдов нет, главная показывает обычный ряд.
    private(set) var isFinished = false

    private let catalog: any MovieCatalog
    private var isLoading = false
    private let limit = 7

    init(catalog: any MovieCatalog) {
        self.catalog = catalog
    }

    /// Загрузка идёт своей задачей: уход с вкладки или обновление экрана её не обрывают.
    func load(from movies: [Movie]) {
        guard slides.isEmpty, !isLoading, !movies.isEmpty else { return }
        isLoading = true
        isFinished = false
        Task { await fill(from: movies) }
    }

    /// Слайды грузятся параллельно, а добавляются по порядку, как только готовы: листать можно сразу,
    /// и один медленный кадр не держит все остальные.
    private func fill(from movies: [Movie]) async {
        defer {
            isLoading = false
            isFinished = true
        }
        var next = 0
        while slides.count < limit, next < movies.count {
            let batch = next..<min(next + limit - slides.count, movies.count)
            next = batch.upperBound
            await withTaskGroup(of: (Int, Slide?).self) { group in
                for i in batch {
                    group.addTask { (i, await self.slide(movies[i], rank: i + 1)) }
                }
                var ready: [Int: Slide?] = [:]
                var expected = batch.lowerBound
                for await (i, slide) in group {
                    ready.updateValue(slide, forKey: i)
                    while let entry = ready.removeValue(forKey: expected) {
                        if let slide = entry { slides.append(slide) }
                        expected += 1
                    }
                }
            }
        }
    }

    /// Фильм без чистого кадра пропускаем.
    private func slide(_ movie: Movie, rank: Int) async -> Slide? {
        guard let art = try? await catalog.hero(id: movie.id), let path = art.backdropPath else { return nil }
        async let logo = HeroImages.logo(art.logoPath)
        guard let backdrop = await HeroImages.backdrop(path) else { return nil }
        return Slide(movie: movie, rank: rank, art: art, backdrop: backdrop, logo: await logo)
    }
}
