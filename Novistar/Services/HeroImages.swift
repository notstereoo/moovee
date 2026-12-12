import ImageIO
import UIKit
import Vision

/// Готовит картинки большого блока в фоне: уменьшает огромный кадр, находит на нём главное
/// (чтобы квадратная обрезка не отрезала героя) и отсеивает логотипы, которых не видно на тёмном.
enum HeroImages {
    struct Backdrop: @unchecked Sendable {
        let image: UIImage
        /// Где по горизонтали главное на кадре: 0 — левый край, 1 — правый.
        let focusX: CGFloat
    }

    /// Кадры обрабатываются строго по одному: несколько одновременных запросов Vision на телефоне
    /// могут занять все фоновые потоки и зависнуть.
    private static let processing = DispatchQueue(label: "hero.images", qos: .userInitiated)

    static func backdrop(_ path: String) async -> Backdrop? {
        var loaded = await data(path, .original)
        // Оригинал большой: если не скачался, берём кадр поменьше.
        if loaded == nil { loaded = await data(path, .w1280) }
        guard let data = loaded else { return nil }
        return await withCheckedContinuation { continuation in
            processing.async {
                let result = downsample(data, maxPixel: 1920).map {
                    Backdrop(image: UIImage(cgImage: $0), focusX: focusX($0))
                }
                continuation.resume(returning: result)
            }
        }
    }

    /// `nil`, если логотипа нет или он слишком тёмный: тогда название пишется текстом.
    static func logo(_ path: String?) async -> UIImage? {
        guard let path, let data = await data(path, .w500) else { return nil }
        return await Task.detached(priority: .utility) { () -> UIImage? in
            guard let image = downsample(data, maxPixel: 700), !isTooDark(image) else { return nil }
            return UIImage(cgImage: image)
        }.value
    }

    private static func data(_ path: String, _ size: TMDBImage.Size) async -> Data? {
        guard let url = TMDBImage.url(path, size) else { return nil }
        let request = URLRequest(url: url, timeoutInterval: 15)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return data
    }

    private static func downsample(_ data: Data, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Центр самого заметного места на кадре; если распознать не вышло, середина.
    private static func focusX(_ image: CGImage) -> CGFloat {
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        guard let box = request.results?.first?.salientObjects?.max(by: { $0.confidence < $1.confidence })?.boundingBox
        else { return 0.5 }
        return box.midX
    }

    /// Почти чёрный логотип. Смотрим на самый сильный канал каждой точки, а не на «яркость для глаза»:
    /// насыщенные красные и синие надписи на тёмном видны, хотя по яркости считались бы тёмными.
    static func isTooDark(_ image: CGImage) -> Bool {
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return false }
        var value = 0.0
        var alpha = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            // Цвета уже умножены на прозрачность, поэтому делим сумму на сумму прозрачности.
            value += Double(max(pixels[i], pixels[i + 1], pixels[i + 2]))
            alpha += Double(pixels[i + 3])
        }
        return alpha > 0 && value / alpha < 0.3
    }
}
