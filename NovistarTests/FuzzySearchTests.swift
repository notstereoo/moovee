import XCTest

@testable import Novistar

final class FuzzyMatchTests: XCTestCase {
    func testMisspellingsAndByEarSpellingsMatch() {
        for (query, name) in [
            ("Shvarceneger", "Arnold Schwarzenegger"), ("Шварценеггер", "Arnold Schwarzenegger"),
            ("Дикаприо", "Leonardo DiCaprio"), ("Киану Ривз", "Keanu Reeves"), ("Брэд Пит", "Brad Pitt"),
            ("Скарлет Йохансон", "Scarlett Johansson"), ("intersteller", "Interstellar"), ("интерстелар", "Interstellar"),
            ("dark night", "The Dark Knight"), ("braking bad", "Breaking Bad"),
        ] {
            XCTAssertGreaterThanOrEqual(FuzzyMatch.score(query, name), FuzzyMatch.threshold, "\(query) → \(name)")
        }
    }

    func testUnrelatedNamesDoNotMatch() {
        for (query, name) in [
            ("Дикаприо", "Tom Hanks"), ("interstellar", "Inception"), ("Brad Pitt", "Meryl Streep"), ("matrix", "Titanic"),
        ] {
            XCTAssertLessThan(FuzzyMatch.score(query, name), FuzzyMatch.threshold, "\(query) → \(name)")
        }
    }

    func testVariantsOfferSingleWordsAndOtherSpellings() {
        let variants = FuzzyMatch.variants(of: "Арнольд Шварценегер")
        XCTAssertTrue(variants.contains("arnold"))
        XCTAssertTrue(variants.contains("schwa"))
        XCTAssertLessThanOrEqual(variants.count, 14)
    }
}

final class FuzzyCatalogTests: XCTestCase {
    /// Как настоящий каталог: находит только по точному началу слова.
    private struct Exact: MovieCatalog {
        var isConfigured: Bool { true }
        static let titles = ["Interstellar", "Inception", "Titanic"]
        func search(query: String, page: Int) async throws -> MoviePage {
            let q = query.lowercased()
            let found = Self.titles.enumerated().filter { $0.element.lowercased().hasPrefix(q) }.map {
                Movie(
                    id: $0.offset + 1, title: $0.element, overview: nil, posterPath: nil, backdropPath: nil,
                    releaseDate: nil, voteAverage: nil, runtime: nil, genres: nil)
            }
            return MoviePage(page: 1, results: found, totalPages: 1)
        }
        func trending(page: Int) async throws -> MoviePage { try await search(query: "", page: page) }
        func details(id: Int) async throws -> Movie { throw TMDBError.badResponse }
    }

    func testTypoStillFindsTheMovie() async throws {
        let page = try await FuzzyCatalog(base: Exact()).search(query: "intersteler", page: 1)
        XCTAssertEqual(page.results.map(\.title), ["Interstellar"])
    }

    func testNothingSimilarStaysEmpty() async throws {
        let page = try await FuzzyCatalog(base: Exact()).search(query: "qwzxkjh", page: 1)
        XCTAssertTrue(page.results.isEmpty)
    }
}
