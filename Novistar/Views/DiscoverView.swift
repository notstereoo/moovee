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
    @State private var showFilters = false

    var body: some View {
        ZStack {
            switch model.phase {
            case .intro:
                DiscoverIntro(model: model)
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
        .overlay(alignment: .topTrailing) {
            if model.phase != .intro {
                HeaderCircleButton(systemImage: model.filter.activeCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle", label: "Filters") {
                    showFilters = true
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
        .safeAreaPadding(.top)
        .background(Color.black.ignoresSafeArea())
        .sheet(isPresented: $showFilters) {
            DiscoverFilterSheet(filter: model.filter) { model.apply($0) }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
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

private struct DiscoverBackdrop: View {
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

// MARK: - Приветствие

private struct DiscoverIntro: View {
    let model: DiscoverViewModel
    @State private var selected: Set<Int> = []
    @State private var series = false
    @State private var startPulse = 0

    private var genres: [GenreOption] { DiscoverOptions.genres(series: series) }

    var body: some View {
        ZStack {
            DiscoverBackdrop(path: nil)
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("What are we watching?")
                        .font(.largeTitle.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Pick genres. Swipe right to save, left to skip.")
                        .font(.subheadline).foregroundStyle(Color.primary.opacity(0.7))
                }
                .padding(.top, 12)

                Picker("Type", selection: $series) {
                    Text("Movies").tag(false)
                    Text("Series").tag(true)
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: series)

                GenrePills(genres: genres, selected: selected, style: .intro) { id in
                    if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
                }
                .frame(maxHeight: .infinity, alignment: .top)

                Button {
                    startPulse += 1
                    go()
                } label: {
                    Text(selected.isEmpty ? "Surprise me" : "Let’s go")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary).controlSize(.large)
                .sensoryFeedback(.success, trigger: startPulse)
                .padding(.bottom, 6)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 16)
        }
        .onChange(of: series) { selected = [] }
    }

    private func go() { model.start(genres: Array(selected), series: series) }
}

// MARK: - Колода

private struct DiscoverDeck: View {
    let model: DiscoverViewModel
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
    private let threshold: CGFloat = 100

    private static let saveStamps = ["HELL YES", "SAVE", "YES!", "LOCKED IN", "KEEP", "SLAY"]
    private static let skipStamps = ["NAH", "SKIP", "NEXT", "PASS", "NOPE", "BYE"]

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
        saveStamp = Self.saveStamps.randomElement() ?? "HELL YES"
        skipStamp = Self.skipStamps.randomElement() ?? "NAH"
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
                        .padding(.top, topInset + 52)
                        .rotationEffect(.degrees(-14))
                }
            }
            .overlay(alignment: .topTrailing) {
                if enabled {
                    stamp(skipStamp, color: .red, show: showSkip, progress: -progress)
                        .padding(.trailing, 20)
                        .padding(.top, topInset + 52)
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
        HStack(spacing: 14) {
            round("xmark", tint: .red, size: 62, label: "Not interested") {
                commit(direction: -1) { model.skip() }
            }
            round(
                "arrow.uturn.backward",
                tint: model.canUndo ? .primary : .primary.opacity(0.35),
                size: 48,
                label: "Undo"
            ) {
                guard model.canUndo else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.easeInOut(duration: 0.2)) { model.undo() }
            }
            .disabled(!model.canUndo)
            round("rectangle.stack.badge.plus", tint: .primary, size: 48, label: "Save to collection") {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                SaveFlow.shared.openCollections(for: movie)
            }
            ShareLink(item: TitleLink.shareText(for: movie), preview: SharePreview(movie.title)) {
                Image(systemName: "square.and.arrow.up").font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
                    .frame(width: 48, height: 48).glassCircle()
            }
            .accessibilityLabel("Share")
            round("bookmark.fill", tint: .green, size: 62, label: "Save") {
                commit(direction: 1) { model.save() }
            }
        }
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

            VStack(alignment: .leading, spacing: 7) {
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
            .frame(maxWidth: .infinity, alignment: .leading)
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
    var onApply: (DiscoverFilter) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppDependencies.self) private var dependencies
    @State private var actorQuery = ""
    @State private var actorName: String?
    @State private var actorResults: [PersonSummary] = []
    @State private var applyPulse = 0
    @State private var chipPulse = 0
    @State private var fxBursts: [EmojiBurst] = []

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
                VStack(alignment: .leading, spacing: 24) {
                    typeSection

                    sectionTitle("Genres")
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

                    sectionTitle("Era")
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

                    sectionTitle("Minimum rating")
                    StarRatingPicker(rating: $filter.minRating) { stars, point in
                        spawnStarFirework(count: stars, at: point)
                    }

                    sectionTitle("Length")
                    LengthSlider(index: Binding(
                        get: { lengthIndex },
                        set: { applyLength($0) }
                    ))

                    sectionTitle("Language")
                    languagePills

                    if !filter.series {
                        sectionTitle("Age rating")
                        ageDrum
                        actorBlock
                    }
                }
                .padding(20)
                .padding(.bottom, 96)
            }
            .background((colorScheme == .dark ? Color(red: 0.07, green: 0.06, blue: 0.1) : Color(.systemBackground)).ignoresSafeArea())
            .navigationTitle("Tune it")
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
                    Text("Apply ✨")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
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
                    filter.maxCertification = nil
                    actorName = nil
                }
            }
            .onAppear {
                if filter.yearFrom == nil { filter.yearFrom = yearMin }
                if filter.yearTo == nil { filter.yearTo = yearMax }
            }
        }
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

    private func spawnAgeFirework(cert: String?, at point: CGPoint) {
        let symbols: [String]
        switch cert {
        case "G": symbols = ["👶", "🧸", "☀️", "🌈", "😊"]
        case "PG": symbols = ["🍿", "🙂", "🎬", "✨", "🎉"]
        case "PG-13": symbols = ["⚡", "🔥", "🎬", "😎", "💥"]
        case "R": symbols = ["😈", "🔥", "🩸", "🕶️", "🖤"]
        case "NC-17": symbols = ["🔞", "💥", "🔥", "🌑", "⚠️"]
        default: symbols = ["✨", "🎞️", "👌", "🌐", "💫"]
        }
        spawnFX(symbols, style: .firework, duration: 1.25, big: cert == "R" || cert == "NC-17", at: point)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    // MARK: Sections

    private var typeSection: some View {
        Picker("Type", selection: $filter.series) {
            Text("Movies").tag(false)
            Text("Series").tag(true)
        }
        .pickerStyle(.segmented)
        .sensoryFeedback(.selection, trigger: filter.series)
    }

    private var languagePills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                DiscoverSnackChip(title: "Any", selected: filter.language == nil, large: true) {
                    filter.language = nil
                    chipPulse += 1
                }
                ForEach(DiscoverOptions.languages, id: \.code) { lang in
                    DiscoverSnackChip(title: lang.name, selected: filter.language == lang.code, large: true) {
                        filter.language = lang.code
                        chipPulse += 1
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var ageDrum: some View {
        Picker("Age", selection: $filter.maxCertification) {
            Text("Any").tag(String?.none)
            ForEach(["G", "PG", "PG-13", "R", "NC-17"], id: \.self) { age in
                Text(age).tag(String?.some(age))
            }
        }
        .pickerStyle(.wheel)
        .frame(height: 118)
        .clipped()
        .sensoryFeedback(.selection, trigger: filter.maxCertification)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("filterSheet"))
                .onEnded { value in
                    // Как у звёзд: фейерверк сразу из-под пальца при отпускании.
                    spawnAgeFirework(cert: filter.maxCertification, at: value.location)
                }
        )
    }

    private var actorBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Actor")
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

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.primary.opacity(0.75))
    }
}

// MARK: - Year dual slider

private struct YearRangeSlider: View {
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
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("yearSlider"))
                        .onChanged { value in
                            let mid = (xFrom + xTo) / 2
                            let raw = bounds.lowerBound + span * Double(min(max(0, value.location.x), w) / w)
                            if abs(value.startLocation.x - xFrom) <= abs(value.startLocation.x - xTo)
                                || value.startLocation.x < mid && abs(value.startLocation.x - xFrom) < 40 {
                                from = min(raw, to - 1)
                            } else {
                                to = max(raw, from + 1)
                            }
                        }
                )
            }
            .frame(height: 36)

            HStack {
                Text(verbatim: "\(displayFrom)")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .contentTransition(.numericText())
                    .animation(.snappy, value: displayFrom)
                Spacer()
                Text("→").foregroundStyle(.secondary)
                Spacer()
                Text(verbatim: "\(displayTo)")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .contentTransition(.numericText())
                    .animation(.snappy, value: displayTo)
            }
            .sensoryFeedback(.selection, trigger: hapticFrom)
            .sensoryFeedback(.selection, trigger: hapticTo)
        }
        .padding(14)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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

private struct StarRatingPicker: View {
    @Binding var rating: Double
    var onCommit: (Int, CGPoint) -> Void
    @State private var liveStars: Int = 0
    @State private var dragging = false
    @State private var lastHapticStar = -1

    private var stars: Int {
        if dragging { return liveStars }
        return rating <= 0 ? 0 : Int(rating.rounded())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(1...10, id: \.self) { i in
                        Image(systemName: i <= stars ? "star.fill" : "star")
                            .font(.title)
                            .foregroundStyle(i <= stars ? Color.yellow : Color.primary.opacity(0.25))
                            .scaleEffect(dragging && i <= liveStars ? 1.2 : 1)
                            .frame(maxWidth: .infinity)
                            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: stars)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("filterSheet"))
                        .onChanged { value in
                            dragging = true
                            // Считаем звезду по локальной X внутри ряда.
                            let localX = value.location.x - geo.frame(in: .named("filterSheet")).minX
                            let s = Int((localX / max(geo.size.width, 1) * 10).rounded(.up))
                            let next = min(10, max(0, s))
                            if next != liveStars {
                                liveStars = next
                                if next != lastHapticStar {
                                    lastHapticStar = next
                                    UISelectionFeedbackGenerator().selectionChanged()
                                }
                            }
                        }
                        .onEnded { value in
                            rating = liveStars == 0 ? 0 : Double(liveStars)
                            onCommit(liveStars, value.location)
                            dragging = false
                            lastHapticStar = -1
                        }
                )
            }
            .frame(height: 44)

            Text(stars == 0 ? "Any rating" : "\(stars)+ and up")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .contentTransition(.opacity)
        }
        .onAppear { liveStars = rating <= 0 ? 0 : Int(rating.rounded()) }
    }
}

// MARK: - Genre pills (ровная сетка)

private struct GenrePills: View {
    enum Style { case intro, filters }

    let genres: [GenreOption]
    let selected: Set<Int>
    var style: Style = .filters
    var onToggle: (Int) -> Void

    private var columns: Int { style == .intro ? 3 : 3 }
    private var gap: CGFloat { style == .intro ? 10 : 8 }
    private var rowHeight: CGFloat { style == .intro ? 44 : 40 }

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: columns),
            spacing: gap
        ) {
            ForEach(genres) { genre in
                let on = selected.contains(genre.id)
                Button {
                    onToggle(genre.id)
                } label: {
                    HStack(spacing: 6) {
                        Text(DiscoverOptions.genreEmoji(id: genre.id))
                            .font(style == .intro ? .body : .subheadline)
                        Text(genre.name)
                            .font(style == .intro ? .subheadline.weight(.semibold) : .footnote.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: rowHeight)
                    .padding(.horizontal, 8)
                    .foregroundStyle(on ? Color(.systemBackground) : .primary)
                    .background(
                        on ? Color.primary : Color.primary.opacity(0.1),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: on)
            }
        }
    }
}

// MARK: - Length slider

private struct LengthSlider: View {
    @Binding var index: Int
    private let labels = ["Any length", "Under 90 min", "Under 2 hours", "Under 3 hours"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(labels[min(max(index, 0), labels.count - 1)])
                .font(.title3.weight(.bold))
                .contentTransition(.opacity)
                .animation(.snappy, value: index)
                .id(index)

            Slider(
                value: Binding(
                    get: { Double(index) },
                    set: { newValue in
                        let next = Int(newValue.rounded())
                        // Один лёгкий удар только при смене позиции, без sheet sensoryFeedback.
                        if next != index {
                            index = next
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    }
                ),
                in: 0...3,
                step: 1
            )

            HStack {
                Text("Any").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("90m").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("2h").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("3h").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Chip

private struct DiscoverSnackChip: View {
    let title: String
    let selected: Bool
    var large: Bool = false
    let action: () -> Void
    @State private var bounce = false

    var body: some View {
        Button {
            bounce = true
            action()
            Task {
                try? await Task.sleep(for: .milliseconds(160))
                bounce = false
            }
        } label: {
            Text(title)
                .font(large ? .subheadline.weight(.bold) : .footnote.weight(.semibold))
                .padding(.horizontal, large ? 18 : 14)
                .padding(.vertical, large ? 12 : 9)
                .foregroundStyle(selected ? Color(.systemBackground) : .primary)
                .background(selected ? Color.primary : Color.primary.opacity(0.1), in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(selected ? 0 : 0.18)))
                .scaleEffect(bounce ? 1.08 : (selected ? 1.03 : 1))
                .animation(.spring(response: 0.28, dampingFraction: 0.55), value: bounce)
                .animation(.spring(response: 0.32, dampingFraction: 0.7), value: selected)
        }
        .buttonStyle(.plain)
    }
}
