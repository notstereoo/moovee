import SwiftUI

/// Кэш уже загруженных и подготовленных к показу картинок: при повторном появлении ячейки в прокрутке
/// постер появляется сразу, без повторной загрузки и декодирования.
@MainActor
final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSURL, UIImage>()
    private var inflight: [URL: Task<UIImage?, Never>] = [:]

    private init() {
        cache.totalCostLimit = 160 * 1024 * 1024
        cache.countLimit = 600
    }

    func removeAll() { cache.removeAllObjects() }

    func cached(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

    /// Любой уже загруженный размер этого постера: например, тот, что только что был на карточке в ленте.
    func cachedPoster(_ path: String?) -> UIImage? {
        [TMDBImage.Size.w780, .w500, .w342, .w185].lazy.compactMap { TMDBImage.url(path, $0) }.compactMap { self.cached($0) }.first
    }

    /// Прогрев кэша для списка постеров (Discover-колода и т.п.).
    func prefetchPosters(_ paths: [String?], size: TMDBImage.Size = .w780) {
        for path in paths {
            guard let url = TMDBImage.url(path, size), cached(url) == nil else { continue }
            Task { _ = await load(url) }
        }
    }

    /// Дождаться загрузки первых N постеров — чтобы колода не мигала серым.
    func prefetchPostersAwait(_ paths: [String?], size: TMDBImage.Size = .w780) async {
        await withTaskGroup(of: Void.self) { group in
            for path in paths {
                guard let url = TMDBImage.url(path, size) else { continue }
                group.addTask { @MainActor in _ = await self.load(url) }
            }
        }
    }

    func load(_ url: URL) async -> UIImage? {
        if let hit = cached(url) { return hit }
        if let task = inflight[url] { return await task.value }
        let task = Task<UIImage?, Never> {
            guard let (data, _) = try? await URLSession.shared.data(from: url), let image = UIImage(data: data) else {
                return nil
            }
            // Декодирование в фоне, чтобы прокрутка не подтормаживала.
            return await image.byPreparingForDisplay() ?? image
        }
        inflight[url] = task
        let image = await task.value
        inflight[url] = nil
        if let image {
            let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
            cache.setObject(image, forKey: url as NSURL, cost: cost)
        }
        return image
    }
}

/// Картинка из сети с общим кэшем; пока грузится или при ошибке показывает `placeholder`.
/// Показывается только картинка именно для текущего адреса: при смене адреса старая не «залипает».
struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    var fill = true
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var loaded: (url: URL, image: UIImage)?

    private var current: UIImage? {
        guard let url else { return nil }
        if let loaded, loaded.url == url { return loaded.image }
        return ImageCache.shared.cached(url)
    }

    var body: some View {
        Group {
            if let image = current {
                if fill { Image(uiImage: image).resizable().scaledToFill() } else { Image(uiImage: image).resizable().scaledToFit() }
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else {
                loaded = nil
                return
            }
            // Сразу подставляем кэш в @State — иначе один кадр может мигнуть placeholder’ом.
            if let hit = ImageCache.shared.cached(url) {
                loaded = (url, hit)
                return
            }
            loaded = nil
            if let image = await ImageCache.shared.load(url) {
                loaded = (url, image)
            }
        }
    }
}
