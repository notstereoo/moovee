#if DEBUG
    import Foundation
    import SwiftData
    import UIKit

    /// Режим `-uitest`: чистое хранилище в памяти и детерминированный каталог без сети.
    /// Нужен только для UI-тестов, в Release-сборку не попадает.
    enum UITestSupport {
        static var isActive: Bool { ProcessInfo.processInfo.arguments.contains("-uitest") }

        @MainActor
        static func makeDependencies() throws -> (ModelContainer, AppDependencies) {
            let container = try AppSchema.makeContainer(inMemory: true)
            let deps = AppDependencies.local(
                context: container.mainContext, catalog: UITestCatalog(), secrets: InMemorySecretStore())
            return (container, deps)
        }
    }

    struct UITestCatalog: MovieCatalog {
        var isConfigured: Bool { true }

        private static let movies: [Movie] = [
            (603, "The Matrix", "1999"), (278, "The Shawshank Redemption", "1994"), (238, "The Godfather", "1972"),
        ].map {
            Movie(
                id: $0.0, title: $0.1, overview: "Description of \"\($0.1)\".", posterPath: nil, backdropPath: nil,
                releaseDate: $0.2, voteAverage: 8.0, runtime: 120, genres: nil)
        }

        func trending(page: Int) async throws -> MoviePage {
            MoviePage(page: page, results: Self.movies, totalPages: 1)
        }

        func search(query: String, page: Int) async throws -> MoviePage {
            let found = Self.movies.filter { $0.title.localizedCaseInsensitiveContains(query) }
            return MoviePage(page: page, results: found, totalPages: 1)
        }

        func details(id: Int) async throws -> Movie {
            guard let movie = Self.movies.first(where: { $0.id == id }) else { throw TMDBError.badResponse }
            return movie
        }
    }

    /// Режим `-preview`: чистое хранилище, настоящий каталог и готовый вошедший пользователь с фото, подписками и лайками.
    /// Нужен только для просмотра интерфейса на симуляторе.
    enum PreviewSupport {
        static var isActive: Bool { ProcessInfo.processInfo.arguments.contains("-preview") }

        @MainActor
        static func makeDependencies() throws -> (ModelContainer, AppDependencies) {
            let container = try AppSchema.makeContainer(inMemory: true)
            let context = container.mainContext
            DemoSeeder.seedIfNeeded(context)
            EditorialSeeder.seedIfNeeded(context)
            let deps = AppDependencies.local(context: context, secrets: InMemorySecretStore())
            try deps.session.register(username: "timofey", password: "password123")
            let me = try XCTUnwrapLike(deps.session.currentUser)

            let avatar = gradientImage(size: CGSize(width: 512, height: 512), colors: [.systemOrange, .systemRed])
            try deps.session.updateProfile(
                ProfileEdit(
                    displayName: "Timofey", bio: "Movie nights, slow cinema and neon. Always up for a recommendation.",
                    isPrivate: false,
                    avatar: ImageProcessing.avatarJPEG(from: avatar).map(ImageChange.set) ?? .keep,
                    poster: .set(
                        BannerChoice(
                            movieID: 603, title: "The Matrix", backdropPath: "/fNG7i7RqMErkcqhohV2a6cV1Ehy.jpg",
                            posterPath: "/f89U3ADr1oiB1s9GkdPOEpXUk5H.jpg"))))

            func movie(_ id: Int, _ title: String, _ year: String) -> Movie {
                Movie(
                    id: id, title: title, overview: nil, posterPath: nil, backdropPath: nil, releaseDate: year,
                    voteAverage: nil, runtime: nil, genres: nil)
            }
            let neon = try deps.collections.create(
                title: "Late night neon",
                details:
                    "Rain, synths and glowing signs. A long, slow walk through neon-lit streets after midnight: lonely androids, quiet drives, city lights reflected in puddles, and soundtracks that stay with you for weeks after the credits roll.",
                isPublic: true, as: me)
            for m in [
                movie(335984, "Blade Runner 2049", "2017"), movie(64690, "Drive", "2011"), movie(152601, "Her", "2013"),
                movie(496243, "Parasite", "2019"), movie(244786, "Whiplash", "2014"), movie(329865, "Arrival", "2016"),
            ] {
                try deps.collections.add(m, to: neon, as: me)
            }
            try deps.collections.setTheme("plum", of: neon, as: me)
            let cozy = try deps.collections.create(
                title: "Cozy evening", details: "Warm and beautiful.", isPublic: true, as: me)
            for m in [movie(129, "Spirited Away", "2001"), movie(120467, "The Grand Budapest Hotel", "2014")] {
                try deps.collections.add(m, to: cozy, as: me)
            }
            try deps.collections.setTheme("forest", of: cozy, as: me)
            let thrillers = try deps.collections.create(
                title: "Weekend thrillers", details: "Tension you can cut with a knife.", isPublic: true, as: me)
            for m in [movie(496243, "Parasite", "2019"), movie(329865, "Arrival", "2016")] {
                try deps.collections.add(m, to: thrillers, as: me)
            }
            try deps.collections.setTheme("ember", of: thrillers, as: me)
            let anime = try deps.collections.create(
                title: "Animation night", details: "Hand-drawn worlds.", isPublic: true, as: me)
            try deps.collections.add(movie(129, "Spirited Away", "2001"), to: anime, as: me)
            try deps.collections.setTheme("ocean", of: anime, as: me)
            for m in [movie(496243, "Parasite", "2019"), movie(244786, "Whiplash", "2014"), movie(129, "Spirited Away", "2001")] {
                try deps.favorites.add(m, as: me)
            }
            func title(_ id: Int, _ name: String, _ year: String, _ poster: String) -> Movie {
                Movie(
                    id: id, title: name, overview: nil, posterPath: poster, backdropPath: nil, releaseDate: year,
                    voteAverage: nil, runtime: nil, genres: nil)
            }
            for m in [
                title(27205, "Inception", "2010", "/xlaY2zyzMfkhk0HSC5VUwzoZPU1.jpg"),
                title(157336, "Interstellar", "2014", "/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg"),
                title(-1396, "Breaking Bad", "2008", "/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg"),
                title(-95396, "Severance", "2022", "/pPHpeI2X1qEd1CS1SeyrdhZ4qnT.jpg"),
            ] { try? deps.favorites.add(m, as: me) }
            let later = deps.collections.watchLater(of: me)
            for m in [
                title(335984, "Blade Runner 2049", "2017", "/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg"),
                title(155, "The Dark Knight", "2008", "/qJ2tW6WMUDux911r6m7haRef0WH.jpg"),
                title(680, "Pulp Fiction", "1994", "/d5iIlFn5s0ImszYzBPb8JPIfbXD.jpg"),
            ] { try? deps.collections.add(m, to: later, as: me) }
            let actors: [(Int, String, String)] = [
                (6193, "Leonardo DiCaprio", "/wo2hJpn04vbtmh0B9utCFdsQhxM.jpg"),
                (1245, "Scarlett Johansson", "/2I2xAQmL87k5YswCnc4vHjpXxE0.jpg"),
                (17419, "Bryan Cranston", "/7Jahy5LZX2Fo8fGJltMreAI49hC.jpg"),
                (2524, "Tom Hardy", "/d81K0RH8UX7tZj49tZaQhZ9ewH.jpg"),
                (1136406, "Tom Holland", "/xKBAaPIa1c7tzZD3Y0MhBLv4hPE.jpg"),
            ]
            for a in actors { try? deps.people.setFavorite(true, PersonRef(id: a.0, name: a.1, profilePath: a.2), role: .actor, as: me) }
            let directors: [(Int, String, String)] = [
                (525, "Christopher Nolan", "/xuAIuYSmsUzKlUMBFGVZaWsY3DZ.jpg"),
                (138, "Quentin Tarantino", "/1gjcpAa99FAOWGnrUvHEXXsRs7o.jpg"),
                (1032, "Martin Scorsese", "/g3DjfKsgZQWZiw30I20hZVk1oMX.jpg"),
                (7467, "David Fincher", "/tpEczFclQZeKAiCeKZZ0adRvtfz.jpg"),
            ]
            for d in directors { try? deps.people.setFavorite(true, PersonRef(id: d.0, name: d.1, profilePath: d.2), role: .director, as: me) }
            _ = try deps.reviews.save(
                movie: movie(496243, "Parasite", "2019"), rating: 9, text: "Go in knowing nothing. Worth every hype.",
                as: me)

            let users = try context.fetch(FetchDescriptor<UserAccount>())
            if let anna = users.first(where: { $0.username == "anna_films" }),
                let max = users.first(where: { $0.username == "max_cinema" })
            {
                try deps.social.follow(max, as: me)
                try deps.social.follow(anna, as: me)
                try deps.social.follow(me, as: max)  // Max и я — друзья
                try deps.social.follow(me, as: anna)
                try deps.social.follow(me, as: users.first(where: { $0.isDemo })!)
                // Отметки подписок для плашки на странице тайтла.
                let inception = title(27205, "Inception", "2010", "/xlaY2zyzMfkhk0HSC5VUwzoZPU1.jpg")
                try? deps.favorites.add(inception, as: anna)
                _ = try? deps.reviews.save(movie: inception, rating: 9, text: "The hallway fight alone is worth it.", as: anna)
                try? deps.collections.add(inception, to: deps.collections.watched(of: max), as: max)
                _ = try? deps.reviews.save(movie: inception, rating: 8, text: "", as: max)
                for c in max.collections.prefix(1) + anna.collections.filter({ $0.isPublic }).prefix(1) {
                    try deps.social.setSaved(true, c, as: me)
                }
            }
            return (container, deps)
        }

        private static func XCTUnwrapLike<T>(_ value: T?) throws -> T {
            guard let value else { throw AuthError.storage }
            return value
        }

        private static func gradientImage(size: CGSize, colors: [UIColor]) -> Data {
            UIGraphicsImageRenderer(size: size).pngData { ctx in
                let cg = ctx.cgContext
                let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: [0, 1])!
                cg.drawLinearGradient(
                    gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
                UIColor.white.withAlphaComponent(0.18).setFill()
                cg.fillEllipse(in: CGRect(x: size.width * 0.55, y: -size.height * 0.3, width: size.height * 1.2, height: size.height * 1.2))
            }
        }
    }

    /// Режим `-preview-crop-avatar` / `-preview-crop-banner`: сразу показывает экран кадрирования на тестовой картинке.
    enum CropPreviewSupport {
        static var kind: CropRequest.Kind? {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-preview-crop-avatar") { return .avatar }
            if args.contains("-preview-crop-banner") { return .banner }
            return nil
        }

        static func sampleImage() -> UIImage {
            let size = CGSize(width: 1600, height: 1000)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
                let cg = ctx.cgContext
                let colors = [UIColor.systemTeal, UIColor.systemIndigo, UIColor.systemPink, UIColor.systemOrange]
                for (i, color) in colors.enumerated() {
                    color.setFill()
                    cg.fill(CGRect(x: size.width / 4 * CGFloat(i), y: 0, width: size.width / 4, height: size.height))
                }
                UIColor.white.setFill()
                cg.fillEllipse(in: CGRect(x: 560, y: 220, width: 480, height: 480))
                UIColor.black.setFill()
                cg.fillEllipse(in: CGRect(x: 650, y: 360, width: 90, height: 90))
                cg.fillEllipse(in: CGRect(x: 860, y: 360, width: 90, height: 90))
                cg.fill(CGRect(x: 690, y: 560, width: 220, height: 30))
            }
        }
    }
#endif
