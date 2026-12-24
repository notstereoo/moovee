import SwiftData
import SwiftUI

func userMessage(for error: Error) -> String {
    if let e = error as? LocalizedError, let d = e.errorDescription { return d }
    return error.localizedDescription
}

func filmsText(_ n: Int) -> String { n == 1 ? "1 film" : "\(n) films" }

// MARK: - Каталог в Environment

private struct CatalogKey: EnvironmentKey {
    static let defaultValue: any MovieCatalog = TMDBClient(apiKey: "")
}
extension EnvironmentValues {
    var catalog: any MovieCatalog {
        get { self[CatalogKey.self] }
        set { self[CatalogKey.self] = newValue }
    }
}

extension View {
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert(
            "Error",
            isPresented: Binding(
                get: { message.wrappedValue != nil },
                set: { if !$0 { message.wrappedValue = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }

    /// Навигация к фильму, подборке и профилю — подключается один раз на NavigationStack.
    func appDestinations() -> some View {
        navigationDestination(for: Movie.self) { MovieDetailView(movie: $0) }
            .navigationDestination(for: MovieCollection.self) { CollectionDetailView(collection: $0) }
            .navigationDestination(for: MovieReviewsRoute.self) { MovieReviewsView(movie: $0.movie) }
            .navigationDestination(for: SeasonRoute.self) { SeasonDetailView(route: $0) }
            .navigationDestination(for: ListRoute.self) { SourceListView(route: $0) }
            .navigationDestination(for: MovieGridRoute.self) { MovieGridView(route: $0) }
            .navigationDestination(for: TitleCollectionsRoute.self) { TitleCollectionsView(movie: $0.movie) }
            .navigationDestination(for: CuratedRoute.self) { CuratedListView(series: $0.series) }
            .navigationDestination(for: CommunityRoute.self) { _ in CommunityListView() }
            .navigationDestination(for: ForYouCollectionsRoute.self) { _ in ForYouCollectionsView() }
            .navigationDestination(for: RecommendationRoute.self) { RecommendationListView(route: $0) }
            .navigationDestination(for: PersonRef.self) { PersonView(ref: $0) }
            .navigationDestination(for: CreditsRoute.self) { CreditsListView(route: $0) }
            .navigationDestination(for: PersonFilmsRoute.self) { PersonFilmsView(route: $0) }
            .navigationDestination(for: UserAccount.self) { ProfileView(user: $0) }
            .navigationDestination(for: UserRoute.self) { UserLoaderView(route: $0) }
            .navigationDestination(for: ProfileRoute.self) { route in
                switch route {
                case .favorites(let user): FavoritesView(user: user)
                case .favoritePeople(let user, let role): FavoritePeopleView(user: user, role: role)
                case .followList(let user, let kind): FollowListView(user: user, kind: kind)
                case .collections(let user): CollectionsListView(user: user)
                case .reviews(let user): ReviewsListView(user: user)
                }
            }
    }
}

// MARK: - Кнопки

/// Главная кнопка экрана: залита основным цветом (белая в тёмной теме, чёрная в светлой). Вместо
/// `.borderedProminent`: у того подпись всегда белая и на белой заливке пропадает.
struct PrimaryButtonStyle: ButtonStyle {
    var dimmed = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        let large = controlSize == .large
        configuration.label
            .font(large ? .body.weight(.semibold) : .subheadline.weight(.semibold))
            .foregroundStyle(dimmed ? Color.primary : Color(.systemBackground))
            .padding(.horizontal, large ? 20 : 14)
            .padding(.vertical, large ? 14 : 8)
            .background(dimmed ? Color.primary.opacity(0.14) : Color.primary, in: Capsule())
            .contentShape(Capsule())
            .opacity(!isEnabled ? 0.35 : configuration.isPressed ? 0.75 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

// MARK: - Изображения

struct PosterImage: View {
    let path: String?
    let title: String
    var size: TMDBImage.Size = .w342
    var ratio: CGFloat = 1.5  // высота / ширина

    var body: some View {
        Color(.secondarySystemBackground)
            .aspectRatio(1 / ratio, contentMode: .fit)
            .overlay {
                if let url = TMDBImage.url(path, size) {
                    // Пока грузится нужный размер, показываем уже загруженный — без серой заглушки.
                    RemoteImage(url: url) {
                        if let image = ImageCache.shared.cachedPoster(path) {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            Color(.secondarySystemBackground)
                        }
                    }
                } else {
                    placeholder
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Poster: \(title)")
    }

    private var placeholder: some View {
        VStack(spacing: 6) {
            Image(systemName: "film").font(.title2)
            Text(title).font(.caption).multilineTextAlignment(.center).padding(.horizontal, 6)
        }
        .foregroundStyle(.secondary)
    }
}

struct AvatarView: View {
    let name: String
    var imageData: Data?
    var url: URL?
    var size: CGFloat = 44

    init(name: String, imageData: Data? = nil, url: URL? = nil, size: CGFloat = 44) {
        self.name = name
        self.imageData = imageData
        self.url = url
        self.size = size
    }

    init(user: UserAccount, size: CGFloat = 44) {
        self.init(name: user.shownName, imageData: user.avatarData, size: size)
    }

    var body: some View {
        Group {
            if let imageData, let image = UIImage(data: imageData) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                RemoteImage(url: url) {
                    Circle()
                        .fill(ProfileColors.color(for: name))
                        .overlay(
                            Text(String(name.prefix(1)).uppercased())
                                .font(.system(size: size * 0.45, weight: .semibold))
                                .foregroundStyle(.white)
                        )
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// Цвета-заглушки для профиля без фото: стабильно зависят от имени.
enum ProfileColors {
    static func hue(for name: String) -> Double {
        Double(name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % 360 }) / 360
    }

    static func color(for name: String, brightness: Double = 0.75, shift: Double = 0) -> Color {
        Color(hue: (hue(for: name) + shift).truncatingRemainder(dividingBy: 1), saturation: 0.45, brightness: brightness)
    }
}

struct SkeletonGrid: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 16) {
            ForEach(0..<9, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
                    .aspectRatio(1 / 1.5, contentMode: .fit)
            }
        }
        .padding(.horizontal, 12)
        .opacity(dim ? 0.5 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

struct ErrorStateView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Could not load", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Retry", action: retry).buttonStyle(.primary)
        }
    }
}

struct TMDBAttribution: View {
    var body: some View {
        VStack(spacing: 4) {
            Text(
                "Movie data provided by TMDB. This app uses the TMDB API but is not endorsed or certified by TMDB."
            )
            .font(.caption2)
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            Link("themoviedb.org", destination: URL(string: "https://www.themoviedb.org")!)
                .font(.caption2)
        }
        .padding()
    }
}

/// Пользователь из поиска: сначала подгружается с сервера, затем открывается обычный профиль.
struct UserRoute: Hashable { let id: UUID }

struct UserLoaderView: View {
    let route: UserRoute
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.modelContext) private var modelContext
    @State private var user: UserAccount?
    @State private var failure: String?
    @State private var attempt = 0

    var body: some View {
        ZStack {
            if let user {
                ProfileView(user: user)
            } else if let failure {
                ErrorStateView(message: failure) { attempt += 1 }
            } else {
                ProgressView()
            }
        }
        .task(id: attempt) {
            failure = nil
            do {
                if let directory = dependencies.directory {
                    user = try await directory.sync(userID: route.id)
                } else {
                    let id = route.id
                    user = try modelContext.fetch(FetchDescriptor<UserAccount>(predicate: #Predicate { $0.id == id })).first
                }
                if user == nil { failure = String(localized: "Profile unavailable") }
            } catch {
                failure = userMessage(for: error)
            }
        }
    }
}

/// Экраны, открываемые из профиля.
enum ProfileRoute: Hashable {
    case favorites(UserAccount)
    case favoritePeople(UserAccount, PersonRole)
    case followList(UserAccount, FollowListViewModel.Kind)
    case collections(UserAccount)
    case reviews(UserAccount)
}

/// Баннер профиля. Картинка лежит поверх прозрачной подложки, поэтому не раздувает раскладку.
/// С `stretches` при оттягивании списка вниз баннер приближается (как в X), а не уезжает вниз.
struct ProfileBanner: View {
    /// Широкий кадр выбранного фильма (или постер, если кадра нет). Пусто — цветной градиент.
    let imagePath: String?
    let seed: String
    var height: CGFloat = 250
    var stretches = false
    static let scrollSpace = "profileScroll"
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if stretches {
            GeometryReader { geo in
                let pulled = max(0, geo.frame(in: .named(Self.scrollSpace)).minY)
                artwork
                    .frame(width: geo.size.width, height: height + pulled)
                    .offset(y: -pulled)
            }
            .frame(height: height)
            .accessibilityHidden(true)
        } else {
            artwork
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .accessibilityHidden(true)
        }
    }

    /// Картинка. В тёмной теме внизу плавно уходит в цвет фона; в светлой белый фейд плохо смотрится на тёмных баннерах, поэтому там баннер обрезан резко.
    private var artwork: some View {
        Color.clear
            .overlay {
                if let url = TMDBImage.url(imagePath, .w780) {
                    RemoteImage(url: url) { fallback }
                } else {
                    fallback
                }
            }
            .overlay {
                if colorScheme == .dark {
                LinearGradient(
                    stops: [
                        .init(color: Color(.systemBackground).opacity(0), location: 0),
                        .init(color: Color(.systemBackground).opacity(0), location: 0.5),
                        .init(color: Color(.systemBackground).opacity(0.7), location: 0.82),
                        .init(color: Color(.systemBackground), location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
            }
            .clipped()
    }

    private var fallback: some View {
        LinearGradient(
            colors: [
                ProfileColors.color(for: seed, brightness: 0.55),
                ProfileColors.color(for: seed, brightness: 0.35, shift: 0.08),
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Мягкий верх экрана: вместо резкой границы под заголовком контент плавно уходит в размытие.
/// Размытие прозрачное, без белой «дымки»: это настоящий блюр без цветной подложки, затухающий книзу.
struct SoftTopEdge: ViewModifier {
    /// Прозрачность размытия (0 — не видно) и его высота; по умолчанию размытие всегда включено.
    var strength: CGFloat = 1
    var height: CGFloat = 150

    func body(content: Content) -> some View {
        content
            .toolbarBackground(.hidden, for: .navigationBar)
            .modifier(HideSystemTopEdge())
            .overlay(alignment: .top) {
                ClearBlurView()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black.opacity(0.75), location: 0.35),
                                .init(color: .black.opacity(0.3), location: 0.7),
                                .init(color: .clear, location: 1),
                            ], startPoint: .top, endPoint: .bottom)
                    )
                    .frame(height: height)
                    .opacity(strength)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
            }
    }
}

/// На iOS 26 системный край прокрутки светлой темой даёт белую дымку — вместо него своё прозрачное размытие.
private struct HideSystemTopEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
    }
}

/// Размытие без цветной подложки: блюр включён лишь частично (как кадр анимации), поэтому почти не светлит и не темнит.
private struct ClearBlurView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIVisualEffectView {
        let view = UIVisualEffectView(effect: nil)
        let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { view.effect = UIBlurEffect(style: .regular) }
        animator.pausesOnCompletion = true
        animator.fractionComplete = 0.2
        context.coordinator.animator = animator
        return view
    }

    func updateUIView(_ view: UIVisualEffectView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var animator: UIViewPropertyAnimator?
        deinit { animator?.stopAnimation(true) }
    }
}

extension View {
    func softTopEdge(strength: CGFloat = 1, height: CGFloat = 150) -> some View {
        modifier(SoftTopEdge(strength: strength, height: height))
    }
}

extension View {
    /// Стеклянная капсула (строка поиска): Liquid Glass на iOS 26+, на более ранних — полупрозрачный материал.
    @ViewBuilder
    func glassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: Capsule())
        } else {
            background(.ultraThinMaterial, in: Capsule())
        }
    }

    /// Круглая стеклянная подложка: Liquid Glass на iOS 26+, а на более ранних — полупрозрачный материал.
    @ViewBuilder
    func glassCircle() -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: Circle())
        } else {
            background(.ultraThinMaterial, in: Circle())
        }
    }
}

/// Кнопка сохранения фильма: «+», пока фильм нигде не лежит, и «галочка», если уже сохранён.
/// «+» сразу кладёт фильм в «Saved»; «галочка» или долгое нажатие открывают выбор подборок.
struct SaveMovieButton: View {
    let movie: Movie
    var size: CGFloat = 36
    /// Liquid Glass дорогой для прокрутки; в плотных рядах используем лёгкую подложку.
    var glass = true
    /// Тема листа подборок, если сама кнопка нарисована в другой (на кадре в ленте).
    var sheetScheme: ColorScheme? = nil
    @State private var pressed = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    private var isSaved: Bool {
        _ = dependencies.collections.revision
        guard let me = session.currentUser else { return false }
        return dependencies.collections.isMovieSaved(movie.id, by: me)
    }

    var body: some View {
        let saved = isSaved
        Image(systemName: saved ? "checkmark" : "plus")
            .font((size < 32 ? Font.caption : size < 48 ? Font.subheadline : Font.title3).weight(.bold))
            .foregroundStyle(saved ? Color.black.opacity(0.75) : .primary)
            .frame(width: size, height: size)
            .modifier(SavedFill(saved: saved))
            .modifier(CircleBackdrop(glass: glass))
            .contentTransition(.symbolEffect(.replace))
            .contentShape(Circle())
            .scaleEffect(pressed ? 0.88 : 1)
            .animation(.snappy(duration: 0.2), value: pressed)
            // Не `Button`: у него долгое нажатие заканчивалось бы ещё и обычным.
            .onTapGesture { tap(saved: saved) }
            .onLongPressGesture(minimumDuration: 0.35) {
                openCollections()
            } onPressingChanged: {
                pressed = $0
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(saved ? "Saved. Change collections for \"\(movie.title)\"" : "Save \"\(movie.title)\"")
            .accessibilityAction { tap(saved: saved) }
            .accessibilityAction(named: "Choose collections") { openCollections() }
    }

    private func tap(saved: Bool) {
        if saved {
            SaveFlow.shared.openCollections(for: movie, scheme: sheetScheme ?? colorScheme)
        } else {
            SaveFlow.shared.quickSave(movie, scheme: sheetScheme ?? colorScheme)
        }
    }

    private func openCollections() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        SaveFlow.shared.openCollections(for: movie, scheme: sheetScheme ?? colorScheme)
    }
}

/// Размеры обложки в строке подборки: такие же, как на странице фильма (140 × 210).
enum GlowPoster {
    static let width: CGFloat = 140
}

/// Раскладка «слева направо с переносом»: элементы идут рядами, как слова в тексте.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var centered = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(width: width, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let used = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? used, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX + (centered ? max(0, (bounds.width - row.width) / 2) : 0)
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row {
        var indices: [Int] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row(y: current.y + current.height + spacing)
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}


/// «Сохранено» — приглушённая инверсия: полупрозрачный светлый кружок под тёмной галочкой.
private struct SavedFill: ViewModifier {
    let saved: Bool

    func body(content: Content) -> some View {
        content.background(Color.white.opacity(saved ? 0.5 : 0), in: Circle())
    }
}

private struct CircleBackdrop: ViewModifier {
    let glass: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if glass {
            content.glassCircle()
        } else {
            content.background(.ultraThinMaterial, in: Circle())
        }
    }
}

/// Короткое сообщение внизу экрана: показывается поверх всего приложения и само исчезает через пару секунд.
@MainActor @Observable
final class ToastCenter {
    static let shared = ToastCenter()
    struct Action {
        let title: String
        let run: () -> Void
    }
    private(set) var message: String?
    private(set) var action: Action?
    private var dismissal: Task<Void, Never>?

    /// Каждый показ перезапускает таймер: при серии сохранений подряд подсказка не залипает и исчезает
    /// после последнего. С кнопкой висит дольше, чтобы успеть нажать.
    func show(_ text: String, actionTitle: String? = nil, perform: (() -> Void)? = nil) {
        message = text
        action = actionTitle.flatMap { title in perform.map { Action(title: title, run: $0) } }
        dismissal?.cancel()
        let delay: Duration = .seconds(action == nil ? 2 : 4)
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { self?.dismiss() }
        }
    }

    func dismiss() {
        dismissal?.cancel()
        message = nil
        action = nil
    }
}

struct ToastHost: View {
    var bottom: CGFloat = 100
    private let center = ToastCenter.shared

    var body: some View {
        Group {
            if let message = center.message {
                HStack(spacing: 14) {
                    Text(message).accessibilityAddTraits(.updatesFrequently)
                    if let action = center.action {
                        Button(action.title) { action.run() }
                            .fontWeight(.bold)
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18).padding(.vertical, 11)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.12)))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: center.message)
        .padding(.horizontal, 16)
        .padding(.bottom, bottom)
        .allowsHitTesting(center.action != nil)
    }
}

/// Круглая стеклянная кнопка сохранения подборки: «+» → «галочка», тактильный отклик и подсказка внизу экрана.
struct SaveCollectionButton: View {
    let isSaved: Bool
    var size: CGFloat = 46
    var onToggle: () -> Void

    var body: some View {
        Button {
            let willSave = !isSaved
            onToggle()
            ToastCenter.shared.show(willSave ? String(localized: "Collection saved") : String(localized: "Removed from saved"))
        } label: {
            Image(systemName: isSaved ? "checkmark" : "plus")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(isSaved ? Color.black.opacity(0.75) : .primary)
                .frame(width: size, height: size)
                .modifier(SavedFill(saved: isSaved))
                .glassCircle()
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(trigger: isSaved) { _, saved in saved ? .success : .impact(weight: .light) }
        .accessibilityLabel(isSaved ? "Remove from saved collections" : "Save collection")
    }
}


/// При первом показе лента чуть прокручена, поэтому системная строка поиска свёрнута; она появляется, когда потянуть ленту вниз.
@available(iOS 18.0, *)
private struct StartsBelowSearch18: ViewModifier {
    let offset: CGFloat
    @State private var didStart = false
    @State private var position = ScrollPosition()

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onAppear {
                guard !didStart else { return }
                didStart = true
                position.scrollTo(y: offset)
            }
    }
}

extension View {
    @ViewBuilder func startsBelowSearch(_ offset: CGFloat = 8) -> some View {
        if #available(iOS 18.0, *) {
            modifier(StartsBelowSearch18(offset: offset))
        } else {
            self
        }
    }
}

/// Сообщает, насколько прокручена лента (0 у самого верха).
private struct ReportsScrollDepth: ViewModifier {
    @Binding var depth: CGFloat

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.y + $0.contentInsets.top) } action: { _, new in
                depth = new
            }
        } else {
            content
        }
    }
}

extension View {
    func reportsScrollDepth(_ depth: Binding<CGFloat>) -> some View { modifier(ReportsScrollDepth(depth: depth)) }
}

/// Пока экран открыт, забирает подписки с сервера: новые подписчики появляются без перезахода.
private struct LiveFollows: ViewModifier {
    let me: UUID?
    @Environment(AppDependencies.self) private var dependencies

    func body(content: Content) -> some View {
        content.task(id: me) {
            guard let me, let directory = dependencies.directory else { return }
            var first = true
            while !Task.isCancelled {
                if UIApplication.shared.applicationState == .active {
                    await directory.refreshMyFollows(me: me, allProfiles: first)
                    first = false
                }
                try? await Task.sleep(for: .seconds(8))
            }
        }
    }
}

extension View {
    /// `me` — свой id на своём профиле и списках; `nil` — ничего не опрашивать.
    func keepsFollowsFresh(_ me: UUID?) -> some View { modifier(LiveFollows(me: me)) }
}

/// Переключатель разделов: две «таблетки», выбранная залита (профиль и Collections).
struct PillPicker<Item: Identifiable & Hashable, Title: View>: View {
    @Binding var selection: Item
    let options: [Item]
    @ViewBuilder var title: (Item) -> Title
    /// Только нажатия: выбор, восстановленный программой, не должен вибрировать.
    @State private var taps = 0

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options) { item in
                let on = item == selection
                Button {
                    if item != selection { taps += 1 }
                    withAnimation(.snappy(duration: 0.25)) { selection = item }
                } label: {
                    title(item)
                        .font(.footnote.weight(on ? .bold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .foregroundStyle(on ? Color(.systemBackground) : .primary)
                        .background(on ? Color.primary : Color.primary.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
    }
}

/// Крупный заголовок экрана: лежит в ленте и уезжает вместе с ней (Home, Collections, Feed). Кнопка справа закреплена отдельно (`pinnedButton`).
struct ScreenTitle: View {
    let title: LocalizedStringKey

    var body: some View {
        HStack {
            Text(title).font(.largeTitle.bold())
            Spacer()
        }
        .frame(height: 44)
        // Подгонка под заголовок «Search» на соседней вкладке (он в панели навигации): совпадают левый край и высота букв.
        .padding(.leading, 15.3)
        .padding(.trailing, 16)
        .offset(y: 0.8)
    }
}

/// Круглая стеклянная кнопка в правом верхнем углу экрана: ровно там же, где кнопка в `ScreenHeader` (Home, Collections).
struct HeaderCircleButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage).font(.title2).foregroundStyle(Color.primary)
                .frame(width: 44, height: 44).glassCircle()
        }
        .accessibilityLabel(label)
        .padding(.trailing, 16)
        .padding(.top, 0.3)
    }
}

/// Кнопка в правом верхнем углу, закреплённая на месте: лента с заголовком уезжает, кнопка остаётся.
/// Размытие под ней включается только при прокрутке, чтобы в покое не заходить на заголовок.
private struct PinnedButton<Button: View>: ViewModifier {
    @ViewBuilder var button: () -> Button
    @State private var depth: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .reportsScrollDepth($depth)
            .softTopEdge(strength: min(1, max(0, (depth - 6) / 50)), height: 110)
            .overlay(alignment: .topTrailing) {
                button().padding(.trailing, 16).offset(y: 0.8)
            }
    }
}

extension View {
    func pinnedButton<Button: View>(@ViewBuilder _ button: @escaping () -> Button) -> some View {
        modifier(PinnedButton(button: button))
    }
}

/// Переключатель разделов в виде стеклянной капсулы (вместо системного сегментного): выбранный пункт — светлая капсула,
/// которая плавно переезжает между пунктами.
struct GlassSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    /// Сколько строк может занимать название пункта.
    var lines = 1
    let title: (Value) -> Text
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let isOn = option == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = option }
                } label: {
                    title(option)
                        .font(.subheadline.weight(isOn ? .semibold : .regular))
                        .foregroundStyle(isOn ? Color.primary : Color.secondary)
                        .lineLimit(lines)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: lines > 1 ? 44 : 36)
                        .background {
                            if isOn {
                                Capsule().fill(Color.primary.opacity(0.16))
                                    .matchedGeometryEffect(id: "on", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .glassCapsule()
    }
}

/// Мягкое появление: элемент чуть всплывает и проявляется; `index` задаёт очередь.
struct Appear: ViewModifier {
    var index = 0
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .onAppear {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.86).delay(Double(min(index, 10)) * 0.055)) {
                    shown = true
                }
            }
    }
}
