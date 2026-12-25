import SwiftUI
import UIKit

/// Вкладка Discover: «что посмотрим сегодня?», затем свайп-карточки фильмов.
struct DiscoverTab: View {
    var body: some View {
        NavigationStack {
            ViewModelHost(make: { $0.makeDiscoverViewModel() }) { DiscoverContent(model: $0) }
                .toolbar(.hidden, for: .navigationBar)
                .appDestinations()
        }
    }
}

private struct DiscoverContent: View {
    @Bindable var model: DiscoverViewModel
    @Environment(AppDependencies.self) private var dependencies
    /// Выбор на старте: переживает уход в колоду и обратно.
    @State private var introFilter = DiscoverFilter()
    @State private var showFilters = false
    @State private var editingIntro = false

    var body: some View {
        // В комнате вкладка занята ей: выйти можно крестиком.
        ZStack {
            if let center = dependencies.rooms, let room = center.room {
                RoomView(center: center, room: room).transition(.opacity)
            } else {
                solo.transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: dependencies.rooms?.room?.id)
    }

    private var solo: some View {
        ZStack {
            switch model.phase {
            case .intro:
                DiscoverIntro(model: model, filter: $introFilter, editing: $editingIntro)
            case .loading:
                DiscoverBackdrop(path: nil)
                ProgressView().controlSize(.large).tint(Color.primary)
            case .swiping:
                DiscoverDeck(model: model)
            case .empty:
                message(
                    "Deck’s empty",
                    "These vibes ran dry. Shake the filters or wipe history.",
                    actions: [
                        ("Tweaks", { showFilters = true }),
                        ("Reset history", { model.resetHistory() }),
                    ]
                )
            case .failed(let text):
                message(
                    "Couldn’t load the deck",
                    text,
                    actions: [("Try again", { model.retry() })]
                )
            }
        }
        // Фильтры, подправленные в колоде, видны и на старте.
        .onChange(of: model.phase) { _, phase in
            if phase == .intro { introFilter = model.filter }
        }
        // Смена «приветствие → колода» без резкой склейки.
        .animation(.easeInOut(duration: 0.35), value: model.phase)
        .overlay(alignment: .topTrailing) {
            if model.phase == .intro {
                HStack(spacing: 0) {
                    HeaderCircleButton(
                        systemImage: introFilter.activeCount > 0
                            ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle",
                        label: "Filters"
                    ) { editingIntro = true }
                    // У кнопки комнат свой отступ от края — он и разделяет кнопки.
                    .padding(.trailing, dependencies.rooms == nil ? 0 : -6)
                    if let center = dependencies.rooms {
                        RoomMenuButton(center: center)
                    }
                }
            }
            if model.phase != .intro {
                HStack(spacing: 10) {
                    if model.phase == .swiping, let movie = model.current {
                        undoButton
                        ShareLink(item: TitleLink.shareText(for: movie), preview: SharePreview(movie.title)) {
                            topIcon("square.and.arrow.up")
                        }
                        .accessibilityLabel("Share")
                    }
                    HeaderCircleButton(systemImage: model.filter.activeCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle", label: "Filters") {
                        showFilters = true
                    }
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if model.phase != .intro {
                Button { model.backToIntro() } label: {
                    Image(systemName: "chevron.left").font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
                        .frame(width: 44, height: 44).glassCircle()
                }
                .padding(.leading, 16).padding(.top, 0.3)
                .accessibilityLabel("Change mood")
            }
        }
        // На стартовом экране заголовок стоит там же, где на других вкладках.
        .safeAreaPadding(.top, model.phase == .intro ? 0 : 16)
        .background(Color.black.ignoresSafeArea())
        .sheet(isPresented: $showFilters) {
            DiscoverFilterSheet(filter: model.filter) { model.apply($0) }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var undoButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.2)) { model.undo() }
        } label: {
            topIcon("arrow.uturn.backward").opacity(model.canUndo ? 1 : 0.35)
        }
        .disabled(!model.canUndo)
        .accessibilityLabel("Undo")
    }

    private func topIcon(_ name: String) -> some View {
        Image(systemName: name).font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
            .frame(width: 44, height: 44).glassCircle()
    }

    private func message(
        _ title: LocalizedStringKey,
        _ text: String,
        actions: [(LocalizedStringKey, () -> Void)]
    ) -> some View {
        ZStack {
            DiscoverBackdrop(path: nil)
            VStack(spacing: 14) {
                Text(title).font(.title3.bold())
                Text(text).font(.subheadline).foregroundStyle(Color.primary.opacity(0.7)).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    ForEach(Array(actions.enumerated()), id: \.offset) { index, item in
                        Button(item.0, action: item.1)
                            .buttonStyle(PrimaryButtonStyle(dimmed: index != 0))
                    }
                }
                .padding(.top, 6)
            }
            .foregroundStyle(Color.primary).padding(32)
        }
    }
}

// MARK: - Фон (Apple Music–style по цвету постера)

struct DiscoverBackdrop: View {
    let path: String?
    @Environment(\.colorScheme) private var colorScheme
    @State private var top = Color(red: 0.18, green: 0.12, blue: 0.28)
    @State private var bottom = Color(red: 0.04, green: 0.04, blue: 0.08)
    @State private var accent = Color(red: 0.35, green: 0.22, blue: 0.45)
    /// После первого кадра можно плавно менять палитру; до этого — без анимации (иначе фон «плывёт»).
    @State private var allowPaletteAnimation = false
    @State private var lastAppliedPath: String?

    var body: some View {
        let dark = colorScheme == .dark
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing)

                // Пятна зафиксированы относительно кадра — не прыгают при смене цвета.
                Circle()
                    .fill(accent.opacity(dark ? 0.45 : 0.35))
                    .frame(width: 320, height: 320)
                    .blur(radius: 80)
                    .position(x: geo.size.width * 0.18, y: geo.size.height * 0.18)
                Circle()
                    .fill(top.opacity(dark ? 0.4 : 0.3))
                    .frame(width: 280, height: 280)
                    .blur(radius: 70)
                    .position(x: geo.size.width * 0.82, y: geo.size.height * 0.42)
                Circle()
                    .fill(bottom.opacity(0.5))
                    .frame(width: 260, height: 260)
                    .blur(radius: 60)
                    .position(x: geo.size.width * 0.35, y: geo.size.height * 0.78)

                if let url = TMDBImage.url(path, .w342) {
                    RemoteImage(url: url) { Color.clear }
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: 55)
                        .saturation(1.35)
                        .opacity(dark ? 0.28 : 0.18)
                        .id(path)
                }

                LinearGradient(
                    colors: dark
                        ? [.black.opacity(0.15), .black.opacity(0.45), .black.opacity(0.78)]
                        : [.white.opacity(0.2), .white.opacity(0.45), .white.opacity(0.72)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { warmPaletteSync() }
        .onChange(of: path) { _, _ in warmPaletteSync() }
        .task(id: "\(path ?? "nil")-\(dark)") {
            await refreshPalette()
        }
    }

    /// Если постер уже в кэше — палитра сразу, без кадра с fallback.
    private func warmPaletteSync() {
        let dark = colorScheme == .dark
        guard let path else {
            if lastAppliedPath != nil || !allowPaletteAnimation {
                apply(PosterPalette.fallback(dark: dark), animated: false)
                lastAppliedPath = nil
            }
            return
        }
        guard lastAppliedPath != path else { return }
        if let image = ImageCache.shared.cachedPoster(path) {
            apply(PosterPalette.extract(from: image, dark: dark), animated: false)
            lastAppliedPath = path
            allowPaletteAnimation = true
        }
    }

    private func refreshPalette() async {
        let dark = colorScheme == .dark
        let next: PosterPalette.Colors
        if let path {
            if let url = TMDBImage.url(path, .w342) {
                _ = await ImageCache.shared.load(url)
            }
            if let image = ImageCache.shared.cachedPoster(path) {
                next = PosterPalette.extract(from: image, dark: dark)
            } else {
                next = PosterPalette.fallback(dark: dark)
            }
        } else {
            next = PosterPalette.fallback(dark: dark)
        }

        if lastAppliedPath == path {
            allowPaletteAnimation = true
            return
        }
        let shouldAnimate = allowPaletteAnimation && lastAppliedPath != nil && path != nil
        lastAppliedPath = path
        apply(next, animated: shouldAnimate)
        allowPaletteAnimation = true
    }

    private func apply(_ palette: PosterPalette.Colors, animated: Bool) {
        if animated {
            withAnimation(.easeInOut(duration: 0.4)) {
                top = palette.top
                bottom = palette.bottom
                accent = palette.accent
            }
        } else {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                top = palette.top
                bottom = palette.bottom
                accent = palette.accent
            }
        }
    }
}

/// Вытягивает 2–3 доминирующих цвета из постера (упрощённый sampling).
private enum PosterPalette {
    struct Colors {
        var top: Color
        var bottom: Color
        var accent: Color
    }

    static func fallback(dark: Bool) -> Colors {
        if dark {
            Colors(
                top: Color(red: 0.18, green: 0.12, blue: 0.28),
                bottom: Color(red: 0.04, green: 0.04, blue: 0.08),
                accent: Color(red: 0.4, green: 0.25, blue: 0.55)
            )
        } else {
            Colors(
                top: Color(red: 0.92, green: 0.88, blue: 0.98),
                bottom: Color(red: 0.98, green: 0.97, blue: 1),
                accent: Color(red: 0.75, green: 0.65, blue: 0.9)
            )
        }
    }

    static func extract(from image: UIImage, dark: Bool) -> Colors {
        let samples = samplePixels(image, side: 12)
        guard !samples.isEmpty else { return fallback(dark: dark) }

        let ranked = samples.sorted { saturation($0) > saturation($1) }
        let vibrant = ranked.first ?? samples[0]
        let secondary = ranked.dropFirst().first { distance($0, vibrant) > 0.18 } ?? samples[samples.count / 2]

        if dark {
            return Colors(
                top: color(boost(vibrant, brightness: 0.42, saturation: 1.15)),
                bottom: color(boost(secondary, brightness: 0.12, saturation: 0.9)),
                accent: color(boost(vibrant, brightness: 0.55, saturation: 1.25))
            )
        } else {
            return Colors(
                top: color(boost(vibrant, brightness: 0.88, saturation: 0.55)),
                bottom: color(boost(secondary, brightness: 0.96, saturation: 0.25)),
                accent: color(boost(vibrant, brightness: 0.78, saturation: 0.7))
            )
        }
    }

    private static func samplePixels(_ image: UIImage, side: Int) -> [(r: CGFloat, g: CGFloat, b: CGFloat)] {
        guard let cg = image.cgImage else { return [] }
        let width = side
        let height = side
        var data = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(
            data: &data,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }
        ctx.interpolationQuality = .low
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

        var out: [(r: CGFloat, g: CGFloat, b: CGFloat)] = []
        out.reserveCapacity(width * height)
        for i in stride(from: 0, to: data.count, by: 4) {
            let r = CGFloat(data[i]) / 255
            let g = CGFloat(data[i + 1]) / 255
            let b = CGFloat(data[i + 2]) / 255
            let a = CGFloat(data[i + 3]) / 255
            guard a > 0.5 else { continue }
            let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
            // Отбрасываем почти чёрное / почти белое — как Music, берём «живой» цвет.
            guard luma > 0.08, luma < 0.92 else { continue }
            out.append((r, g, b))
        }
        return out
    }

    private static func saturation(_ c: (r: CGFloat, g: CGFloat, b: CGFloat)) -> CGFloat {
        let maxV = max(c.r, c.g, c.b)
        let minV = min(c.r, c.g, c.b)
        return maxV == 0 ? 0 : (maxV - minV) / maxV
    }

    private static func distance(_ a: (r: CGFloat, g: CGFloat, b: CGFloat), _ b: (r: CGFloat, g: CGFloat, b: CGFloat)) -> CGFloat {
        let dr = a.r - b.r, dg = a.g - b.g, db = a.b - b.b
        return sqrt(dr * dr + dg * dg + db * db)
    }

    private static func boost(_ c: (r: CGFloat, g: CGFloat, b: CGFloat), brightness: CGFloat, saturation sat: CGFloat) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(red: c.r, green: c.g, blue: c.b, alpha: 1).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let color = UIColor(hue: h, saturation: min(1, s * sat), brightness: min(1, max(0, brightness)), alpha: 1)
        var r: CGFloat = 0, g: CGFloat = 0, bl: CGFloat = 0
        color.getRed(&r, green: &g, blue: &bl, alpha: &a)
        return (r, g, bl)
    }

    private static func color(_ c: (r: CGFloat, g: CGFloat, b: CGFloat)) -> Color {
        Color(red: c.r, green: c.g, blue: c.b)
    }
}

// MARK: - Фон стартового экрана

/// Переливающийся градиент: пока жанры не выбраны — чёрно-бело-серый, затем из цветов всех выбранных жанров.
struct GenreBackdrop: View {
    let genres: Set<Int>
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Цветовое пятно: оттенок в градусах, насыщенность и яркость (доли от яркости темы).
    private struct Tone {
        var hue: Double
        var saturation: Double
        var brightness: Double = 1
    }

    private static func tones(_ genre: Int) -> [Tone] {
        func t(_ hue: Double, _ saturation: Double = 0.9, _ brightness: Double = 1) -> Tone {
            Tone(hue: hue, saturation: saturation, brightness: brightness)
        }
        return switch genre {
        case 27: [t(0, 1), t(342, 1, 0.65)]  // хоррор: красный и бордовый
        case 35: [t(46), t(26)]  // комедия: жёлтый и оранжевый
        case 28, 10759: [t(18, 1), t(2)]
        case 53: [t(188, 0.85, 0.75), t(262, 0.8, 0.8)]
        case 10749: [t(338, 0.85), t(312, 0.7)]
        case 14, 10765: [t(276, 0.8), t(174, 0.8)]
        case 80: [t(218, 0.6, 0.7), t(352, 0.75, 0.7)]
        case 18: [t(248, 0.75), t(222, 0.85)]
        case 10402: [t(296, 0.85), t(204, 0.9)]
        case 10752, 10768: [t(78, 0.6, 0.75), t(38, 0.55, 0.7)]
        case 37: [t(30, 0.85, 0.95), t(12, 0.8, 0.75)]
        case 36: [t(40, 0.65, 0.85), t(22, 0.6, 0.65)]
        case 9648: [t(238, 0.8, 0.7), t(168, 0.75, 0.6)]
        case 12: [t(148, 0.85, 0.85), t(92, 0.8, 0.85)]
        case 16: [t(190, 0.85), t(322, 0.75)]
        case 10751: [t(164, 0.7), t(52, 0.85)]
        case 99: [t(198, 0.6, 0.8), t(138, 0.55, 0.7)]
        case 878: [t(212, 0.95), t(182, 0.95)]
        case 10762: [t(56), t(128, 0.7)]
        case 10764: [t(322, 0.8), t(36)]
        default: [t(0, 0)]
        }
    }

    private static let blobs = 8

    private var colors: [Color] {
        let dark = colorScheme == .dark
        guard !genres.isEmpty else {
            let grays: [Double] = dark
                ? [0.46, 0.0, 0.3, 0.02, 0.56, 0.14, 0.38, 0.0]
                : [1.0, 0.52, 0.86, 0.62, 1.0, 0.7, 0.92, 0.56]
            return grays.map { Color(white: $0) }
        }
        // Сначала главный цвет каждого жанра, потом вторые: так в смеси виден каждый выбранный.
        let chosen = genres.sorted().map(Self.tones)
        let mix = chosen.compactMap(\.first) + chosen.compactMap(\.last)
        return (0..<Self.blobs).map { index in
            let tone = mix[index % mix.count]
            return Color(
                hue: tone.hue / 360,
                saturation: dark ? tone.saturation : tone.saturation * 0.6,
                brightness: dark ? tone.brightness * 0.62 : 1 - (1 - tone.brightness) * 0.3)
        }
    }

    private var base: Color {
        let dark = colorScheme == .dark
        guard let tone = genres.sorted().first.flatMap({ Self.tones($0).last }) else {
            return Color(white: dark ? 0.07 : 0.86)
        }
        return Color(
            hue: tone.hue / 360, saturation: tone.saturation * (dark ? 0.85 : 0.22),
            brightness: dark ? 0.16 : 0.97)
    }

    var body: some View {
        let palette = colors
        GeometryReader { geo in
            ZStack {
                base
                ForEach(0..<Self.blobs, id: \.self) { index in
                    blob(palette[index], index: index, in: geo.size)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .animation(.easeInOut(duration: 0.7), value: genres)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// Пятна стоят в два столбца и ходят по своим петлям с разной скоростью — цвета всё время перетекают.
    private func blob(_ color: Color, index: Int, in size: CGSize) -> some View {
        let diameter = size.width * 1.15
        let column: CGFloat = index % 2 == 0 ? 0.15 : 0.85
        let row = (CGFloat(index / 2) + 0.5) / CGFloat(Self.blobs / 2)
        return Circle()
            .fill(color)
            .mask(RadialGradient(colors: [.black, .black.opacity(0)], center: .center, startRadius: 0, endRadius: diameter / 2))
            .frame(width: diameter, height: diameter)
            .modifier(Drift(index: index, range: CGSize(width: size.width * 0.42, height: size.height * 0.17), paused: reduceMotion))
            .position(x: size.width * column, y: size.height * row)
    }

    private struct Drift: ViewModifier {
        let index: Int
        let range: CGSize
        let paused: Bool

        func body(content: Content) -> some View {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let phase = Double(index) * 2.1
                let speed = 0.55 + Double(index % 4) * 0.13
                content
                    .scaleEffect(1 + 0.22 * sin(time * speed * 0.9 + phase))
                    .offset(x: range.width * sin(time * speed + phase), y: range.height * cos(time * speed * 0.8 + phase))
            }
        }
    }
}

// MARK: - Приветствие

private struct DiscoverIntro: View {
    let model: DiscoverViewModel
    @Binding var filter: DiscoverFilter
    /// Лист фильтров открывает кнопка в углу.
    @Binding var editing: Bool
    @State private var startPulse = 0

    private var selected: Set<Int> { Set(filter.genres) }

    var body: some View {
        ZStack {
            GenreBackdrop(genres: selected)
            VStack(spacing: 16) {
                ScreenTitle(title: "Discovery").padding(.top, -1)
                VStack(alignment: .leading, spacing: 14) {
                    // Круг жанров — в середине свободного места; на низком экране прокручивается.
                    GeometryReader { geo in
                        ScrollView {
                            GenrePills(
                                genres: DiscoverOptions.genres(series: filter.series), selected: selected,
                                style: .intro
                            ) { id in
                                if selected.contains(id) {
                                    filter.genres.removeAll { $0 == id }
                                } else {
                                    filter.genres.append(id)
                                }
                            }
                            .id(filter.series)
                            .frame(minHeight: geo.size.height)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        // Отъехавшие кнопки не обрезаются по краю.
                        .scrollClipDisabled()
                        .scrollIndicators(.hidden)
                    }

                    Button {
                        startPulse += 1
                        model.apply(filter)
                    } label: {
                        Text(selected.isEmpty ? "Surprise me" : "Let’s go")
                            .font(.headline)
                            .frame(width: 180)
                    }
                    .buttonStyle(.primary).controlSize(.large)
                    .sensoryFeedback(.success, trigger: startPulse)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 20)
                }
                .padding(.horizontal, 16)
            }
            .foregroundStyle(Color.primary)
        }
        // «Save» только запоминает выбор; колода открывается кнопкой внизу.
        .sheet(isPresented: $editing) {
            DiscoverFilterSheet(filter: filter, title: "Settings", applyTitle: "Save", bigTypeTabs: true) {
                filter = $0
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }
}

// MARK: - Колода

private let saveStamps = ["HELL YES", "SAVE", "YES!", "LOCKED IN", "KEEP", "SLAY"]
private let skipStamps = ["NAH", "SKIP", "NEXT", "PASS", "NOPE", "BYE"]

/// Откуда колода берёт карточки и что делают свайпы: своя лента или общая лента комнаты.
@MainActor
protocol SwipeDeckModel: AnyObject, Observable {
    var queue: [Movie] { get }
    var facts: [Int: DiscoverViewModel.Facts] { get }
    var browseMilestoneTick: Int { get }
    func communityRating(for movie: Movie) -> CommunityRating?
    /// Свайп вправо.
    func save()
    func skip()
    /// Нажатие «+»: сохранить в Saved и идти дальше.
    func plus()
    func prefetchPosters()
}

extension SwipeDeckModel {
    var current: Movie? { queue.first }
}

extension DiscoverViewModel: SwipeDeckModel {
    func plus() { save() }
}

struct DiscoverDeck<Model: SwipeDeckModel>: View {
    let model: Model
    @State private var drag: CGSize = .zero
    @State private var opened: Movie?
    @State private var thresholdTick = 0
    @State private var pastThreshold = false
    @State private var commitTick = 0
    @State private var skipTick = 0
    @State private var fireTick = 0
    @State private var bursts: [EmojiBurst] = []
    @State private var trails: [TrailParticle] = []
    @State private var saveStamp = "HELL YES"
    @State private var skipStamp = "NAH"
    @State private var lastTrailAt: CGFloat = 0
    @State private var trailer: TrailerLink?
    @State private var plusPressed = false
    private let threshold: CGFloat = 100

    /// Текущий + следующий: следующий уже смонтирован со своим фоном/постером.
    private var deckMovies: [Movie] {
        Array(model.queue.prefix(2))
    }

    var body: some View {
        GeometryReader { geo in
            let topInset = geo.safeAreaInsets.top
            let bottomInset = geo.safeAreaInsets.bottom
            // +2pt overscan: иначе на стыке с tab bar иногда видна тонкая светлая линия.
            let fullH = geo.size.height + topInset + bottomInset + 2
            ZStack {
                Color.black.ignoresSafeArea()

                // Bleed на весь экран: под Dynamic Island и под tab bar.
                // Кнопки/штампы остаются в safe area — слайды одного размера, без scale у нижней.
                ForEach(Array(deckMovies.enumerated()), id: \.element.id) { index, movie in
                    let isFront = index == 0
                    // Chrome (tint/штампы) ДО position — иначе overlay сидит в safe-area, а bleed уже под island/tab bar.
                    slide(movie, front: isFront, topInset: topInset, bottomInset: bottomInset)
                        .frame(width: geo.size.width, height: fullH)
                        .modifier(DiscoverSwipeChrome(
                            enabled: isFront,
                            drag: drag,
                            threshold: threshold,
                            saveStamp: saveStamp,
                            skipStamp: skipStamp,
                            topInset: topInset,
                            onChanged: { value in
                                drag = value.translation
                                let crossed = abs(value.translation.width) >= threshold
                                if crossed && !pastThreshold {
                                    pastThreshold = true
                                    thresholdTick += 1
                                } else if !crossed {
                                    pastThreshold = false
                                }
                                maybeTrail(at: value.location, saving: value.translation.width > 0)
                            },
                            onEnded: { value in
                                if value.translation.width > threshold || value.predictedEndTranslation.width > 260 {
                                    commit(direction: 1) { model.save() }
                                } else if value.translation.width < -threshold || value.predictedEndTranslation.width < -260 {
                                    commit(direction: -1) { model.skip() }
                                } else {
                                    pastThreshold = false
                                    withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { drag = .zero }
                                }
                            },
                            onTap: { opened = movie }
                        ))
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                        .zIndex(isFront ? 2 : 1)
                }

                // Хром строго в safe area — не уезжает под tab bar вместе с bleed.
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if let movie = model.current {
                        buttons(movie)
                            .padding(.bottom, 10)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .zIndex(5)

                ForEach(trails) { p in
                    Text(p.symbol)
                        .font(.system(size: p.size))
                        .opacity(p.opacity)
                        .position(p.point)
                        .allowsHitTesting(false)
                        .zIndex(6)
                }

                ForEach(bursts) { burst in
                    EmojiBurstView(burst: burst)
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.42)
                        .allowsHitTesting(false)
                        .zIndex(7)
                }
            }
        }
        .navigationDestination(item: $opened) { MovieDetailView(movie: $0) }
        .trailerPlayer($trailer)
        .sensoryFeedback(.success, trigger: commitTick)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.9), trigger: skipTick)
        .sensoryFeedback(.impact(weight: .heavy), trigger: thresholdTick)
        .sensoryFeedback(.success, trigger: fireTick)
        .onChange(of: model.browseMilestoneTick) { _, _ in
            fireTick += 1
            spawnFireBurst()
        }
        .onAppear {
            rollStamps()
            model.prefetchPosters()
        }
        .onChange(of: model.current?.id) { _, _ in
            rollStamps()
            model.prefetchPosters()
        }
    }

    @ViewBuilder
    private func slide(_ movie: Movie, front: Bool, topInset: CGFloat, bottomInset: CGFloat) -> some View {
        let progress = front ? max(-1, min(1, drag.width / threshold)) : 0
        // Описание над tab bar + кнопками (~74pt ряд).
        DiscoverCardContent(
            movie: movie,
            facts: model.facts[movie.id],
            community: model.communityRating(for: movie),
            dragProgress: progress,
            topChrome: topInset,
            bottomChrome: bottomInset + 78
        )
        .accessibilityAddTraits(front ? .isButton : AccessibilityTraits())
        .accessibilityHint(front ? Text("Opens the movie") : Text(""))
    }

    private func rollStamps() {
        saveStamp = saveStamps.randomElement() ?? "HELL YES"
        skipStamp = skipStamps.randomElement() ?? "NAH"
    }

}

/// Свайп/штампы только у передней карточки; весь слайд (фон+постер) уезжает вместе.
private struct DiscoverSwipeChrome: ViewModifier {
    let enabled: Bool
    let drag: CGSize
    let threshold: CGFloat
    let saveStamp: String
    let skipStamp: String
    var topInset: CGFloat = 0
    let onChanged: (DragGesture.Value) -> Void
    let onEnded: (DragGesture.Value) -> Void
    let onTap: () -> Void

    func body(content: Content) -> some View {
        let progress = max(-1, min(1, drag.width / threshold))
        let showLater = enabled && progress > 0.2
        let showSkip = enabled && progress < -0.2
        let glow = abs(progress)

        content
            // Tint на весь bleed-кадр (под Dynamic Island и tab bar).
            .overlay {
                if enabled, glow > 0.08 {
                    Rectangle()
                        .fill(
                            progress > 0
                                ? Color.green.opacity(0.1 + 0.22 * glow)
                                : Color.red.opacity(0.1 + 0.22 * glow)
                        )
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) {
                if enabled {
                    stamp(saveStamp, color: .green, show: showLater, progress: progress)
                        .padding(.leading, 20)
                        .padding(.top, topInset + 64)
                        .rotationEffect(.degrees(-14))
                }
            }
            .overlay(alignment: .topTrailing) {
                if enabled {
                    stamp(skipStamp, color: .red, show: showSkip, progress: -progress)
                        .padding(.trailing, 20)
                        .padding(.top, topInset + 64)
                        .rotationEffect(.degrees(14))
                }
            }
            // Только горизонталь — вертикаль на свайпе давала ощущение, что карточка «съезжает вниз».
            .scaleEffect(enabled ? 1 - 0.015 * glow : 1)
            .offset(x: enabled ? drag.width : 0, y: 0)
            .rotationEffect(.degrees(enabled ? Double(drag.width) / 28 : 0), anchor: .center)
            .onTapGesture { if enabled { onTap() } }
            .highPriorityGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        guard enabled else { return }
                        onChanged(value)
                    }
                    .onEnded { value in
                        guard enabled else { return }
                        onEnded(value)
                    }
            )
            .allowsHitTesting(enabled)
    }

    private func stamp(_ text: String, color: Color, show: Bool, progress: CGFloat) -> some View {
        let t = max(0, min(1, (progress - 0.2) / 0.8))
        return Text(text)
            .font(.title.weight(.black))
            .foregroundStyle(color)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(color.opacity(0.18 * t), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(color, lineWidth: 4))
            .scaleEffect(show ? 0.8 + 0.35 * t : 0.6)
            .opacity(show ? Double(0.45 + 0.55 * t) : 0)
            .animation(.spring(response: 0.24, dampingFraction: 0.65), value: show)
    }
}

extension DiscoverDeck {
    fileprivate func maybeTrail(at point: CGPoint, saving: Bool) {
        guard abs(drag.width) > threshold * 0.35 else { return }
        if abs(point.x - lastTrailAt) < 28 { return }
        lastTrailAt = point.x
        let id = UUID()
        let particle = TrailParticle(
            id: id,
            symbol: saving ? ["✨", "💚", "🔥", "⭐️"].randomElement()! : ["💨", "👋", "❄️", "🌀"].randomElement()!,
            point: point,
            size: CGFloat.random(in: 16...26),
            opacity: 1
        )
        trails.append(particle)
        withAnimation(.easeOut(duration: 0.45)) {
            if let i = trails.firstIndex(where: { $0.id == id }) {
                trails[i].opacity = 0
                trails[i].point.y -= 36
            }
        }
        Task {
            try? await Task.sleep(for: .milliseconds(480))
            trails.removeAll { $0.id == id }
        }
    }

    private func commit(direction: CGFloat, then action: @escaping () -> Void) {
        spawnBurst(saving: direction > 0)
        spawnBurst(saving: direction > 0) // второй слой — больше эффекта
        if direction > 0 {
            commitTick += 1
        } else {
            skipTick += 1
        }
        withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
            drag = CGSize(width: direction * 720, height: 0)
        }
        Task {
            try? await Task.sleep(for: .milliseconds(220))
            // Сброс без анимации: иначе новый фронт «допрыгивает» с offset предыдущего.
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                action()
                drag = .zero
                pastThreshold = false
                lastTrailAt = 0
            }
        }
    }

    private func spawnBurst(saving: Bool) {
        let style = BurstStyle.allCases.randomElement() ?? .ring
        let saveSets: [[String]] = [
            ["🔥", "💚", "🔖", "✨", "🎬", "💫", "⭐️"],
            ["💫", "⭐️", "🙌", "💖", "🍿", "🎯", "✅"],
            ["🎯", "✅", "💥", "🌟", "🎥", "🔥", "💚"],
        ]
        let skipSets: [[String]] = [
            ["👋", "💨", "🙈", "➡️", "💤", "🙃", "🌀"],
            ["🙃", "🙅", "📉", "⏭️", "💭", "❄️", "👻"],
            ["😬", "👻", "🌀", "👉", "❄️", "💨", "👋"],
        ]
        let burst = EmojiBurst(
            id: UUID(),
            symbols: (saving ? saveSets : skipSets).randomElement()!.shuffled(),
            style: style,
            seed: Double.random(in: 0...1),
            big: Bool.random()
        )
        bursts.append(burst)
        Task {
            try? await Task.sleep(for: .milliseconds(850))
            bursts.removeAll { $0.id == burst.id }
        }
    }

    private func spawnFireBurst() {
        for _ in 0..<2 {
            let burst = EmojiBurst(
                id: UUID(),
                symbols: ["🔥", "🔥", "🧡", "✨", "💥", "🔥", "🌟", "🔥", "⚡️"].shuffled(),
                style: [.rise, .scatter, .ring].randomElement()!,
                seed: Double.random(in: 0...1),
                big: true
            )
            bursts.append(burst)
            Task {
                try? await Task.sleep(for: .milliseconds(1200))
                bursts.removeAll { $0.id == burst.id }
            }
        }
    }

    private func buttons(_ movie: Movie) -> some View {
        let key = model.facts[movie.id]?.trailerKey
        return HStack(spacing: 22) {
            round("xmark", tint: .red, size: 62, label: "Not interested") {
                commit(direction: -1) { model.skip() }
            }
            // Без трейлера кнопка гаснет, но остаётся на месте: ряд не прыгает между карточками.
            TrailerButton(height: 52) {
                if let key { $trailer.present(TrailerLink(key: key)) }
            }
            .disabled(key == nil)
            .opacity(key == nil ? 0.45 : 1)
            plusButton(movie)
        }
    }

    /// «+»: нажатие — в Saved, долгое нажатие — выбор подборки. Не `Button`, иначе после долгого сработает и обычное.
    private func plusButton(_ movie: Movie) -> some View {
        let save = { commit(direction: 1) { model.plus() } }
        let choose = {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            SaveFlow.shared.openCollections(for: movie)
        }
        return Image(systemName: "plus").font(.system(size: 28, weight: .bold)).foregroundStyle(.green)
            .frame(width: 62, height: 62).glassCircle()
            .contentShape(Circle())
            .scaleEffect(plusPressed ? 0.88 : 1)
            .animation(.snappy(duration: 0.2), value: plusPressed)
            .onTapGesture(perform: save)
            .onLongPressGesture(minimumDuration: 0.35, perform: choose) { plusPressed = $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Save")
            .accessibilityAction(.default, save)
            .accessibilityAction(named: "Choose collections", choose)
    }

    private func round(_ icon: String, tint: Color, size: CGFloat, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size * 0.4, weight: .bold)).foregroundStyle(tint)
                .frame(width: size, height: size).glassCircle()
        }
        .accessibilityLabel(label)
    }
}

// MARK: - Particles

private struct TrailParticle: Identifiable {
    let id: UUID
    let symbol: String
    var point: CGPoint
    let size: CGFloat
    var opacity: Double
}

private enum BurstStyle: CaseIterable {
    case ring, scatter, rise, firework
}

private struct EmojiBurst: Identifiable {
    let id: UUID
    let symbols: [String]
    let style: BurstStyle
    let seed: Double
    let big: Bool
    var duration: Double = 0.85
    var origin: CGPoint? = nil
}

private struct EmojiBurstView: View {
    let burst: EmojiBurst
    @State private var launched = false

    var body: some View {
        let count = burst.symbols.count
        ZStack {
            ForEach(Array(burst.symbols.enumerated()), id: \.offset) { index, symbol in
                let particle = layout(index: index, count: count)
                Text(symbol)
                    .font(.system(size: launched ? particle.size : particle.size * 0.35))
                    .opacity(launched ? 0 : 1)
                    .offset(
                        x: launched ? particle.x : 0,
                        y: launched ? particle.y : 0
                    )
                    .scaleEffect(launched ? 1.25 : 0.25)
                    .rotationEffect(.degrees(launched ? particle.spin : 0))
                    .animation(
                        .easeOut(duration: burst.duration)
                        .delay(particle.delay),
                        value: launched
                    )
            }
        }
        .allowsHitTesting(false)
        .onAppear { launched = true }
    }

    private func layout(index: Int, count: Int) -> (x: CGFloat, y: CGFloat, spin: Double, size: CGFloat, delay: Double) {
        let t = burst.seed
        let jitter = sin(t * 17 + Double(index) * 3.1)
        let size: CGFloat = (burst.big ? 28 : 22) + CGFloat(abs(jitter) * 12)
        switch burst.style {
        case .ring:
            let angle = Double(index) / Double(max(count, 1)) * .pi * 2 - .pi / 2 + t * 0.7
            let radius = (burst.big ? 120 : 86) + CGFloat(index % 3) * 18 + CGFloat(t * 14)
            return (CGFloat(cos(angle)) * radius, CGFloat(sin(angle)) * radius - 12, Double(index) * 20, size, Double(index) * 0.02)
        case .scatter:
            let ox = CGFloat((sin(t * 9 + Double(index) * 2.1) * 0.5 + 0.5) * 180 - 90)
            let oy = CGFloat((cos(t * 7 + Double(index) * 1.7) * 0.5 + 0.5) * 160 - 100)
            return (ox + CGFloat(index % 2 == 0 ? 24 : -24), oy, Double(index) * -28 + t * 50, size, Double(index) * 0.025)
        case .rise:
            let spread = CGFloat(index) - CGFloat(count - 1) / 2
            let x = spread * (burst.big ? 30 : 24) + CGFloat(sin(t * 6 + Double(index)) * 12)
            let y = -(burst.big ? 150 : 110) - CGFloat(index % 3) * 20 - CGFloat(t * 24)
            return (x, y, Double(index) * 14, size, Double(index) * 0.03)
        case .firework:
            let angle = (Double(index) / Double(max(count, 1))) * .pi * 2 + t * 12.3 + Double(index) * 0.37
            let dist = (burst.big ? 100.0 : 78.0) + abs(jitter) * 70 + Double(index % 5) * 10
            let x = CGFloat(cos(angle) * dist) + CGFloat((index % 3 - 1) * 14)
            let y = CGFloat(sin(angle) * dist) - 40 - CGFloat(index % 4) * 10
            return (x, y, jitter * 90, size, Double(index) * 0.05 + t * 0.04)
        }
    }
}

// MARK: - Постер: bleed = продолжение картинки вверх/вниз

/// Резкий постер на всю ширину; сверху/снизу — размытое продолжение того же кадра.
/// Без scaleEffect на blur — стабильный layout при смене карточки.
private struct DiscoverPosterBleed: View {
    let path: String?
    let title: String
    @State private var image: UIImage?

    private var syncImage: UIImage? {
        if let url = TMDBImage.url(path, .w780), let hit = ImageCache.shared.cached(url) { return hit }
        return ImageCache.shared.cachedPoster(path)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            // Чуть выше центра — снизу больше bleed/градиента, сверху меньше.
            let sharpH = min(w * 1.5, h * 0.72)
            let topPad = h * 0.04

            ZStack {
                Color.black

                if let image = image ?? syncImage {
                    // Bleed на весь кадр (включая unsafe areas).
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: w + 64, height: h + 64)
                        .blur(radius: 36)
                        .saturation(1.12)
                        .frame(width: w, height: h)
                        .clipped()

                    // Sharp выше; снизу длиннее растворение в bleed.
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: w, height: sharpH)
                        .clipped()
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .black.opacity(0.75), location: 0.05),
                                    .init(color: .black, location: 0.12),
                                    .init(color: .black, location: 0.72),
                                    .init(color: .black.opacity(0.55), location: 0.86),
                                    .init(color: .clear, location: 1),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, topPad)
                } else {
                    Color(.secondarySystemBackground)
                        .overlay { Image(systemName: "film").font(.largeTitle).foregroundStyle(.secondary) }
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .accessibilityLabel("Poster: \(title)")
        .onAppear { image = syncImage }
        .task(id: path) {
            image = syncImage
            guard let url = TMDBImage.url(path, .w780) else { return }
            if let loaded = await ImageCache.shared.load(url) {
                if image !== loaded { image = loaded }
            }
        }
    }
}

// MARK: - Карточка

private struct DiscoverCardContent: View {
    let movie: Movie
    let facts: DiscoverViewModel.Facts?
    let community: CommunityRating?
    var dragProgress: CGFloat = 0
    var topChrome: CGFloat = 0
    var bottomChrome: CGFloat = 0

    private var meta: String {
        var parts: [String] = [movie.isSeries ? String(localized: "Series") : String(localized: "Movie")]
        if let y = movie.year { parts.append(y) }
        if let r = facts?.runtime, r > 0 { parts.append(r >= 60 ? "\(r / 60)h \(r % 60)m" : "\(r)m") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack {
            DiscoverPosterBleed(path: movie.posterPath, title: movie.title)
            metaOverlay
        }
        .contentShape(Rectangle())
    }

    private var metaOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            LinearGradient(
                colors: [.black.opacity(0.45), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: topChrome + 72)

            Spacer(minLength: 0)

            VStack(alignment: .center, spacing: 7) {
                Text(movie.title)
                    .font(.title.bold())
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 2)

                HStack(spacing: 8) {
                    Text(meta)
                    if let cert = facts?.certification, !cert.isEmpty, cert != "0", cert.lowercased() != "nr" {
                        Text(cert)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.7)))
                    }
                    if let v = movie.voteAverage, v > 0 {
                        Label(String(format: "%.1f", v), systemImage: "star.fill").foregroundStyle(.yellow)
                    }
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.9))
                .labelStyle(.titleAndIcon)

                if let genres = facts?.genres, !genres.isEmpty {
                    Text(genres.prefix(3).joined(separator: " · "))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }

                if let text = movie.overview, !text.isEmpty {
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, max(24, bottomChrome))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .background {
                LinearGradient(
                    colors: [.clear, .black.opacity(0.4), .black.opacity(0.68), .black.opacity(0.78)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Фильтры

struct DiscoverFilterSheet: View {
    @State var filter: DiscoverFilter
    var title: LocalizedStringKey = "Tune it"
    var applyTitle: LocalizedStringKey = "Apply ✨"
    /// Настройки комнаты: свои блоки над и под фильтрами; фильтры можно спрятать.
    var header: AnyView? = nil
    var footer: AnyView? = nil
    var showsFilters = true
    /// «Movies / Series» двумя крупными кнопками, как вкладки в настройках комнаты.
    var bigTypeTabs = false
    var onApply: (DiscoverFilter) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(AppDependencies.self) private var dependencies
    @State private var actorQuery = ""
    @State private var actorName: String?
    @State private var actorResults: [PersonSummary] = []
    @State private var applyPulse = 0
    @State private var chipPulse = 0
    @State private var fxBursts: [EmojiBurst] = []
    @State private var languageCenters: [Int: CGPoint] = [:]
    @State private var tappedLanguage: Int?

    private let yearMin = DiscoverOptions.yearBounds.lowerBound
    private let yearMax = DiscoverOptions.yearBounds.upperBound

    private var lengthIndex: Int {
        switch filter.maxRuntime {
        case 90: 1
        case 120: 2
        case 180: 3
        default: 0
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    header
                    if showsFilters {
                    if bigTypeTabs {
                        typeTabs.modifier(Appear(index: 0))
                    } else {
                        typeSection.modifier(Appear(index: 0))
                    }

                    section("Genres", value: filter.genres.isEmpty ? anyText : String(localized: "\(filter.genres.count) selected")) {
                        GenrePills(
                            genres: DiscoverOptions.genres(series: filter.series),
                            selected: Set(filter.genres),
                            style: .filters
                        ) { id in
                            if filter.genres.contains(id) {
                                filter.genres.removeAll { $0 == id }
                            } else {
                                filter.genres.append(id)
                            }
                            chipPulse += 1
                        }
                    }

                    section("Release years", value: yearsText, order: 2) {
                        YearRangeSlider(
                            from: Binding(
                                get: { Double(filter.yearFrom ?? yearMin) },
                                set: { filter.yearFrom = normalizeYear(Int($0.rounded()), isFrom: true) }
                            ),
                            to: Binding(
                                get: { Double(filter.yearTo ?? yearMax) },
                                set: { filter.yearTo = normalizeYear(Int($0.rounded()), isFrom: false) }
                            ),
                            bounds: Double(yearMin)...Double(yearMax)
                        )
                    }

                    section("Minimum rating", value: filter.minRating > 0 ? "\(Int(filter.minRating.rounded()))+" : anyText, order: 3) {
                        StarRatingPicker(rating: $filter.minRating) { stars, point in
                            spawnStarFirework(count: stars, at: point)
                        }
                    }

                    section("Length", value: Self.lengthNames[lengthIndex], order: 4) {
                        StepSlider(
                            index: Binding(get: { lengthIndex }, set: { applyLength($0) }),
                            labels: [anyText, "90m", "2h", "3h"])
                    }

                    section("Language", value: DiscoverOptions.languages.first { $0.code == filter.language }?.name ?? anyText, order: 5) {
                        languagePills
                    }

                    if !filter.series {
                        section("Age rating", value: filter.maxCertification.map { String(localized: "Up to \($0)") } ?? anyText) {
                            StepSlider(
                                index: Binding(
                                    get: { filter.maxCertification.flatMap { Self.ages.firstIndex(of: $0) }.map { $0 + 1 } ?? 0 },
                                    set: { filter.maxCertification = $0 == 0 ? nil : Self.ages[$0 - 1] }),
                                labels: [anyText] + Self.ages
                            ) { spawnAgeFirework(cert: filter.maxCertification) }
                        }
                        actorBlock
                    }
                    }
                    footer
                }
                .padding(20)
                .padding(.bottom, 96)
            }
            .background(GenreBackdrop(genres: showsFilters ? Set(filter.genres) : []))
            .animation(.easeInOut(duration: 0.35), value: showsFilters)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") {
                        filter = DiscoverFilter(series: filter.series)
                        actorName = nil
                        actorQuery = ""
                        chipPulse += 1
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    applyPulse += 1
                    spawnFX(["✨", "🎯", "🔥", "💫", "🎬", "⭐️"], style: .firework, duration: 1.1)
                    syncYearsIfFullRange()
                    onApply(filter)
                    Task {
                        try? await Task.sleep(for: .milliseconds(280))
                        dismiss()
                    }
                } label: {
                    // В настройках комнаты кнопка того же размера, что и остальные кнопки комнаты.
                    Text(applyTitle)
                        .font(.headline)
                        .frame(maxWidth: header == nil && !bigTypeTabs ? .infinity : 180)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.primary)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .sensoryFeedback(.success, trigger: applyPulse)
            }
            .coordinateSpace(name: "filterSheet")
            .overlay {
                GeometryReader { geo in
                    ForEach(fxBursts) { burst in
                        EmojiBurstView(burst: burst)
                            .position(
                                burst.origin
                                    ?? CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.45)
                            )
                    }
                }
                .allowsHitTesting(false)
            }
            .sensoryFeedback(.selection, trigger: chipPulse)
            .task(id: actorQuery) {
                let q = actorQuery.trimmingCharacters(in: .whitespaces)
                guard q.count >= 2 else { actorResults = []; return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                actorResults = (try? await dependencies.catalog.searchPeople(query: q, page: 1).results) ?? []
            }
            .onChange(of: filter.series) { _, series in
                filter.genres = []
                if series {
                    filter.withCast = nil
                    filter.withCastName = nil
                    filter.maxCertification = nil
                    actorName = nil
                }
            }
            .onAppear {
                if filter.yearFrom == nil { filter.yearFrom = yearMin }
                if filter.yearTo == nil { filter.yearTo = yearMax }
                if actorName == nil { actorName = filter.withCastName }
            }
        }
    }

    private static let ages = ["G", "PG", "PG-13", "R", "NC-17"]
    private static let lengthNames = [
        String(localized: "Any"), String(localized: "Under 90 min"), String(localized: "Under 2 hours"),
        String(localized: "Under 3 hours"),
    ]
    private var anyText: String { String(localized: "Any") }

    private var yearsText: String {
        let from = filter.yearFrom ?? yearMin
        let to = filter.yearTo ?? yearMax
        return from == yearMin && to == yearMax ? anyText : "\(from) – \(to)"
    }

    private func applyLength(_ index: Int) {
        filter.minRuntime = nil
        switch index {
        case 1: filter.maxRuntime = 90
        case 2: filter.maxRuntime = 120
        case 3: filter.maxRuntime = 180
        default: filter.maxRuntime = nil
        }
    }

    private func normalizeYear(_ year: Int, isFrom: Bool) -> Int? {
        let clamped = min(max(year, yearMin), yearMax)
        if isFrom {
            let to = filter.yearTo ?? yearMax
            return min(clamped, to)
        } else {
            let from = filter.yearFrom ?? yearMin
            return max(clamped, from)
        }
    }

    private func syncYearsIfFullRange() {
        if filter.yearFrom == yearMin && filter.yearTo == yearMax {
            filter.yearFrom = nil
            filter.yearTo = nil
        }
    }

    private func spawnFX(
        _ symbols: [String],
        style: BurstStyle,
        duration: Double,
        big: Bool = false,
        at origin: CGPoint? = nil
    ) {
        let burst = EmojiBurst(
            id: UUID(),
            symbols: symbols.shuffled(),
            style: style,
            seed: Double.random(in: 0...1),
            big: big,
            duration: duration,
            origin: origin
        )
        fxBursts.append(burst)
        Task {
            try? await Task.sleep(for: .milliseconds(Int(duration * 1000) + 200))
            fxBursts.removeAll { $0.id == burst.id }
        }
    }

    private func spawnStarFirework(count: Int, at point: CGPoint) {
        let n = max(0, min(10, count))
        guard n > 0 else { return }
        let pool = ["⭐️", "✨", "🌟", "💫"]
        var symbols = Array(repeating: "⭐️", count: n)
        for _ in 0..<min(3, n) { symbols.append(pool.randomElement()!) }
        // Один фейерверк из-под пальца — не из центра экрана.
        spawnFX(symbols, style: .firework, duration: 1.35, big: n >= 8, at: point)
        UIImpactFeedbackGenerator(style: n >= 8 ? .heavy : .medium).impactOccurred()
    }

    private func spawnAgeFirework(cert: String?) {
        let symbols: [String]
        switch cert {
        case "G": symbols = ["👶", "🧸", "☀️", "🌈", "😊"]
        case "PG": symbols = ["🍿", "🙂", "🎬", "✨", "🎉"]
        case "PG-13": symbols = ["⚡", "🔥", "🎬", "😎", "💥"]
        case "R": symbols = ["😈", "🔥", "🩸", "🕶️", "🖤"]
        case "NC-17": symbols = ["🔞", "💥", "🔥", "🌑", "⚠️"]
        default: symbols = ["✨", "🎞️", "👌", "🌐", "💫"]
        }
        spawnFX(symbols, style: .firework, duration: 1.25, big: cert == "R" || cert == "NC-17")
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    // MARK: Sections

    private var typeTabs: some View {
        HStack(spacing: 10) {
            typeTab("Movies", icon: "film", series: false)
            typeTab("Series", icon: "tv", series: true)
        }
        .sensoryFeedback(.selection, trigger: filter.series)
    }

    private func typeTab(_ title: LocalizedStringKey, icon: String, series: Bool) -> some View {
        let on = filter.series == series
        return Button { withAnimation(.snappy) { filter.series = series } } label: {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(on ? Color(.systemBackground) : Color.primary)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(on ? Color.primary : .clear, in: Capsule())
                .overlay(Capsule().stroke(Color.primary, lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var typeSection: some View {
        Picker("Type", selection: $filter.series) {
            Text("Movies").tag(false)
            Text("Series").tag(true)
        }
        .pickerStyle(.segmented)
        .sensoryFeedback(.selection, trigger: filter.series)
    }

    private static let flags = [
        "en": "🇺🇸", "ko": "🇰🇷", "ja": "🇯🇵", "fr": "🇫🇷", "es": "🇪🇸", "de": "🇩🇪", "it": "🇮🇹", "hi": "🇮🇳",
        "zh": "🇨🇳", "ru": "🇷🇺", "tr": "🇹🇷",
    ]

    /// Номер кнопки выбранного языка; «Any» (0) никого не расталкивает.
    private var selectedLanguage: Set<Int> {
        guard let index = DiscoverOptions.languages.firstIndex(where: { $0.code == filter.language }) else { return [] }
        return [index + 1]
    }

    /// Все языки сразу, по центру в несколько строк; кнопки и анимация такие же, как у жанров.
    private var languagePills: some View {
        FlowLayout(spacing: 8, centered: true) {
            languagePill(0, nil, flag: "🌍", name: anyText)
            ForEach(Array(DiscoverOptions.languages.enumerated()), id: \.element.code) { index, lang in
                languagePill(index + 1, lang.code, flag: Self.flags[lang.code] ?? "🏳️", name: lang.name)
            }
        }
        .coordinateSpace(.named("languagePills"))
    }

    private func languagePill(_ id: Int, _ code: String?, flag: String, name: String) -> some View {
        let on = filter.language == code
        return Button {
            tappedLanguage = id
            filter.language = code
            chipPulse += 1
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: flag).font(.footnote)
                Text(name).font(.footnote.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .foregroundStyle(on ? Color(.systemBackground) : .primary)
            .background(on ? Color.primary : Color.primary.opacity(0.09), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: on)
        .accessibilityAddTraits(on ? .isSelected : AccessibilityTraits())
        .modifier(PillPush(
            id: id, selected: selectedLanguage, tapped: tappedLanguage, centers: $languageCenters,
            space: "languagePills"))
    }

    private var actorBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Actor", value: nil)
            if let actorName {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Color.accentColor.opacity(0.18)).frame(width: 40, height: 40)
                        Image(systemName: "person.fill").foregroundStyle(Color.accentColor)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Selected").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        Text(actorName).font(.body.weight(.semibold))
                    }
                    Spacer()
                    Button {
                        filter.withCast = nil
                        filter.withCastName = nil
                        self.actorName = nil
                        chipPulse += 1
                    } label: {
                        Text("Clear")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .padding(14)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("Search actors…", text: $actorQuery)
                        .textFieldStyle(.plain)
                        .font(.body)
                        .autocorrectionDisabled()
                    if !actorQuery.isEmpty {
                        Button {
                            actorQuery = ""
                            actorResults = []
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(.ultraThinMaterial, in: Capsule())

                if !actorResults.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(actorResults.prefix(5)) { person in
                            Button {
                                filter.withCast = person.id
                                filter.withCastName = person.name
                                actorName = person.name
                                actorQuery = ""
                                actorResults = []
                                chipPulse += 1
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "person.crop.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(.secondary)
                                    Text(person.name)
                                        .font(.body.weight(.medium))
                                    Spacer()
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(Color.accentColor)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 11)
                            }
                            .buttonStyle(.plain)
                            if person.id != actorResults.prefix(5).last?.id {
                                Divider().padding(.leading, 44)
                            }
                        }
                    }
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
    }

    private func sectionHeader(_ title: LocalizedStringKey, value: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.headline)
            Spacer()
            if let value {
                Text(value).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func section<Content: View>(
        _ title: LocalizedStringKey, value: String, order: Int = 1, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(title, value: value)
            content()
        }
        .modifier(Appear(index: order))
    }
}

// MARK: - Year dual slider

struct YearRangeSlider: View {
    @Binding var from: Double
    @Binding var to: Double
    let bounds: ClosedRange<Double>
    @State private var hapticFrom = 0
    @State private var hapticTo = 0
    @State private var displayFrom: Int = 0
    @State private var displayTo: Int = 0

    var body: some View {
        VStack(spacing: 14) {
            GeometryReader { geo in
                let w = max(geo.size.width, 1)
                let span = bounds.upperBound - bounds.lowerBound
                let xFrom = CGFloat((from - bounds.lowerBound) / span) * w
                let xTo = CGFloat((to - bounds.lowerBound) / span) * w

                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.12)).frame(height: 6)
                    Capsule()
                        .fill(Color.accentColor.opacity(0.85))
                        .frame(width: max(0, xTo - xFrom), height: 6)
                        .offset(x: xFrom)

                    thumb(at: xFrom, width: w) { x in
                        let raw = bounds.lowerBound + span * Double(min(max(0, x), w) / w)
                        from = min(raw, to - 1)
                    }
                    thumb(at: xTo, width: w) { x in
                        let raw = bounds.lowerBound + span * Double(min(max(0, x), w) / w)
                        to = max(raw, from + 1)
                    }
                }
                .coordinateSpace(name: "yearSlider")
            }
            .frame(height: 36)

        }
        .sensoryFeedback(.selection, trigger: hapticFrom)
        .sensoryFeedback(.selection, trigger: hapticTo)
        .onAppear {
            displayFrom = Int(from.rounded())
            displayTo = Int(to.rounded())
        }
        .onChange(of: from) { _, v in
            let y = Int(v.rounded())
            if y != displayFrom {
                displayFrom = y
                hapticFrom += 1
            }
        }
        .onChange(of: to) { _, v in
            let y = Int(v.rounded())
            if y != displayTo {
                displayTo = y
                hapticTo += 1
            }
        }
    }

    private func thumb(at x: CGFloat, width: CGFloat, onMove: @escaping (CGFloat) -> Void) -> some View {
        Circle()
            .fill(Color(.systemBackground))
            .frame(width: 28, height: 28)
            .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
            .overlay(Circle().stroke(Color.accentColor, lineWidth: 2.5))
            .position(x: min(max(14, x), width - 14), y: 18)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("yearSlider"))
                    .onChanged { value in onMove(value.location.x) }
            )
    }
}

// MARK: - Star rating

struct StarRatingPicker: View {
    @Binding var rating: Double
    var onCommit: (Int, CGPoint) -> Void

    private var stars: Int { rating <= 0 ? 0 : Int(rating.rounded()) }

    /// Только нажатие: провести пальцем по звёздам — это прокрутить список. Повторное нажатие снимает выбор.
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...10, id: \.self) { i in
                // Фирменная заливка и контрастный контур: звёзды читаются и на розовом или красном фоне.
                ZStack {
                    Image(systemName: "star.fill")
                        .foregroundStyle(i <= stars ? Color.brand : Color(.systemBackground).opacity(0.45))
                    Image(systemName: "star")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.primary.opacity(i <= stars ? 1 : 0.7))
                }
                    .font(.title2)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .named("filterSheet")) { point in
                        let next = i == stars ? 0 : i
                        rating = Double(next)
                        if next == 0 {
                            UISelectionFeedbackGenerator().selectionChanged()
                        } else {
                            onCommit(next, point)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("\(i)+ and up")
            }
        }
        .animation(.spring(response: 0.22, dampingFraction: 0.6), value: stars)
    }
}

// MARK: - Genre pills (круг)

/// Жанры по центру: ряды разной длины складываются примерно в круг (в фильтрах) или овал (на стартовом экране).
private struct GenrePills: View {
    enum Style { case intro, filters }

    let genres: [GenreOption]
    let selected: Set<Int>
    var style: Style = .filters
    var onToggle: (Int) -> Void

    /// Порядок подобран по длине названий: в широких рядах середины — короткие, по краям — по два.
    private static let movieRows = [
        [35, 28], [53, 10749, 14], [80, 18, 10402, 10752], [27, 37, 36, 9648], [12, 16, 10751], [99, 878],
    ]
    private static let seriesRows = [[35, 18], [10765, 37, 10762], [10759, 80, 16], [10768, 10764, 9648], [99, 10751]]
    /// Стартовый экран: кнопки крупнее, а вместе складываются в вытянутый сверху вниз овал.
    private static let movieOval = [
        [35], [53, 10749], [80, 18, 28], [27, 37, 9648], [12, 16, 10752], [14, 36, 10751], [99, 10402], [878],
    ]
    private static let seriesOval = [[35], [18, 80], [10765, 37], [9648, 10764, 16], [10759, 99], [10768, 10751], [10762]]

    private var rows: [[GenreOption]] {
        let byID = Dictionary(genres.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let order = byID[10759] == nil
            ? (large ? Self.movieOval : Self.movieRows) : (large ? Self.seriesOval : Self.seriesRows)
        var result = order.map { $0.compactMap { byID[$0] } }.filter { !$0.isEmpty }
        // Жанр, которого нет в раскладке, не теряется.
        let placed = Set(order.joined())
        let rest = genres.filter { !placed.contains($0.id) }
        if !rest.isEmpty { result.append(rest) }
        return result
    }

    private var large: Bool { style == .intro }
    private var height: CGFloat { large ? 46 : 34 }

    /// Где стоит каждая кнопка в раскладке — по этому соседи отъезжают от нажатой.
    @State private var centers: [Int: CGPoint] = [:]
    @State private var appeared = false
    /// Последнее нажатие: от него по очереди сдвигаются соседи.
    @State private var tapped: Int?

    private static let space = "genrePills"

    var body: some View {
        VStack(spacing: large ? 13 : 9) {
            ForEach(rows, id: \.first?.id) { row in
                HStack(spacing: large ? 8 : 6) {
                    ForEach(row) { pill($0) }
                }
            }
        }
        .coordinateSpace(.named(Self.space))
        .frame(maxWidth: .infinity)
        .onAppear { appeared = true }
    }

    private func pill(_ genre: GenreOption) -> some View {
        let on = selected.contains(genre.id)
        // Появление — от середины к краям.
        let delay = Double(abs(centers[genre.id].map { $0.x - 180 } ?? 0)) / 1500 + Double(genre.id % 7) * 0.025
        return Button {
            tapped = genre.id
            onToggle(genre.id)
        } label: {
            HStack(spacing: 4) {
                Text(DiscoverOptions.genreEmoji(id: genre.id)).font(large ? .body : .footnote)
                Text(genre.name)
                    .font((large ? Font.subheadline : .footnote).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, large ? 14 : 8)
            .frame(height: height)
            .foregroundStyle(on ? Color(.systemBackground) : .primary)
            .background(on ? Color.primary : Color.primary.opacity(0.09), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: on)
        .accessibilityAddTraits(on ? .isSelected : AccessibilityTraits())
        .opacity(appeared ? 1 : 0)
        .scaleEffect(appeared ? 1 : 0.7)
        .animation(.easeOut(duration: 0.35).delay(delay), value: appeared)
        .modifier(PillPush(
            id: genre.id, selected: selected, tapped: tapped, centers: $centers, space: Self.space,
            radius: large ? 230 : 190, strength: large ? 11 : 8))
    }
}

/// Выбранная кнопка увеличивается, а соседи по очереди чуть отодвигаются от неё. Общая для жанров и языков.
private struct PillPush: ViewModifier {
    let id: Int
    let selected: Set<Int>
    /// Последнее нажатие: от него по очереди сдвигаются соседи.
    let tapped: Int?
    /// Где стоит каждая кнопка в раскладке.
    @Binding var centers: [Int: CGPoint]
    let space: String
    var radius: CGFloat = 190
    var strength: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Насколько кнопку отодвигают выбранные соседи: чем дальше, тем слабее.
    private var shift: CGSize {
        guard let b = centers[id] else { return .zero }
        return selected.reduce(into: CGSize.zero) { total, other in
            guard other != id, let a = centers[other] else { return }
            let distance = max(1, hypot(b.x - a.x, b.y - a.y))
            let force = max(0, 1 - distance / radius) * strength
            total.width += (b.x - a.x) / distance * force
            total.height += (b.y - a.y) / distance * force
        }
    }

    func body(content: Content) -> some View {
        let on = selected.contains(id)
        // Чем дальше от нажатой, тем чуть позже трогается.
        let reach = tapped.flatMap { from in
            centers[from].flatMap { a in centers[id].map { b in hypot(a.x - b.x, a.y - b.y) } }
        } ?? 0
        content
            .scaleEffect(on ? 1.1 : 1)
            .offset(shift)
            .animation(.easeOut(duration: 0.2).delay(reduceMotion ? 0 : Double(reach) / 1800), value: selected)
            .zIndex(on ? 1 : 0)
            // Последним: измеряется место в раскладке без сдвигов и анимаций.
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .named(space))
                return CGPoint(x: frame.midX, y: frame.midY)
            } action: {
                centers[id] = $0
            }
    }
}

// MARK: - Step slider

/// Ползунок по нескольким значениям с подписями под каждым положением.
struct StepSlider: View {
    @Binding var index: Int
    let labels: [String]
    var onEnded: () -> Void = {}

    var body: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { Double(index) },
                    set: { newValue in
                        let next = Int(newValue.rounded())
                        // Один лёгкий удар только при смене позиции.
                        if next != index {
                            index = next
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    }
                ),
                in: 0...Double(labels.count - 1),
                step: 1
            ) { editing in
                if !editing { onEnded() }
            }
            .tint(.primary)

            // Подписи стоят там, где останавливается бегунок.
            GeometryReader { geo in
                ForEach(Array(labels.enumerated()), id: \.offset) { i, label in
                    Text(label)
                        .font(.caption.weight(i == index ? .bold : .regular))
                        .foregroundStyle(i == index ? Color.primary : .secondary)
                        .fixedSize()
                        .position(x: 18 + (geo.size.width - 36) * CGFloat(i) / CGFloat(labels.count - 1), y: 9)
                }
            }
            .frame(height: 18)
        }
    }
}
