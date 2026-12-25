import SwiftUI

/// Фильтры «All Saved», «Watched» и подборки: те же ручки, что в Discovery, на обычном системном фоне.
struct SavedFilterSheet: View {
    @State var filter: SavedFilter
    /// Фильмы открытого списка (уже с учётом «All / Movies / Series»): из них жанры, годы и счётчик.
    let items: [CollectionItem]
    let onApply: (SavedFilter) -> Void
    @Environment(\.dismiss) private var dismiss

    private static let lengths: [Int?] = [nil, 90, 120, 180]
    private static let added: [Int?] = [nil, 7, 30, 365]

    private var yearBounds: ClosedRange<Int> {
        let years = items.compactMap { $0.year.flatMap { Int($0.prefix(4)) } }
        let current = Calendar.current.component(.year, from: .now)
        let low = years.min() ?? 1950
        return low...max(years.max() ?? current, low + 1)
    }

    /// Жанры, которые есть в списке, частые первыми.
    private var genres: [String] {
        var counts: [String: Int] = [:]
        for item in items {
            for genre in item.genres.split(separator: "|") { counts[String(genre), default: 0] += 1 }
        }
        for genre in filter.genres where counts[genre] == nil { counts[genre] = 0 }
        return counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    var body: some View {
        let bounds = yearBounds
        let count = items.filter { filter.matches($0) }.count
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    section("Genres", value: filter.genres.isEmpty ? anyText : String(localized: "\(filter.genres.count) selected")) {
                        if genres.isEmpty {
                            Text("Genres are still loading").font(.footnote).foregroundStyle(.secondary)
                        } else {
                            FlowLayout(spacing: 8) { ForEach(genres, id: \.self) { genrePill($0) } }
                        }
                    }
                    section("Release years", value: yearsText(bounds)) {
                        YearRangeSlider(
                            from: Binding(
                                get: { Double(filter.yearFrom ?? bounds.lowerBound) },
                                set: {
                                    let year = Int($0.rounded())
                                    filter.yearFrom = year <= bounds.lowerBound ? nil : year
                                }),
                            to: Binding(
                                get: { Double(filter.yearTo ?? bounds.upperBound) },
                                set: {
                                    let year = Int($0.rounded())
                                    filter.yearTo = year >= bounds.upperBound ? nil : year
                                }),
                            bounds: Double(bounds.lowerBound)...Double(bounds.upperBound))
                    }
                    section("Rating", value: filter.minRating > 0 ? "\(Int(filter.minRating))+" : anyText) {
                        StarRatingPicker(rating: $filter.minRating) { _, _ in
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    }
                    section("Length", value: nil) {
                        StepSlider(
                            index: Binding(
                                get: { Self.lengths.firstIndex(of: filter.maxRuntime) ?? 0 },
                                set: { filter.maxRuntime = Self.lengths[$0] }),
                            labels: [anyText, String(localized: "90 min"), String(localized: "2 hours"), String(localized: "3 hours")])
                    }
                    section("Added", value: nil) {
                        StepSlider(
                            index: Binding(
                                get: { Self.added.firstIndex(of: filter.addedWithinDays) ?? 0 },
                                set: { filter.addedWithinDays = Self.added[$0] }),
                            labels: [String(localized: "Any time"), String(localized: "Week"), String(localized: "Month"), String(localized: "Year")])
                    }
                }
                .padding(20)
            }
            .background(Color(.systemBackground))
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") { filter = SavedFilter() }.foregroundStyle(.secondary).disabled(!filter.isActive)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    onApply(filter)
                    dismiss()
                } label: {
                    Text("Show \(filmsText(count))").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                }
                .buttonStyle(.primary)
                .padding(.horizontal, 20).padding(.vertical, 8)
                .background(Color(.systemBackground))
            }
        }
        .presentationBackground(Color(.systemBackground))
    }

    private var anyText: String { String(localized: "Any") }

    private func yearsText(_ bounds: ClosedRange<Int>) -> String {
        filter.yearFrom == nil && filter.yearTo == nil
            ? anyText : "\(filter.yearFrom ?? bounds.lowerBound) – \(filter.yearTo ?? bounds.upperBound)"
    }

    private func section<Content: View>(
        _ title: LocalizedStringKey, value: String?, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if let value { Text(value).font(.subheadline).foregroundStyle(.secondary) }
            }
            content()
        }
    }

    private func genrePill(_ name: String) -> some View {
        let on = filter.genres.contains(name)
        let id = (DiscoverOptions.movieGenres + DiscoverOptions.seriesGenres).first { $0.name == name }?.id
        return Button {
            if on { filter.genres.remove(name) } else { filter.genres.insert(name) }
        } label: {
            HStack(spacing: 4) {
                Text(DiscoverOptions.genreEmoji(id: id ?? 0))
                Text(name).font(.footnote.weight(.semibold))
            }
            .padding(.horizontal, 12).frame(height: 34)
            .foregroundStyle(on ? Color(.systemBackground) : .primary)
            .background(on ? Color.primary : Color.primary.opacity(0.09), in: Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
