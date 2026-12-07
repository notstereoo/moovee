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
