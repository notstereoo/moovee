import SwiftUI

/// Шапка страницы фильма: широкий кадр, внизу затухает в фон; при протягивании вниз увеличивается.
struct DetailHeader: View {
    /// Пусто, пока кадр не выбран: тогда показывается ровный фон.
    let path: String?
    static let scrollSpace = "movieScroll"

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
                        LinearGradient(
                            stops: [
                                .init(color: Color(.systemBackground).opacity(0.0), location: 0.0),
                                .init(color: Color(.systemBackground).opacity(0.0), location: 0.5),
                                .init(color: Color(.systemBackground).opacity(0.7), location: 0.82),
                                .init(color: Color(.systemBackground), location: 1.0),
                            ], startPoint: .top, endPoint: .bottom)
                    }
                    .frame(width: geo.size.width, height: geo.size.height + pulled)
                    .clipShape(Rectangle())
                    .offset(y: -pulled)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Шапка профиля человека: вертикальное фото во всю ширину чуть ниже середины экрана, сверху лёгкое затемнение,
/// снизу уход в чёрный. При протягивании вниз фото приближается, чёрной полоски сверху нет.
struct PersonHeader: View {
    let url: URL
    static let scrollSpace = "personScroll"

    var body: some View {
        Color.clear
            .containerRelativeFrame(.vertical) { height, _ in height * 0.64 }
            .overlay {
                GeometryReader { geo in
                    let size = geo.size
                    let pulled = max(0, geo.frame(in: .named(Self.scrollSpace)).minY)
                    RemoteImage(url: url) { Color(white: 0.1) }
                        // Кадр прижат к верху: голова не обрезается.
                        .frame(width: size.width, height: size.height, alignment: .top)
                        .clipped()
                        .overlay(alignment: .top) {
                            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: size.height * 0.3)
                        }
                        .overlay {
                            LinearGradient(
                                stops: [
                                    .init(color: .black.opacity(0), location: 0.55),
                                    .init(color: .black.opacity(0.4), location: 0.73),
                                    .init(color: .black.opacity(0.85), location: 0.88),
                                    .init(color: .black, location: 1),
                                ], startPoint: .top, endPoint: .bottom)
                        }
                        // Растёт от нижнего края ровно на столько, на сколько оттянули.
                        .scaleEffect(1 + pulled / max(size.height, 1), anchor: .bottom)
                }
            }
            .accessibilityHidden(true)
    }
}
