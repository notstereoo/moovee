import SwiftUI

/// Компактная строка фильма: маленькая обложка и название (плюс год), без кнопок. Для длинных списков.
struct CompactMovieRow: View {
    let movie: Movie
    /// Внутри `List` ссылка прячется под строкой — без шеврона, который List рисует у NavigationLink.
    var inList = false
    var linked = true

    var body: some View {
        if inList {
            row.background {
                if linked { NavigationLink(value: movie) { EmptyView() }.opacity(0) }
            }
        } else if linked {
            NavigationLink(value: movie) { row }.buttonStyle(.plain)
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 14) {
            PosterImage(path: movie.posterPath, title: movie.title, size: .w185)
                .frame(width: 46)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(movie.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                if let year = movie.year { Text(year).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
