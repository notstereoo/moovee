import SwiftUI

/// Большой блок «в тренде»: квадратный кадр, логотип фильма, трейлер и сохранение. Листается сам.
struct TrendingHero: View {
    let model: HeroViewModel
    let height: CGFloat
    /// На сколько страницу оттянули ниже упора: на столько кадр вырастает вверх.
    let stretch: CGFloat
    /// Блок на экране: пока его не видно, слайды не листаются.
    let isOnScreen: Bool

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var position: Int?
    @State private var appeared = false
    @State private var trailer: TrailerLink?
    /// Сколько уже «натекло» в активной полоске: от 0 до 1.
    @State private var progress: CGFloat = 0

    private let interval: Double = 6

    /// После последнего слайда идёт копия первого: листаем в неё вперёд и незаметно переставляемся в начало.
    private var pageCount: Int { model.slides.count > 1 ? model.slides.count + 1 : model.slides.count }

    private var index: Int { model.slides.isEmpty ? 0 : (position ?? 0) % model.slides.count }

    private var autoplays: Bool {
        appeared && isOnScreen && scenePhase == .active && trailer == nil && !reduceMotion && !voiceOver
            && model.isFinished && model.slides.count > 1
    }

    private struct AutoplayKey: Equatable {
        let position: Int
        let on: Bool
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if model.slides.isEmpty {
                Rectangle().fill(Color(.secondarySystemBackground))
                    .overlay { ProgressView() }
                    .mask { if colorScheme == .dark { fade } else { Color.black } }
                    .frame(height: height + stretch)
            } else {
                ScrollView(.horizontal) {
                    // Не ленивый стек: страниц мало, а соседняя должна быть готова заранее.
                    HStack(spacing: 0) {
                        // Страницы различаются номером: по нему же листает `scrollPosition`.
                        ForEach(0..<pageCount, id: \.self) { i in
                            page(model.slides[i % model.slides.count]).containerRelativeFrame(.horizontal)
                                .accessibilityHidden(i != (position ?? 0))
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $position)
                .scrollIndicators(.hidden)
                .frame(height: height + stretch)
                VStack(spacing: 15) {
                    buttons(model.slides[index])
                    indicator
                }
                // Они лежат на кадре, поэтому в обеих темах белые.
                .environment(\.colorScheme, .dark)
                .padding(.bottom, colorScheme == .dark ? 6 : 14)
            }
        }
        .frame(height: height, alignment: .bottom)
        .onAppear { appeared = true }
        .onDisappear { appeared = false }
        .task(id: AutoplayKey(position: position ?? 0, on: autoplays)) {
            let current = position ?? 0
            progress = 0
            if current >= model.slides.count, current > 0 {
                try? await Task.sleep(for: .seconds(0.8))
                // Пока ждали, мог догрузиться ещё фильм: тогда это уже не копия первой страницы.
                guard !Task.isCancelled, current >= model.slides.count else { return }
                position = 0
                return
            }
            guard autoplays else {
                // Без автолистания активная полоска просто залита целиком.
                progress = 1
                return
            }
            // Даём кадру с пустой полоской отрисоваться, иначе анимации не от чего начаться.
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: interval)) { progress = 1 }
            try? await Task.sleep(for: .seconds(interval))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.6)) { position = current + 1 }
        }
        .trailerPlayer($trailer)
    }

    /// Низ кадра растворяется в фоне страницы.
    private var fade: LinearGradient {
        LinearGradient(
            stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 1)], startPoint: .top,
            endPoint: .bottom)
    }

    /// Листается только это: кадр, логотип и подпись. Кнопки и чёрточки стоят на месте поверх.
    private func page(_ slide: HeroViewModel.Slide) -> some View {
        ZStack(alignment: .bottom) {
            NavigationLink(value: slide.movie) {
                picture(slide.backdrop)
                    // Затемнение под заголовком и часами.
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: height * 0.35)
                    }
                    .overlay { bottomFade }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(slide.movie.title)

            VStack(spacing: 9) {
                title(slide)
                Text(meta(slide))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }
            .padding(.horizontal, 20)
            // Место под неподвижные кнопки.
            .padding(.bottom, colorScheme == .dark ? 82 : 90)
            .allowsHitTesting(false)
        }
        .frame(height: height + stretch)
    }

    /// Тёмная тема: долгое плавное затемнение в цвет страницы. Светлая: кадр обрезан резко, под подписью
    /// лишь лёгкое затемнение, чтобы логотип и кнопки читались на светлых кадрах.
    private var bottomFade: LinearGradient {
        let color = Color.black
        if colorScheme == .light {
            return LinearGradient(
                stops: [.init(color: color.opacity(0), location: 0.45), .init(color: color.opacity(0.6), location: 1)],
                startPoint: .top, endPoint: .bottom)
        }
        return LinearGradient(
            stops: [
                .init(color: color.opacity(0), location: 0.3),
                .init(color: color.opacity(0.2), location: 0.46),
                .init(color: color.opacity(0.52), location: 0.62),
                .init(color: color.opacity(0.8), location: 0.77),
                .init(color: color.opacity(0.95), location: 0.89),
                .init(color: color, location: 1),
            ], startPoint: .top, endPoint: .bottom)
    }

    /// Кадр 16:9, обрезанный так, чтобы главное оставалось в середине.
    private func picture(_ backdrop: HeroImages.Backdrop) -> some View {
        GeometryReader { geo in
            let size = backdrop.image.size
            let scale = max(geo.size.width / size.width, geo.size.height / size.height)
            let width = size.width * scale
            let x = min(0, max(geo.size.width - width, geo.size.width / 2 - backdrop.focusX * width))
            Image(uiImage: backdrop.image)
                .resizable()
                .frame(width: width, height: size.height * scale)
                .offset(x: x, y: (geo.size.height - size.height * scale) / 2)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .clipped()
        }
    }

    @ViewBuilder
    private func title(_ slide: HeroViewModel.Slide) -> some View {
        if let logo = slide.logo {
            Image(uiImage: logo)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 230, maxHeight: 72, alignment: .bottom)
                .shadow(color: .black.opacity(0.6), radius: 8, y: 2)
                .accessibilityHidden(true)
        } else {
            Text(slide.movie.title)
                .font(.title.weight(.heavy))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .shadow(color: .black.opacity(0.6), radius: 8, y: 2)
                .accessibilityHidden(true)
        }
    }

    private func meta(_ slide: HeroViewModel.Slide) -> String {
        ([String(localized: "#\(slide.rank) this week")] + slide.art.genres.prefix(2) + [slide.movie.year].compactMap { $0 })
            .joined(separator: " · ")
    }

    private func buttons(_ slide: HeroViewModel.Slide) -> some View {
        HStack(spacing: 10) {
            if let key = slide.art.trailerKey {
                TrailerButton { $trailer.present(TrailerLink(key: key)) }
            }
            SaveMovieButton(movie: slide.movie, size: 44, sheetScheme: colorScheme)
        }
    }

    /// Точки, а на месте текущего фильма вытянутая капсула, которая заполняется до перелистывания.
    private var indicator: some View {
        HStack(spacing: 8) {
            ForEach(model.slides.indices, id: \.self) { i in
                Capsule()
                    .fill(.white.opacity(0.32))
                    .frame(width: i == index ? 40 : dot, height: dot)
                    .overlay(alignment: .leading) {
                        if i == index {
                            Capsule().fill(.white).frame(width: dot + (40 - dot) * progress, height: dot)
                        }
                    }
            }
        }
        .frame(height: dot)
        .animation(.spring(duration: 0.4), value: index)
        // Появляются разом, когда загружены все слайды.
        .opacity(model.isFinished && model.slides.count > 1 ? 1 : 0)
        .animation(.easeIn(duration: 0.6), value: model.isFinished)
        .accessibilityHidden(true)
    }

    private let dot: CGFloat = 8
}
