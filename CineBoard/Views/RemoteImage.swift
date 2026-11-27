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

    func cached(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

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
struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    var fill = true
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var loaded: UIImage?

    var body: some View {
        if let url, let image = loaded ?? ImageCache.shared.cached(url) {
            if fill { Image(uiImage: image).resizable().scaledToFill() } else { Image(uiImage: image).resizable().scaledToFit() }
        } else {
            placeholder()
                .task(id: url) {
                    guard let url else { return }
                    loaded = await ImageCache.shared.load(url)
                }
        }
    }
}
