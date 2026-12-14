import SwiftUI

/// Стопка (вертикальная или горизонтальная) с перестановкой «зажал — перенёс»: элемент приподнимается под пальцем,
/// остальные плавно расступаются, при отпускании порядок сохраняется через `onMove`.
/// Когда `enabled == false` (чужой профиль), это обычная стопка без жестов.
struct ReorderableStack<Item: Identifiable, Content: View>: View {
    let items: [Item]
    var axis: Axis = .vertical
    var spacing: CGFloat = 0
    var enabled = true
    /// Строить только видимые элементы (для длинных списков больших карточек).
    var lazy = false
    /// `true`, пока идёт перенос: родителю стоит отключить прокрутку.
    @Binding var isDragging: Bool
    /// Индексы: откуда и в какую позицию встал элемент (как в `List.onMove`: `to` — позиция вставки).
    let onMove: (_ from: Int, _ to: Int) -> Void
    @ViewBuilder let content: (Item) -> Content

    @State private var draggedID: Item.ID?
    @State private var translation: CGFloat = 0
    @State private var sizes: [Item.ID: CGFloat] = [:]
    @State private var suppressTaps = false

    var body: some View {
        layout {
            ForEach(items) { item in
                let id = item.id
                content(item)
                    // Пока элемент зажат (и мгновенье после), нажатия по нему отключены: иначе при отпускании
                    // сработала бы ссылка и открыла фильм или человека.
                    .disabled(suppressTaps)
                    .onGeometryChange(for: CGFloat.self) { axis == .vertical ? $0.size.height : $0.size.width } action: {
                        sizes[id] = $0
                    }
                    .scaleEffect(draggedID == id ? 1.04 : 1)
                    .shadow(color: .black.opacity(draggedID == id ? 0.3 : 0), radius: 14, y: 8)
                    .offset(offset(for: id))
                    .zIndex(draggedID == id ? 1 : 0)
                    .animation(draggedID == id ? nil : .snappy(duration: 0.25), value: shift(for: id))
                    .background {
                        if enabled {
                            HoldAndDrag(
                                onBegan: { begin(id) }, onMoved: { move($0) }, onEnded: { finish() })
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private func layout<V: View>(@ViewBuilder _ body: () -> V) -> some View {
        if axis == .vertical && lazy {
            LazyVStack(alignment: .leading, spacing: spacing, content: body)
        } else if axis == .vertical {
            VStack(alignment: .leading, spacing: spacing, content: body)
        } else {
            HStack(alignment: .top, spacing: spacing, content: body)
        }
    }

    // MARK: Геометрия

    private var draggedIndex: Int? { items.firstIndex { $0.id == draggedID } }

    /// Индекс, на котором окажется переносимый элемент при текущем смещении.
    private var targetIndex: Int? {
        guard let d = draggedIndex else { return nil }
        var index = d
        var travelled: CGFloat = 0
        if translation > 0 {
            while index + 1 < items.count {
                let h = (sizes[items[index + 1].id] ?? sizes[items[d].id] ?? 0) + spacing
                if translation > travelled + h / 2 { travelled += h; index += 1 } else { break }
            }
        } else if translation < 0 {
            while index > 0 {
                let h = (sizes[items[index - 1].id] ?? sizes[items[d].id] ?? 0) + spacing
                if -translation > travelled + h / 2 { travelled += h; index -= 1 } else { break }
            }
        }
        return index
    }

    /// На сколько сдвигается соседний элемент, уступая место переносимому.
    private func shift(for id: Item.ID) -> CGFloat {
        guard let d = draggedIndex, let t = targetIndex, let i = items.firstIndex(where: { $0.id == id }), i != d else {
            return 0
        }
        let size = (sizes[items[d].id] ?? 0) + spacing
        if t > d, i > d, i <= t { return -size }
        if t < d, i < d, i >= t { return size }
        return 0
    }

    private func offset(for id: Item.ID) -> CGSize {
        let value = draggedID == id ? translation : shift(for: id)
        return axis == .vertical ? CGSize(width: 0, height: value) : CGSize(width: value, height: 0)
    }

    // MARK: Жест

    private func begin(_ id: Item.ID) {
        guard draggedID == nil else { return }
        draggedID = id
        translation = 0
        isDragging = true
        suppressTaps = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func move(_ point: CGPoint) {
        guard draggedID != nil else { return }
        let previous = targetIndex
        translation = axis == .vertical ? point.y : point.x
        if previous != targetIndex { UISelectionFeedbackGenerator().selectionChanged() }
    }

    private func finish() {
        guard let d = draggedIndex, let t = targetIndex else { return }
        if t == d {
            withAnimation(.snappy(duration: 0.25)) { reset() }
            return
        }
        // Порядок в данных меняется сразу, поэтому сбрасываем смещения без анимации — иначе элемент «отскочит».
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            reset()
            onMove(d, t > d ? t + 1 : t)
        }
    }

    private func reset() {
        draggedID = nil
        translation = 0
        isDragging = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            suppressTaps = false
        }
    }
}

/// Долгое нажатие с последующим перетаскиванием на UIKit-распознавателе: в отличие от SwiftUI-жеста не мешает
/// ни нажатию по ссылке, ни прокрутке (прокрутка запускается обычным образом, пока палец не «зажал» элемент).
private struct HoldAndDrag: UIViewRepresentable {
    let onBegan: () -> Void
    let onMoved: (CGPoint) -> Void
    let onEnded: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Anchor {
        let view = Anchor()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: Anchor, context: Context) {
        context.coordinator.onBegan = onBegan
        context.coordinator.onMoved = onMoved
        context.coordinator.onEnded = onEnded
    }

    /// Прозрачная «якорная» вью: вешает распознаватель на родительскую вью и принимает только касания внутри себя.
    final class Anchor: UIView {
        weak var coordinator: Coordinator?
        private var recognizer: UILongPressGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.map { $0.view?.removeGestureRecognizer($0) }
            recognizer = nil
            // Родительская вью у SwiftUI-фона не получает касаний, поэтому цепляемся к ближайшей прокрутке (или окну).
            var ancestor = superview
            while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
            guard let window, let coordinator else { return }
            let host: UIView = ancestor ?? window
            let press = UILongPressGestureRecognizer(target: coordinator, action: #selector(Coordinator.handle(_:)))
            press.minimumPressDuration = 0.35
            // Меньше, чем нужно свайпу, чтобы начаться: иначе медленный свайп успевал бы ещё и приподнять элемент.
            press.allowableMovement = 8
            press.delegate = coordinator
            coordinator.anchor = self
            host.addGestureRecognizer(press)
            recognizer = press
        }

        override func removeFromSuperview() {
            recognizer.map { $0.view?.removeGestureRecognizer($0) }
            recognizer = nil
            super.removeFromSuperview()
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onBegan: () -> Void = {}
        var onMoved: (CGPoint) -> Void = { _ in }
        var onEnded: () -> Void = {}
        weak var anchor: Anchor?
        private var start: CGPoint = .zero

        @objc func handle(_ gesture: UILongPressGestureRecognizer) {
            let point = gesture.location(in: nil)
            switch gesture.state {
            case .began:
                start = point
                NavigationPopLock.set(true, from: anchor)
                onBegan()
            case .changed:
                onMoved(CGPoint(x: point.x - start.x, y: point.y - start.y))
            case .ended, .cancelled, .failed:
                NavigationPopLock.set(false, from: anchor)
                onEnded()
            default: break
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let anchor else { return false }
            let inside = anchor.bounds.contains(gestureRecognizer.location(in: anchor))
            return inside
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }
    }
}

/// Пока элемент перетаскивают, жест «назад» (свайп от левого края) отключён: иначе при захвате левой обложки
/// или левого артиста страница уезжала бы вместе с пальцем.
@MainActor
private enum NavigationPopLock {
    static func set(_ locked: Bool, from view: UIView?) {
        guard let nav = navigationController(from: view) else { return }
        nav.interactivePopGestureRecognizer?.isEnabled = !locked
        // iOS 26: «назад» по свайпу от любого места экрана.
        let selector = NSSelectorFromString("interactiveContentPopGestureRecognizer")
        if nav.responds(to: selector),
            let recognizer = nav.perform(selector)?.takeUnretainedValue() as? UIGestureRecognizer
        {
            recognizer.isEnabled = !locked
        }
    }

    private static func navigationController(from view: UIView?) -> UINavigationController? {
        var responder: UIResponder? = view
        while let current = responder {
            if let controller = current as? UIViewController, let nav = controller.navigationController { return nav }
            responder = current.next
        }
        return nil
    }
}
