import SwiftUI

/// Свайп влево по строке или карточке: она отъезжает, справа появляется маленький красный «минус».
/// Открытой остаётся только одна (`openID`); нажатие по отъехавшей карточке закрывает её.
/// Это модификатор, а не обёртка с замыканием: пока палец тянет, меняется только смещение, а сама карточка
/// (обложки, переливающийся фон) не пересчитывается — иначе свайп дёргается.
private struct SwipeToDelete: ViewModifier {
    let id: UUID
    @Binding var openID: UUID?
    /// Пока идёт перестановка, свайп выключен.
    let enabled: Bool
    let onDelete: () -> Void

    /// Смещение под пальцем; `nil`, когда свайпа нет.
    @State private var drag: CGFloat?
    private let reveal: CGFloat = 50

    private var isOpen: Bool { openID == id }
    private var offset: CGFloat { drag ?? (isOpen ? -reveal : 0) }

    func body(content: Content) -> some View {
        content
            // Не `.disabled`: он бы приглушал цвета.
            .allowsHitTesting(!isOpen && drag == nil)
            .overlay {
                if isOpen {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { withAnimation(.snappy) { openID = nil } }
                }
            }
            .offset(x: offset)
            .background(alignment: .trailing) {
                let shown = min(1, max(0, -offset / reveal))
                Button {
                    withAnimation(.snappy) { openID = nil }
                    onDelete()
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Color.red, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .scaleEffect(0.6 + 0.4 * shown)
                .opacity(shown)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
                .accessibilityLabel("Delete collection")
            }
            .background {
                HorizontalPan(enabled: enabled, isOpen: isOpen, onChanged: move, onEnded: finish)
            }
            .accessibilityAction(named: "Delete collection", onDelete)
    }

    private func move(_ translation: CGFloat) {
        if openID != nil && !isOpen { withAnimation(.snappy) { openID = nil } }
        let value = (isOpen ? -reveal : 0) + translation
        // Дальше упора тянется туго.
        drag = value < -reveal ? -reveal + (value + reveal) / 4 : min(0, value)
    }

    private func finish(_ velocity: CGFloat) {
        let open = velocity < -300 || (velocity < 300 && offset < -reveal / 2)
        // Без отскока на упоре.
        withAnimation(.smooth(duration: 0.3)) {
            drag = nil
            if open { openID = id } else if isOpen { openID = nil }
        }
    }
}

extension View {
    func swipeToDelete(id: UUID, openID: Binding<UUID?>, enabled: Bool, onDelete: @escaping () -> Void) -> some View {
        modifier(SwipeToDelete(id: id, openID: openID, enabled: enabled, onDelete: onDelete))
    }
}

/// Горизонтальный свайп на UIKit-распознавателе: вертикальную прокрутку списка он не перехватывает.
private struct HorizontalPan: UIViewRepresentable {
    let enabled: Bool
    let isOpen: Bool
    let onChanged: (CGFloat) -> Void
    let onEnded: (_ velocity: CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Anchor {
        let view = Anchor()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: Anchor, context: Context) {
        context.coordinator.enabled = enabled
        context.coordinator.isOpen = isOpen
        context.coordinator.onChanged = onChanged
        context.coordinator.onEnded = onEnded
    }

    /// Прозрачная «якорная» вью: вешает распознаватель на прокрутку и принимает только касания внутри себя.
    final class Anchor: UIView {
        weak var coordinator: Coordinator?
        private var recognizer: UIPanGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            var ancestor = superview
            while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
            guard window != nil, let coordinator, let host = ancestor ?? window else { return }
            let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.handle(_:)))
            pan.delegate = coordinator
            coordinator.anchor = self
            host.addGestureRecognizer(pan)
            recognizer = pan
        }

        override func removeFromSuperview() {
            detach()
            super.removeFromSuperview()
        }

        private func detach() {
            recognizer.map { $0.view?.removeGestureRecognizer($0) }
            recognizer = nil
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var enabled = true
        var isOpen = false
        var onChanged: (CGFloat) -> Void = { _ in }
        var onEnded: (CGFloat) -> Void = { _ in }
        weak var anchor: Anchor?

        @objc func handle(_ pan: UIPanGestureRecognizer) {
            switch pan.state {
            case .began:
                // Путь, пройденный до распознавания, не считаем: иначе карточка прыгает на него разом.
                pan.setTranslation(.zero, in: nil)
                onChanged(0)
            case .changed: onChanged(pan.translation(in: nil).x)
            case .ended, .cancelled, .failed: onEnded(pan.velocity(in: nil).x)
            default: break
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let anchor else { return false }
            return anchor.bounds.contains(touch.location(in: anchor))
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard enabled, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: nil)
            // Закрытую тянем только влево; открытую — в обе стороны.
            return abs(velocity.x) > abs(velocity.y) * 1.5 && (isOpen || velocity.x < 0)
        }

        /// Прокрутка ждёт, пока станет ясно, что палец идёт не вбок.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool { other.view is UIScrollView && other === (other.view as? UIScrollView)?.panGestureRecognizer }
    }
}
