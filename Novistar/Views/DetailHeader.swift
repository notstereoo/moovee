import SwiftUI

/// Шапка страницы фильма: широкий кадр, внизу затухает в фон; при протягивании вниз увеличивается.
struct DetailHeader: View {
    /// Пусто, пока кадр не выбран: тогда показывается ровный фон.
    let path: String?
    static let scrollSpace = "movieScroll"
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Color.clear
            .aspectRatio(1.2, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let pulled = max(0, geo.frame(in: .named(Self.scrollSpace)).minY)
                    ZStack {
                        if let url = TMDBImage.url(path, .w1280) {
                            RemoteImage(url: url) { Color(.secondarySystemBackground) }
                        } else {
                            Color(.secondarySystemBackground)
                        }
                        // В светлой теме, как в профиле, кадр обрезан резко.
                        if colorScheme == .dark {
                            LinearGradient(
                                stops: [
                                    .init(color: Color(.systemBackground).opacity(0.0), location: 0.0),
                                    .init(color: Color(.systemBackground).opacity(0.0), location: 0.5),
                                    .init(color: Color(.systemBackground).opacity(0.7), location: 0.82),
                                    .init(color: Color(.systemBackground), location: 1.0),
                                ], startPoint: .top, endPoint: .bottom)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height + pulled)
                    .clipShape(Rectangle())
                    .offset(y: -pulled)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Шапка профиля человека: вертикальное фото во всю ширину целиком (пропорции TMDB 2:3), сверху лёгкое затемнение,
/// снизу короткий уход в чёрный, чтобы на крупных портретах был виден подбородок. При протягивании вниз фото приближается, чёрной полоски сверху нет.
struct PersonHeader: View {
    let url: URL
    static let scrollSpace = "personScroll"
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Color.clear
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let size = geo.size
                    let pulled = max(0, geo.frame(in: .named(Self.scrollSpace)).minY)
                    RemoteImage(url: url) { Color(white: 0.1) }
                        // Кадр прижат к верху: голова не обрезается.
                        .frame(width: size.width, height: size.height, alignment: .top)
                        .clipped()
                        // Затемнения только в тёмной теме: в светлой кадр обрезан резко.
                        .overlay {
                            if colorScheme == .dark { shade(height: size.height) }
                        }
                        // Растёт от нижнего края ровно на столько, на сколько оттянули.
                        .scaleEffect(1 + pulled / max(size.height, 1), anchor: .bottom)
                }
            }
            .accessibilityHidden(true)
    }

    private func shade(height: CGFloat) -> some View {
        ZStack(alignment: .top) {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0), location: 0.68),
                    .init(color: .black.opacity(0.42), location: 0.82),
                    .init(color: .black.opacity(0.9), location: 0.93),
                    .init(color: .black, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: height * 0.3)
        }
    }
}

/// Светлая тема на странице фильма: та же обложка во весь экран, сильно размытая. Цвет держится
/// до кнопки трейлера и плавно уходит в белый над описанием.
struct BlurredHeader: View {
    let path: String?
    @State private var loaded: UIImage?
    /// Высота картинки не зависит от блока: когда догружаются жанры и длительность, фон не «плывёт».
    private let imageHeight: CGFloat = 880

    var body: some View {
        GeometryReader { geo in
            let pulled = max(0, geo.frame(in: .named(DetailHeader.scrollSpace)).minY)
            let height = geo.size.height + pulled
            Color(.systemBackground)
                .overlay(alignment: .top) {
                    // Обложка с карточки уже в памяти, поэтому фон есть с первого кадра.
                    if let image = ImageCache.shared.cachedPoster(path) ?? loaded {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: max(imageHeight, height))
                            .scaleEffect(1.3)
                            .blur(radius: 48)
                            .transition(.opacity)
                    }
                }
                // Лёгкая белая вуаль книзу, чтобы тёмный текст читался и на тёмных обложках.
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0), location: 0.45),
                            .init(color: .white.opacity(0.45), location: 0.68),
                            .init(color: .white.opacity(0.55), location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                }
                .frame(width: geo.size.width, height: height)
                .clipped()
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: 0.7),
                            .init(color: .black.opacity(0.75), location: 0.81),
                            .init(color: .black.opacity(0.35), location: 0.91),
                            .init(color: .clear, location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                }
                .offset(y: -pulled)
        }
        .accessibilityHidden(true)
        // Открыли не с карточки (например, по ссылке): грузим и мягко проявляем.
        .task(id: path) {
            guard ImageCache.shared.cachedPoster(path) == nil, let url = TMDBImage.url(path, .w342),
                let image = await ImageCache.shared.load(url)
            else { return }
            withAnimation(.easeIn(duration: 0.3)) { loaded = image }
        }
    }
}
