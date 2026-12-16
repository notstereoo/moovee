import SwiftUI

/// Подборка «витриной»: цветная карточка с переливающимся градиентом, стопкой обложек (до пяти),
/// названием, числом фильмов и сохранений и коротким описанием. Размер карточки всегда один и тот же,
/// сколько бы текста ни было; соседние карточки зеркальны (обложки то слева, то справа).
struct CollectionShowcaseCard: View {
    let collection: MovieCollection
    var saves = 0
    var likes: Int?
    var showsSave = false
    var isSaved = false
    var mirrored = false
    var animated = true
    var onToggleSave: () -> Void = {}

    static let height: CGFloat = 148
    private var theme: CollectionTheme { CollectionTheme.resolve(for: collection) }

    var body: some View {
        ZStack(alignment: mirrored ? .topLeading : .topTrailing) {
            NavigationLink(value: collection) { card }
                .buttonStyle(.plain)
            if showsSave { saveButton }
        }
    }

    private var card: some View {
        HStack(alignment: .center, spacing: 16) {
            if mirrored {
                info
                CoverStack(collection: collection, mainWidth: 80, mirrored: true)
            } else {
                CoverStack(collection: collection, mainWidth: 80)
                info
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .background { AnimatedThemeBackground(theme: theme, seed: collection.id, animated: animated) }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(theme.bottom).shadow(color: theme.bottom.opacity(0.3), radius: 14, y: 8)
        }
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var info: some View {
        VStack(alignment: mirrored ? .trailing : .leading, spacing: 5) {
            Text(collection.title)
                .font(.title3.bold())
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(mirrored ? .trailing : .leading)
                // Место под кнопку сохранения в углу.
                .padding(.leading, showsSave && mirrored ? 42 : 0)
                .padding(.trailing, showsSave && !mirrored ? 42 : 0)
            HStack(spacing: 6) {
                if !collection.isPublic { Image(systemName: "lock.fill") }
                Text("\(filmsText(collection.items.count)) · \(likes.map(likesText) ?? savesText(saves))")
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.primary.opacity(0.7))
            if !collection.details.isEmpty {
                Text(collection.details)
                    .font(.footnote)
                    .foregroundStyle(.primary.opacity(0.78))
                    .lineLimit(2)
                    .multilineTextAlignment(mirrored ? .trailing : .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: mirrored ? .topTrailing : .topLeading)
    }

    private var saveButton: some View {
        SaveCollectionButton(isSaved: isSaved, size: 40, onToggle: onToggleSave)
            .padding(12)
    }
}

/// Компактная строка подборки: квадрат-значок, название и под ним число фильмов и видимость.
struct CollectionRowLabel: View {
    let title: String
    let films: Int
    let isPublic: Bool
    /// Значок вместо градиента темы (закладка у «Saved»).
    var symbol: String?
    var theme: CollectionTheme?

    static let coverShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    /// Значок общей подборки «All Saved».
    static let allSavedSymbol = "square.stack"
    static let watchedSymbol = "checkmark.circle"

    var body: some View {
        HStack(spacing: 12) {
            cover
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Color.primary).lineLimit(1)
                Text("\(filmsText(films)) · \(isPublic ? "public" : "private")")
                    .font(.caption).foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var cover: some View {
        if let symbol {
            Image(systemName: symbol)
                .font(.title3).foregroundStyle(Color.primary)
                .frame(width: 44, height: 44)
                .background(Color.primary.opacity(0.1), in: Self.coverShape)
        } else if let theme {
            Self.coverShape.fill(
                LinearGradient(colors: [theme.top, theme.bottom], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }
}

extension CollectionRowLabel {
    init(collection: MovieCollection) {
        self.init(
            title: collection.displayTitle, films: collection.items.count, isPublic: collection.isPublic,
            symbol: collection.isWatchLater
                ? CollectionRowLabel.allSavedSymbol : collection.isWatched ? CollectionRowLabel.watchedSymbol : nil,
            theme: CollectionTheme.resolve(for: collection))
    }
}

func likesText(_ n: Int) -> String { n == 1 ? "1 like" : "\(n) likes" }
func savesText(_ n: Int) -> String { n == 1 ? "1 save" : "\(n) saves" }

/// Стопка обложек: главная целиком, остальные (до четырёх) меньше и выглядывают из-под неё вправо.
struct CoverStack: View {
    let collection: MovieCollection
    var mainWidth: CGFloat = 96
    var mirrored = false
    /// Свечение вокруг обложек (для блока «Watch later» без цветной подложки).
    var glow = false
    static let maxCovers = 5

    /// Главная обложка и следующие уникальные постеры фильмов подборки.
    private var paths: [String?] {
        let items = collection.sortedItems
        let main = collection.coverPosterPath ?? items.first(where: { $0.posterPath != nil })?.posterPath
        var result: [String?] = [main]
        for item in items {
            guard result.count < Self.maxCovers, let path = item.posterPath, path != main,
                !result.contains(where: { $0 == path })
            else { continue }
            result.append(path)
        }
        return result
    }

    var body: some View {
        PosterFan(paths: paths, title: collection.title, mainWidth: mainWidth, glow: glow, mirrored: mirrored)
    }
}

/// Веер постеров: главный целиком, остальные (до четырёх) меньше и выглядывают из-под него вправо.
struct PosterFan: View {
    let paths: [String?]
    let title: String
    var mainWidth: CGFloat = 96
    var glow = false
    var mirrored = false
    private let peek: CGFloat = 20
    private let shrink: CGFloat = 0.09

    private var totalWidth: CGFloat { mainWidth + peek * CGFloat(max(paths.count - 1, 0)) }
    private var mainHeight: CGFloat { mainWidth * 1.5 }

    var body: some View {
        let list = paths
        ZStack(alignment: .topLeading) {
            // Сначала самые дальние (маленькие), главная — сверху.
            ForEach(Array(list.enumerated().reversed()), id: \.offset) { index, path in
                let scale = 1 - shrink * CGFloat(index)
                let width = mainWidth * scale
                let height = mainHeight * scale
                PosterImage(path: path, title: title, size: .w185, ratio: 1.5)
                    .frame(width: width, height: height)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(.secondarySystemBackground))
                            .shadow(color: glow ? Color.primary.opacity(0.35) : .black.opacity(0.3), radius: glow ? 14 : 6, x: glow ? 0 : 2, y: glow ? 0 : 3)
                    }
                    .offset(x: mirrored ? totalWidth - left(index, width: width) - width : left(index, width: width), y: (mainHeight - height) / 2)
            }
        }
        // Фиксированный размер: стопка не «плывёт» вверх, даже если рядом много текста.
        .frame(width: totalWidth, height: mainHeight, alignment: .topLeading)
        .fixedSize()
        .accessibilityHidden(true)
    }

    /// Левый край обложки: следующая выглядывает вправо.
    private func left(_ index: Int, width: CGFloat) -> CGFloat {
        index == 0 ? 0 : mainWidth + peek * CGFloat(index) - width
    }
}

/// Фон карточки: градиент из двух цветов темы и несколько мягких пятен, плывущих — как в Apple Music.
/// Пятна — слои Core Animation: их двигает сама система (30 кадров в секунду), приложение ничего не перерисовывает.
struct AnimatedThemeBackground: View {
    let theme: CollectionTheme
    let seed: UUID
    /// `false` — статичный фон (одна картинка); по умолчанию фон переливается везде.
    var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        ThemeBlobs(
            top: dark ? theme.darkTop : theme.lightTop, bottom: dark ? theme.darkBottom : theme.lightBottom,
            white: dark ? 0.12 : 0.32, phase: Double(abs(seed.hashValue % 1000)) / 160,
            animated: animated && !reduceMotion
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct ThemeBlobs: UIViewRepresentable {
    let top: UIColor
    let bottom: UIColor
    let white: CGFloat
    let phase: Double
    let animated: Bool

    func makeUIView(context: Context) -> BlobsView { BlobsView() }

    func updateUIView(_ view: BlobsView, context: Context) {
        view.apply(top: top, bottom: bottom, white: white, phase: phase, animated: animated)
    }
}

private final class BlobsView: UIView {
    /// Скорость переливания (1 — исходная; 2.6 — вдвое быстрее прежней).
    private static let speed = 2.6

    private struct Path {
        let size: CGSize
        /// Размах и частота по горизонтали и вертикали.
        let x: (amplitude: CGFloat, rate: Double, phase: Double)
        let y: (amplitude: CGFloat, rate: Double, phase: Double)
    }

    private let base = CAGradientLayer()
    private let blobs = [CAGradientLayer(), CAGradientLayer(), CAGradientLayer()]
    private var paths: [Path] = []
    private var animated = false
    private var laidOut = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        isUserInteractionEnabled = false
        base.startPoint = .zero
        base.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(base)
        for blob in blobs {
            // Радиальный градиент с плавным краем выглядит как размытое пятно, но почти ничего не стоит.
            blob.type = .radial
            blob.startPoint = CGPoint(x: 0.5, y: 0.5)
            blob.endPoint = CGPoint(x: 1, y: 1)
            blob.locations = [0, 0.3, 0.55, 0.8, 1]
            layer.addSublayer(blob)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func apply(top: UIColor, bottom: UIColor, white: CGFloat, phase: Double, animated: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.colors = [top.cgColor, bottom.cgColor]
        for (blob, color) in zip(blobs, [top.withAlphaComponent(0.85), bottom.withAlphaComponent(0.9), UIColor(white: 1, alpha: white)]) {
            let alpha = color.cgColor.alpha
            blob.colors = [1, 0.85, 0.5, 0.15, 0].map { color.withAlphaComponent(alpha * $0).cgColor }
        }
        CATransaction.commit()
        paths = [
            Path(size: CGSize(width: 352, height: 282), x: (90, 0.33, phase), y: (-50, 0.27, phase + .pi / 2)),
            Path(size: CGSize(width: 384, height: 314), x: (-80, 0.29, phase + .pi / 2), y: (60, 0.23, phase * 1.3)),
            Path(size: CGSize(width: 238, height: 238), x: (70, 0.21, phase * 2), y: (40, 0.31, phase + .pi / 2)),
        ]
        if self.animated != animated {
            self.animated = animated
            laidOut = .zero
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Та же высота и ширина — анимации уже идут, перезапуск дёрнул бы пятна.
        guard bounds.size != laidOut, bounds.width > 0 else { return }
        laidOut = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.frame = bounds
        for (blob, path) in zip(blobs, paths) {
            blob.removeAllAnimations()
            blob.bounds = CGRect(origin: .zero, size: path.size)
            blob.position = CGPoint(x: bounds.midX, y: bounds.midY)
            if animated {
                drift(blob, "position.x", center: bounds.midX, path.x)
                drift(blob, "position.y", center: bounds.midY, path.y)
            } else {
                blob.position = CGPoint(
                    x: bounds.midX + path.x.amplitude * CGFloat(sin(path.x.phase)),
                    y: bounds.midY + path.y.amplitude * CGFloat(sin(path.y.phase)))
            }
        }
        CATransaction.commit()
    }

    /// Качание туда-обратно по синусу вокруг центра карточки.
    private func drift(
        _ blob: CALayer, _ key: String, center: CGFloat, _ axis: (amplitude: CGFloat, rate: Double, phase: Double)
    ) {
        let rate = axis.rate * Self.speed
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = center - axis.amplitude
        animation.toValue = center + axis.amplitude
        animation.duration = .pi / rate
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.37, 0, 0.63, 1)
        // Свой сдвиг по времени, чтобы соседние карточки не двигались одинаково.
        animation.timeOffset = (axis.phase + .pi / 2) / rate
        animation.isRemovedOnCompletion = false
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
        blob.add(animation, forKey: key)
    }
}

/// Описание в несколько строк: если не помещается, последние слова затухают с многоточием и появляется «more».
struct MoreText: View {
    let text: String
    var lines = 4
    var trailing = false
    var color: Color = .secondary
    @State private var fullHeight: CGFloat = 0
    @State private var shownHeight: CGFloat = 0

    private var isTruncated: Bool { fullHeight > shownHeight + 1 }

    var body: some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 3) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(color)
                .multilineTextAlignment(trailing ? .trailing : .leading)
                .lineLimit(lines)
                .background(
                    GeometryReader { Color.clear.preference(key: ShownHeightKey.self, value: $0.size.height) }
                )
                .background(alignment: .top) {
                    // Невидимая копия без ограничения строк — чтобы узнать полную высоту.
                    Text(text)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .hidden()
                        .background(
                            GeometryReader { Color.clear.preference(key: FullHeightKey.self, value: $0.size.height) }
                        )
                }
                .mask {
                    if isTruncated {
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: 0.6),
                                .init(color: .black.opacity(0.1), location: 1),
                            ], startPoint: .top, endPoint: .bottom)
                    } else {
                        Color.black
                    }
                }
            if isTruncated {
                Text("more").font(.caption.weight(.semibold)).foregroundStyle(color)
            }
        }
        .onPreferenceChange(ShownHeightKey.self) { shownHeight = $0 }
        .onPreferenceChange(FullHeightKey.self) { fullHeight = $0 }
    }
}

private struct ShownHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct FullHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
