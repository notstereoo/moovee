import SwiftUI

/// Личная системная подборка («Watch later», «Watched»): прозрачный блок без цвета. Слева стопка последних
/// добавленных фильмов (до пяти) со свечением, справа название со стрелкой; нажатие открывает список.
struct WatchLaterBlock: View {
    let collection: MovieCollection
    var title: LocalizedStringKey = "Watch later"
    var emptyText: LocalizedStringKey = "Movies you save for later"
    var symbol = "clock"

    var body: some View {
        NavigationLink(value: collection) {
            HStack(spacing: 18) {
                if collection.items.isEmpty {
                    Image(systemName: symbol)
                        .font(.title)
                        .foregroundStyle(.secondary)
                        .frame(width: 72, height: 56)
                } else {
                    CoverStack(collection: collection, mainWidth: 72, glow: true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title3.bold())
                    Text(collection.items.isEmpty ? emptyText : LocalizedStringKey(filmsText(collection.items.count)))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.primary.opacity(0.14)))
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// «Watched» в профиле и на вкладке Collections.
struct WatchedBlock: View {
    let collection: MovieCollection

    var body: some View {
        WatchLaterBlock(
            collection: collection, title: "Watched", emptyText: "Movies you have already seen", symbol: "eye")
    }
}
